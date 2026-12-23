"""Safely reset the Docker SQL Server application login password."""

import os
import re
import tempfile
from getpass import getpass
from pathlib import Path

import pyodbc
from dotenv import dotenv_values


ROOT = Path(__file__).resolve().parent
ENV_PATH = ROOT / ".env"


def _odbc_value(value):
    return "{" + str(value).replace("}", "}}") + "}"


def _require_strict_tls(connection_string):
    options = {}
    for item in connection_string.split(";"):
        if "=" in item:
            key, value = item.split("=", 1)
            options[key.strip().lower()] = (
                value.strip().strip("{}").lower()
            )

    if (
        options.get("encrypt") != "yes"
        or options.get("trustservercertificate") != "no"
    ):
        raise SystemExit(
            "Password reset requires Encrypt=yes and "
            "TrustServerCertificate=no."
        )

    if options.get("hostnameincertificate") != "db":
        raise SystemExit(
            "Password reset requires HostNameInCertificate=db."
        )


def _update_env_password(password):
    """Atomically update DB_PASSWORD while preserving other .env lines."""
    original = ENV_PATH.read_text(encoding="utf-8")
    lines = original.splitlines(keepends=True)
    updated = []
    found = False

    for line in lines:
        if re.match(r"^\s*DB_PASSWORD\s*=", line):
            ending = "\r\n" if line.endswith("\r\n") else (
                "\n" if line.endswith("\n") else ""
            )
            updated.append(f"DB_PASSWORD={password}{ending}")
            found = True
        else:
            updated.append(line)

    if not found:
        raise RuntimeError(
            "DB_PASSWORD was not found in .env; no file changes made."
        )

    fd, temp_name = tempfile.mkstemp(
        prefix=".env.", suffix=".tmp", dir=ROOT
    )
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as handle:
            handle.writelines(updated)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temp_name, ENV_PATH)
    finally:
        if os.path.exists(temp_name):
            os.unlink(temp_name)


def main():
    env = dotenv_values(ENV_PATH)

    sa_password = os.environ.get("MSSQL_SA_PASSWORD") or env.get(
        "MSSQL_SA_PASSWORD"
    )
    login_name = os.environ.get("DB_USER") or env.get("DB_USER")
    host_port = os.environ.get("DB_HOST_PORT") or env.get(
        "DB_HOST_PORT", "14335"
    )

    if not sa_password or not login_name:
        raise SystemExit(
            "Configure MSSQL_SA_PASSWORD and DB_USER in .env first."
        )

    # Do not allow an arbitrary SQL identifier or resetting the SA account.
    if (
        not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]{0,127}", login_name)
        or login_name.casefold() == "sa"
    ):
        raise SystemExit("Refusing an invalid or privileged target login.")

    connection_string = (
        "DRIVER={ODBC Driver 18 for SQL Server};"
        f"SERVER=127.0.0.1,{host_port};"
        "DATABASE=Societas;"
        "UID=sa;"
        f"PWD={_odbc_value(sa_password)};"
        "Encrypt=yes;"
        "TrustServerCertificate=no;"
        "HostNameInCertificate=db;"
        "Connection Timeout=8;"
    )

    _require_strict_tls(connection_string)

    new_password = getpass("New SQL application password: ")
    confirmation = getpass("Confirm new password: ")

    if not new_password or new_password != confirmation:
        raise SystemExit("Passwords are empty or do not match.")

    if len(new_password) < 16:
        raise SystemExit("Use a password with at least 16 characters.")

    connection = None
    try:
        connection = pyodbc.connect(
            connection_string, autocommit=False, timeout=8
        )
        cursor = connection.cursor()

        cursor.execute("SELECT DB_NAME()")
        row = cursor.fetchone()
        active_database = row[0] if row else None

        # Fail closed before executing any write operation.
        if active_database != "Societas":
            connection.rollback()
            raise SystemExit(
                "Refusing password reset: active database must be Societas."
            )

        cursor.execute(
            "SELECT name FROM sys.sql_logins WHERE name = ?",
            login_name,
        )
        if cursor.fetchone() is None:
            connection.rollback()
            raise SystemExit(
                "Target SQL login does not exist; no password was changed."
            )

        escaped_password = new_password.replace("'", "''")
        cursor.execute(
            f"ALTER LOGIN [{login_name}] "
            f"WITH PASSWORD = N'{escaped_password}'"
        )
        connection.commit()

    except SystemExit:
        raise
    except Exception:
        if connection is not None:
            connection.rollback()
        raise
    finally:
        if connection is not None:
            connection.close()

    # Update the application credential only after SQL confirms success.
    try:
        _update_env_password(new_password)
    except Exception:
        raise SystemExit(
            "SQL password was changed, but .env could not be updated. "
            "Update DB_PASSWORD in .env to the new password before "
            "restarting the application."
        )

    print("PASS: SQL application password reset.")
    print("PASS: .env DB_PASSWORD updated.")
    print("Restart the web service to load the updated credential.")


if __name__ == "__main__":
    main()
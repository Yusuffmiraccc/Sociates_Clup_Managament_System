"""Provision the private SQL HMAC key without printing it or writing key material to disk."""

import hashlib
import hmac
import os
from pathlib import Path

import pyodbc
from dotenv import dotenv_values


def _odbc_value(value):
    return "{" + str(value).replace("}", "}}") + "}"


def _require_strict_tls(connection_string):
    options = {}
    for item in connection_string.split(";"):
        if "=" in item:
            key, value = item.split("=", 1)
            options[key.strip().lower()] = value.strip().strip("{}").lower()
    if options.get("encrypt") != "yes" or options.get("trustservercertificate") != "no":
        raise SystemExit(
            "Audit key provisioning requires Encrypt=yes and TrustServerCertificate=no."
        )


def main():
    env_file = dotenv_values(Path(__file__).resolve().parents[1] / ".env")
    secret = os.environ.get("SOCIETAS_SECRET_KEY") or env_file.get("SOCIETAS_SECRET_KEY")
    if not secret or secret.startswith("replace-with-"):
        raise SystemExit("SOCIETAS_SECRET_KEY must be configured before provisioning the audit key.")
    if len(secret.encode("utf-8")) < 32:
        raise SystemExit("SOCIETAS_SECRET_KEY must contain at least 32 bytes.")
    connection_string = os.environ.get("SOCIETAS_AUDIT_ADMIN_CONNECTION")
    if not connection_string:
        password = env_file.get("MSSQL_SA_PASSWORD")
        if not password:
            raise SystemExit("Set SOCIETAS_AUDIT_ADMIN_CONNECTION or configure the migration credential in .env.")
        server = "127.0.0.1," + str(env_file.get("DB_HOST_PORT", "14335"))
        database = str(env_file.get("DB_NAME", "Sociates_Import"))
        connection_string = (
            "DRIVER={ODBC Driver 18 for SQL Server};SERVER=" + server
            + ";DATABASE=" + _odbc_value(database) + ";UID=sa;PWD=" + _odbc_value(password)
            + ";Encrypt=yes;TrustServerCertificate=no;HostNameInCertificate=db;Connection Timeout=8;"
        )
    _require_strict_tls(connection_string)
    signing_key = hmac.new(secret.encode("utf-8"), b"societas-audit-context-v1", hashlib.sha256).digest()
    db = pyodbc.connect(connection_string, autocommit=False)
    try:
        cursor = db.cursor()
        cursor.execute("SELECT SigningKey FROM dbo.AuditSigningKeys WHERE KeyID=1")
        row = cursor.fetchone()
        if row is None:
            cursor.execute("INSERT dbo.AuditSigningKeys(KeyID,SigningKey) VALUES(1,?)", signing_key)
            db.commit()
            print("PASS: private audit signing key provisioned.")
        elif not hmac.compare_digest(bytes(row[0]), signing_key):
            db.rollback()
            raise SystemExit("The database already has a different audit key; use a reviewed key-rotation procedure.")
        else:
            db.rollback()
            print("PASS: the existing private audit signing key matches this application configuration.")
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()


if __name__ == "__main__":
    main()

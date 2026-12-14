"""Read-only verification of the application's strict SQL Server connection."""

import os
import re
import sys

import pyodbc


def _value(connection_string, key):
    match = re.search(r"(?:^|;)\s*" + re.escape(key) + r"\s*=\s*([^;]*)", connection_string, re.I)
    if not match:
        return None
    return match.group(1).strip().strip("{}").strip()


def main():
    connection_string = os.environ.get("SOCIETAS_DB_CONNECTION")
    if not connection_string:
        print("BLOCKED: SOCIETAS_DB_CONNECTION is not configured in this runtime.")
        return 2
    if _value(connection_string, "Encrypt") != "yes":
        print("FAIL: strict verification requires Encrypt=yes in the configured DSN.")
        return 2
    if _value(connection_string, "TrustServerCertificate") != "no":
        print("FAIL: strict verification requires TrustServerCertificate=no in the configured DSN.")
        return 2

    pyodbc.pooling = False
    try:
        connection = pyodbc.connect(connection_string, autocommit=False, timeout=8)
    except pyodbc.Error as exc:
        state = getattr(exc, "args", [None])[0]
        print(f"BLOCKED: strict ODBC connection failed (SQLSTATE {state or 'unknown'}).")
        return 2

    try:
        cursor = connection.cursor()
        cursor.execute("SELECT @@SERVERNAME, DB_NAME()")
        server_name, database_name = cursor.fetchone()
        print(f"STRICT_CONNECTION=PASS; DATABASE={database_name}; SERVER={server_name}")
        try:
            cursor.execute(
                "SELECT encrypt_option FROM sys.dm_exec_connections WHERE session_id=@@SPID"
            )
            row = cursor.fetchone()
            if row and str(row[0]).lower() == "true":
                print("ENCRYPT_OPTION=TRUE")
                return 0
            print(f"ENCRYPT_OPTION={row[0] if row else 'NO_SESSION_ROW'}")
            return 2
        except pyodbc.Error as exc:
            state = getattr(exc, "args", [None])[0]
            print(f"ENCRYPT_OPTION=BLOCKED (SQLSTATE {state or 'unknown'}; DMV permission may be required)")
            return 2
    finally:
        connection.rollback()
        connection.close()


if __name__ == "__main__":
    sys.exit(main())

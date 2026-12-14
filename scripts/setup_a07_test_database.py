"""Provision the A07 schema only on the isolated a07-db Compose service.

Run from a container attached to the Compose network with the project CA trusted.
The script refuses every SQL Server endpoint except the a07-db DNS alias and
refuses to adopt an unmarked Societas database.
"""

import os
import re
from pathlib import Path

import pyodbc


ROOT = Path("/workspace")
EXPECTED_SERVER = "a07-db,1433"
DATABASE_MARKER = "A07 disposable integration database; never use production data"
SCHEMA_FILES = (
    "database/schema/01_create_user_tables.sql",
    "database/seed/01_insert_roles.sql",
    "database/seed/02_create_club_tables.sql",
    "database/schema/03_core_management.sql",
    "database/schema/05_create_event_participants.sql",
    "database/schema/06_budget_finance.sql",
    "database/schema/07_personal_rules_k5_k10.sql",
)
APP_PERMISSION_FILES = (
    "database/security/03_core_management_app_permissions.sql",
    "database/security/06_finance_app_permissions.sql",
)
EXPECTED_TABLES = (
    "Users", "UserRoles", "Roles", "EventTypes", "Clubs", "ClubMemberships",
    "ClubBudgets", "Halls", "Events", "ExpenseRequests", "EventParticipants",
    "HallAllocations", "Payments",
)
EXPECTED_PROCEDURES = (
    "sp_AllocateHall", "sp_ReviewEvent", "usp_EventParticipant_Register",
    "usp_EventParticipant_SetStatus", "usp_Event_Cancel",
    "usp_ExpenseRequest_Create", "usp_ExpenseRequest_Decide",
)
EXPECTED_FUNCTIONS = ("fn_ClubAvailableBudget",)


def _odbc_value(value):
    return "{" + value.replace("}", "}}") + "}"


def _connection(database):
    server = os.environ.get("SOCIETAS_A07_SERVER", "")
    if server.lower() != EXPECTED_SERVER.lower():
        raise SystemExit("A07 setup refused: server must be the isolated a07-db Compose endpoint.")
    password = os.environ.get("A07_TEST_SA_PASSWORD")
    if not password:
        raise SystemExit("A07_TEST_SA_PASSWORD is required; its value is never printed.")
    return pyodbc.connect(
        "DRIVER={ODBC Driver 18 for SQL Server};"
        f"SERVER={EXPECTED_SERVER};HostNameInCertificate=db;"
        f"DATABASE={database};UID=sa;PWD={_odbc_value(password)};"
        "Encrypt=yes;TrustServerCertificate=no;Connection Timeout=8;",
        autocommit=True,
    )


def _execute_file(connection, relative_path):
    path = ROOT / relative_path
    if not path.is_file():
        raise SystemExit(f"Required SQL setup file is missing: {relative_path}")
    sql = path.read_text(encoding="utf-8-sig")
    if relative_path == "database/security/06_finance_app_permissions.sql":
        # This shared-server template deliberately fails until a DBA supplies a
        # reviewed login. The disposable instance uses its own test-only login.
        sql = re.sub(
            r"(?m)^DECLARE @LoginName sysname = N'DOMAIN\x5cSocietasFinanceApp';$",
            "DECLARE @LoginName sysname = N'SocietasA07TestRunner';",
            sql,
            count=1,
        )
        if "DECLARE @LoginName sysname = N'DOMAIN" in sql:
            raise SystemExit("A07 refused to apply the unresolved shared-server login template.")
    batches = re.split(r"(?im)^\s*GO\s*$", sql)
    cursor = connection.cursor()
    for batch in batches:
        if batch.strip():
            cursor.execute(batch)


def _ensure_database(admin):
    cursor = admin.cursor()
    names = {row[0] for row in cursor.execute("SELECT name FROM sys.databases")}
    project_databases = names - {"master", "model", "msdb", "tempdb"}
    if not project_databases:
        cursor.execute("CREATE DATABASE Societas")
        database = _connection("Societas")
        database.cursor().execute(
            """IF OBJECT_ID(N'dbo.A07TestSetupMarker',N'U') IS NULL
                 CREATE TABLE dbo.A07TestSetupMarker(Marker nvarchar(200) NOT NULL PRIMARY KEY);
               INSERT dbo.A07TestSetupMarker(Marker) VALUES(?);""",
            DATABASE_MARKER,
        )
        return database
    if project_databases != {"Societas"}:
        raise SystemExit("A07 setup refused: the isolated SQL instance contains unexpected databases.")
    database = _connection("Societas")
    marker_table_exists = database.cursor().execute(
        "SELECT OBJECT_ID(N'dbo.A07TestSetupMarker',N'U')"
    ).fetchone()[0]
    marker = database.cursor().execute(
        "SELECT Marker FROM dbo.A07TestSetupMarker WHERE Marker=?", DATABASE_MARKER
    ).fetchone() if marker_table_exists else None
    if marker is None:
        database.close()
        raise SystemExit("A07 setup refused: existing Societas database is not marked as this disposable setup.")
    return database


def _ensure_test_login(admin, database):
    runner_password = os.environ.get("A07_TEST_RUNNER_PASSWORD")
    if not runner_password or len(runner_password) < 24:
        raise SystemExit("A07_TEST_RUNNER_PASSWORD must be generated and at least 24 characters.")
    admin_cursor = admin.cursor()
    exists = admin_cursor.execute(
        "SELECT 1 FROM sys.server_principals WHERE name=N'SocietasA07TestRunner'"
    ).fetchone()
    if not exists:
        escaped_password = runner_password.replace("'", "''")
        admin_cursor.execute(
            "CREATE LOGIN [SocietasA07TestRunner] WITH PASSWORD=N'" + escaped_password
            + "', CHECK_POLICY=ON, CHECK_EXPIRATION=OFF"
        )
    cursor = database.cursor()
    cursor.execute("IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL CREATE ROLE SocietasAppRole AUTHORIZATION dbo;")
    cursor.execute("IF DATABASE_PRINCIPAL_ID(N'SocietasA07TestRole') IS NULL CREATE ROLE SocietasA07TestRole AUTHORIZATION dbo;")
    cursor.execute(
        "IF DATABASE_PRINCIPAL_ID(N'SocietasA07TestRunner') IS NULL CREATE USER SocietasA07TestRunner FOR LOGIN SocietasA07TestRunner;"
    )
    cursor.execute(
        """IF NOT EXISTS(SELECT 1 FROM sys.database_role_members drm
             JOIN sys.database_principals r ON r.principal_id=drm.role_principal_id
             JOIN sys.database_principals m ON m.principal_id=drm.member_principal_id
             WHERE r.name=N'SocietasAppRole' AND m.name=N'SocietasA07TestRunner')
             ALTER ROLE SocietasAppRole ADD MEMBER SocietasA07TestRunner;
           IF NOT EXISTS(SELECT 1 FROM sys.database_role_members drm
             JOIN sys.database_principals r ON r.principal_id=drm.role_principal_id
             JOIN sys.database_principals m ON m.principal_id=drm.member_principal_id
             WHERE r.name=N'SocietasA07TestRole' AND m.name=N'SocietasA07TestRunner')
             ALTER ROLE SocietasA07TestRole ADD MEMBER SocietasA07TestRunner;"""
    )
    for table in (
        "Users", "UserRoles", "EventTypes", "Clubs", "ClubBudgets", "Halls",
        "Events", "ExpenseRequests", "EventParticipants", "HallAllocations", "Payments",
    ):
        cursor.execute(f"GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.{table} TO SocietasA07TestRole")
    cursor.execute("GRANT SELECT ON dbo.Roles TO SocietasA07TestRole")
    for procedure in EXPECTED_PROCEDURES:
        cursor.execute(f"GRANT EXECUTE ON dbo.{procedure} TO SocietasA07TestRole")
    for function in EXPECTED_FUNCTIONS:
        cursor.execute(f"GRANT EXECUTE ON dbo.{function} TO SocietasA07TestRole")


def _verify(database, admin):
    cursor = database.cursor()
    missing_tables = [name for name in EXPECTED_TABLES if not cursor.execute(
        "SELECT OBJECT_ID(?,N'U')", "dbo." + name
    ).fetchone()[0]]
    missing_procedures = [name for name in EXPECTED_PROCEDURES if not cursor.execute(
        "SELECT OBJECT_ID(?,N'P')", "dbo." + name
    ).fetchone()[0]]
    if missing_tables or missing_procedures:
        raise SystemExit("A07 schema verification failed; missing required database objects.")
    app_role_member = cursor.execute(
        """SELECT COUNT(*) FROM sys.database_role_members drm
           JOIN sys.database_principals r ON r.principal_id=drm.role_principal_id
           JOIN sys.database_principals m ON m.principal_id=drm.member_principal_id
           WHERE r.name=N'SocietasAppRole' AND m.name=N'SocietasA07TestRunner'"""
    ).fetchone()[0]
    if app_role_member != 1:
        raise SystemExit("A07 test login is not associated with the application procedure role.")
    admin_cursor = admin.cursor()
    server_sysadmin = admin_cursor.execute(
        """SELECT COUNT(*) FROM sys.server_role_members rm
           JOIN sys.server_principals m ON m.principal_id=rm.member_principal_id
           JOIN sys.server_principals r ON r.principal_id=rm.role_principal_id
           WHERE m.name=N'SocietasA07TestRunner' AND r.name=N'sysadmin'"""
    ).fetchone()[0]
    elevated_db_roles = cursor.execute(
        """SELECT COUNT(*) FROM sys.database_role_members drm
           JOIN sys.database_principals r ON r.principal_id=drm.role_principal_id
           JOIN sys.database_principals m ON m.principal_id=drm.member_principal_id
           WHERE m.name=N'SocietasA07TestRunner'
             AND r.name IN(N'db_owner',N'db_datareader',N'db_datawriter',N'db_ddladmin',N'db_securityadmin')"""
    ).fetchone()[0]
    if server_sysadmin or elevated_db_roles:
        raise SystemExit("A07 test login unexpectedly has elevated server/database role membership.")
    # Execute representative reads using the actual, restricted test login.
    runner = pyodbc.connect(
        "DRIVER={ODBC Driver 18 for SQL Server};SERVER=a07-db,1433;HostNameInCertificate=db;"
        "DATABASE=Societas;UID=SocietasA07TestRunner;PWD="
        + _odbc_value(os.environ["A07_TEST_RUNNER_PASSWORD"])
        + ";Encrypt=yes;TrustServerCertificate=no;Connection Timeout=8;",
        autocommit=True,
    )
    try:
        test_cursor = runner.cursor()
        test_cursor.execute("SELECT DB_NAME(), COUNT(*) FROM dbo.Roles")
        row = test_cursor.fetchone()
        if row[0] != "Societas" or row[1] < 1:
            raise SystemExit("A07 test identity query validation failed.")
        for procedure in (*EXPECTED_PROCEDURES, *EXPECTED_FUNCTIONS):
            has_execute = test_cursor.execute(
                "SELECT HAS_PERMS_BY_NAME(?,N'OBJECT',N'EXECUTE')", "dbo." + procedure
            ).fetchone()[0]
            # Role checks may be evaluated through ownership chaining; confirm the
            # test identity can actually enter each procedure without executing it.
            if has_execute != 1:
                raise SystemExit("A07 test identity is missing a required stored-procedure permission.")
    finally:
        runner.close()


def main():
    admin = _connection("master")
    database = None
    try:
        database = _ensure_database(admin)
        for relative_path in SCHEMA_FILES:
            _execute_file(database, relative_path)
        database.cursor().execute(
            "IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL CREATE ROLE SocietasAppRole AUTHORIZATION dbo;"
        )
        _ensure_test_login(admin, database)
        for relative_path in APP_PERMISSION_FILES:
            _execute_file(database, relative_path)
        _verify(database, admin)
        print("PASS: isolated A07 schema, synthetic test login, limited permissions, and TLS connection verified.")
    finally:
        if database is not None:
            database.close()
        admin.close()


if __name__ == "__main__":
    main()

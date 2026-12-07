# SOCIETAS A00–A09 Live SQL Acceptance

Date: 2026-12-05 (Europe/Istanbul)  
Outcome: **BLOCKED** for live SQL acceptance. No migration or SQL fixture was run because no isolated disposable SQL Server target could be confirmed.

## Environment and evidence

| Check | Command/action | Result |
|---|---|---|
| Available SQL tooling | `Get-Command sqlcmd,SqlLocalDB,docker` | `sqlcmd`, `SqlLocalDB.exe`, and Docker CLI are installed. |
| LocalDB discovery | `SqlLocalDB.exe info` | Failed: LocalDB instance registry access error. |
| Read-only LocalDB connectivity | `sqlcmd -S '(localdb)\MSSQLLocalDB' -E -b -l 5 -Q "SET NOCOUNT ON; SELECT @@SERVERNAME, DB_NAME();"` | Exit 1; ODBC Driver 17 reports login timeout and server not found/not accessible. |
| Docker SQL availability | `docker ps --format '{{.Names}} {{.Status}}'` | Failed: permission denied for Docker Desktop Linux engine named pipe. |
| SQL services | `Get-Service ... MSSQL...` | Service Control Manager access denied; service state unavailable. |
| Explicit test connection settings | Presence-only check for `SOCIETAS_*`, `DB_*`, `MSSQL*` environment keys | None present; no secret values were read or logged. |
| Official requirement files | Workspace recursive name search | `Database_Project_2026-2027.pdf`, `Societas_Proje_Gereksinimleri_ve_Asamalari.docx`, and `Aşama 1 Planı.txt` not found. |

The read-only probe did not connect to any database. We did not infer that the default `Societas` target is disposable. No existing database, MDF/LDF, backup, `.env`, password, or production data was accessed, changed, restored, or removed.

## Migration sequence review

The setup script's declared order is reviewed statically only. All database application outcomes remain **BLOCKED**:

| Order | Script | Static dependency/status | Live result |
|---:|---|---|---|
| 0 | `database/create_database.sql` | Creates the named database; setup first checks that `Societas` does not exist. | BLOCKED; script not run |
| 1 | `database/schema/01_create_user_tables.sql` | Users, roles, user-role baseline. | BLOCKED |
| 2 | `database/seed/01_insert_roles.sql` | Role rows required by permission checks. | BLOCKED |
| 3 | `database/seed/02_create_club_tables.sql` | Club and membership baseline. | BLOCKED |
| 4 | `database/schema/03_core_management.sql` | A01–A04 core tables, constraints, indexes, procedures; depends on users, roles, clubs, memberships. | BLOCKED |
| 5 | `database/schema/05_create_event_participants.sql` | A05 participants; depends on users/events/club membership and event rules. | BLOCKED |
| 6 | `database/schema/06_budget_finance.sql` | A06 budget/finance objects. | BLOCKED |
| 7 | `database/schema/07_personal_rules_k5_k10.sql` | A07 rules; depends on preceding event and finance objects. | BLOCKED |
| 8 | `database/schema/08_collaborations.sql` | A08 collaboration objects. | BLOCKED |
| 9 | `database/schema/09_corporate_memory.sql` | A09 memory/handover objects. | BLOCKED |
| 10 | Create `SocietasAppRole` | Setup prerequisite for audit schema/security grants. | BLOCKED |
| 11 | `database/schema/10_audit_logs.sql` | Existing A10 login/session startup dependency; not A00–A09 feature acceptance. | BLOCKED |
| 12 | `database/security/03_core_management_app_permissions.sql` | Least-privilege A01–A05 procedure EXECUTE grants. | BLOCKED |
| 13 | `database/security/06_finance_app_permissions.sql` | A06 EXECUTE grants. | BLOCKED |
| 14 | `database/security/08_collaboration_app_permissions.sql` | A08 EXECUTE grants. | BLOCKED |
| 15 | `database/security/09_corporate_memory_app_permissions.sql` | A09 EXECUTE grants. | BLOCKED |
| 16 | `database/security/10_audit_logs_app_permissions.sql` | A10 startup dependency grants. | BLOCKED |

Only PowerShell parsing was verified. No migration compile, metadata inventory, permission query, repeat-run test, or partial-migration test was performed. The setup script checks for an existing database before calling `create_database.sql` and contains no automatic drop/reset path; this is source review, not a SQL-observed failure-safety test. Its repeated-run behavior is intentionally stop-on-existing-database, not idempotent whole-setup rerun.

## Acceptance status by stage

| Stage | Result | Evidence/remaining acceptance |
|---|---|---|
| A00 | BLOCKED | Setup and initial-account code exists; new isolated database provisioning and role grants not executed. |
| A01 | BLOCKED | Core baseline migration exists; SQL DDL and required metadata not executed or inspected. |
| A02 | BLOCKED | API tests exist; real coordinator/member identities, membership updates, role sync, and cross-club denial untested in SQL. |
| A03 | BLOCKED | API tests exist; actual transitions, coordinator approval/rejection, repeated submissions, rollback, and SQL authorization untested. |
| A04 | BLOCKED | API tests exist; overlap and stock races, cancellation release, rollback, and SQL authorization untested. |
| A05 | BLOCKED | Unit regression tests pass; `database/tests/05_verify_event_participants.sql` not executed against real DB/app identities. |
| A06 | BLOCKED | Four live finance unittest cases were skipped; SQL fixtures and transaction/idempotency paths not run. |
| A07 | BLOCKED | Nine live K5–K10 unittest cases were skipped. Official requirement mapping unavailable. |
| A08 | BLOCKED | `database/tests/08_verify_collaborations.sql` and app acceptance not executed. |
| A09 | BLOCKED | One live SQL/API acceptance unittest skipped; file isolation and two-sided handover not revalidated. |
| A10 startup dependency | BLOCKED | Two audit SQL integration tests skipped; signing key and least-privilege runtime connection not available. |

No stage is marked PASS. “BLOCKED” means the acceptance could not be run in this environment; it does not mean a test failed or the implementation is necessarily defective.

## Local test evidence

Reran `\.venv\Scripts\python.exe -m unittest discover -s tests`: 76 tests, 63 passed and 13 skipped, 0 failed. The 13 skips comprise 9 A07 SQL tests, 1 A06 finance SQL test, 1 A09 live acceptance, and 2 A10 audit SQL tests. These skips do not count as passes. Local unit tests do not establish SQL migration or live authorization acceptance.

Python compilation, `node --check` on every `app/static/js/*.js`, PowerShell parser validation for `scripts/setup_database.ps1`, and `git diff --check` passed in the preceding check pass (see `A00_A09_TEST_SONUCLARI.md`).

## Official requirement mapping

The three named official source files are absent from the workspace. The minimum numbers for views/functions, sample-data thresholds, and authoritative K5–K10 mapping are **BLOCKED**, not inferred from secondary reports. Page/section references cannot be supplied without the source files.

## Next safe steps

1. Provide access to an explicitly disposable SQL Server instance or test connection and confirm its database name/identity. Do not point the migration at the existing `Societas` database.
2. If SQL Server is local, restore access to LocalDB/SQL services or Docker Desktop's SQL service, then provision a new uniquely named test database and adapt setup only after its target safety checks are explicit.
3. Run the migrations, metadata checks, A02–A05 actor tests, A04 two-session race/rollback tests, then A06–A10 regression scripts; record each result and clean up only tagged test fixtures.
4. Supply the official PDF/DOCX/TXT sources to complete requirement traceability.

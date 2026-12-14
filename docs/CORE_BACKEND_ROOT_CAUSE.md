# Core backend SQL failures — root cause and repair

## Confirmed cause

The Flask container connects to the Docker SQL Server instance `791d7003e40e`, database `Societas`, as database user `SocietasAppLogin`, a member of `SocietasAppRole`. The SQL instance ID matched the running DB container ID; this is not an accidental LocalDB connection.

SQL Server restore history shows `Societas` was restored on 2026-11-28 from `/var/opt/mssql/backup/Societas_recovery_20261128.bak`. The tracked A03 core management schema was committed on 2026-12-07. The Docker database therefore predates that core implementation. No migration-history table was found. The fresh-install script defaults to `(localdb)\MSSQLLocalDB` and deliberately stops if `Societas` already exists, so it cannot upgrade this restored Docker database.

The app-role identity can see only one of the current core procedure names: an old `dbo.usp_Club_List` created on 2026-11-23 with `@IncludeInactive bit`, while Flask passes `@ActorUserID int`. The other required list procedures are absent. The live app role has no EXECUTE grant on that old procedure. Real HTTP calls returned SQL 229 for `/api/clubs` and SQL 2812 for `/api/event-types`, `/api/resources/halls`, `/api/resources/equipment`, and `/api/reports/hall-usage`.

The schema is from the same older lineage: `EventTypes` has `TypeName` instead of A03/A11 `EventTypeName`; `Equipment` has `TotalQuantity` instead of `Quantity`. The tracked A03 migration checks for `EventTypeName` and throws 52301 before installing its procedures. Its source must not be applied directly to this database.

## Repair design

`database/migrations/20261208_core_backend_repair.sql` is a SQLCMD entry point and runs inside one transaction. It first aligns the two legacy column names without changing stored values. Read-only computed aliases preserve the old names for legacy procedures. Existing equipment checks are replaced, with data validation, by one equivalent trusted canonical check. If the schema is already canonical, the alignment step is a no-op.

The repair then applies the reviewed A03 procedure definitions and least-privilege grants. Since A03 also defines older `sp_AllocateHall` and `sp_ReviewEvent` bodies, the repair restores only those two current A07 definitions before commit. It applies A11 reporting views/procedures and their EXECUTE grants because those report procedures were also absent from Docker `Societas`.

Pre-commit SQL checks require every A03/A11 procedure and grant, all four enabled A07 triggers, and existing A08/A09/A10 procedures plus an audit signing-key row. Any precondition or batch error stops sqlcmd; closing the connection rolls back the open transaction. The existing A08, A09, A10 and A07 trigger objects are not dropped or disabled.

## Applying to the Docker database

Run the reviewed orchestration script from the project root:

```powershell
.\scripts\migrate_live_core_backend.ps1
```

It verifies the target/prerequisites and free SQL volume, creates a fresh `COPY_ONLY, CHECKSUM` backup, verifies it with `RESTORE VERIFYONLY`, copies the tracked SQL files into the DB container, then runs the SQLCMD entry point. The `sa` password is consumed from the existing container environment and is never printed. The SQLCMD entry point supports `GO`, checks every required A03/A11 procedure and EXECUTE grant, confirms A07/A08/A09/A10 dependencies, and commits only after those checks pass. It does not use `setup_database.ps1`, which is restricted to a new database.

To validate all DDL and pre-commit checks without persisting the migration, run `.\scripts\migrate_live_core_backend.ps1 -DryRun`; it also takes and verifies a backup, then rolls the DDL transaction back. Apply once without `-DryRun` only after that succeeds.

Run read-only app-role endpoint checks after commit. Do not run successful create/update requests against live records for acceptance; if a CRUD test is needed, wrap it in an explicit transaction and roll it back.

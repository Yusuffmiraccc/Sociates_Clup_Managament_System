# Societas Docker development environment

## Current verified migration

The source database is SQL Server 2025 Express 17.0.4025.3, compatibility 170. A `COPY_ONLY, CHECKSUM` backup was written outside the repository to `D:\SocietasMigrationBackups\Societas_pre_docker_20261127.bak` and passed `RESTORE VERIFYONLY WITH CHECKSUM`. It was restored into the Docker SQL Server 2025 image (`mcr.microsoft.com/mssql/server:2025-latest`, Linux amd64; target build 17.0.5065.9). The source LocalDB was not modified.

Source and target matched on compatibility level, object-type counts (17 tables, 34 procedures, 7 triggers, 2 scalar functions, 21 FKs, 18 checks, 12 unique constraints) and table row counts at restore time. Target database volume is `sociatesclupmanagamentsystem_societas-sql-data`.

## First-time setup

1. Install Docker Desktop with Linux containers enabled.
2. Copy `.env.example` to `.env`, generate distinct strong values for `MSSQL_SA_PASSWORD`, `DB_PASSWORD`, and `SOCIETAS_SECRET_KEY`. `.env` is gitignored; do not commit or print it.
3. `docker compose config`
4. `docker compose up -d db`
5. Wait for `docker compose ps` to report SQL health `healthy`.
6. Restore a verified, compatible SQL Server backup to the `db` container. Use `RESTORE FILELISTONLY`, then `RESTORE DATABASE ... WITH MOVE` to `/var/opt/mssql/data`. Never point this at the source LocalDB or restore over an existing target without a separate backup.
7. Create a dedicated SQL login/user and `SocietasAppRole` in the restored target. Grant only the column SELECTs and stored procedure EXECUTEs the application uses; keep schema migration permissions separate. Do not use `sa` for Flask.
8. `docker compose up -d --build`

This checkout's `.env` has locally generated credentials and is excluded by `.gitignore`. The app service connects to SQL using `SERVER=db,1433`; host access is loopback only. Current host port mapping is 5060 because existing processes occupied 5057 and 5058. Override `WEB_HOST_PORT` only with an unused port.

## Operations

- Start/rebuild: `docker compose up -d --build`
- Status/health: `docker compose ps`
- Logs: `docker compose logs -f`
- Stop without deleting data: `docker compose stop`
- Restart/preserve data: `docker compose restart`
- HTTP: `http://127.0.0.1:5060/login` and `/finance`

Do not use `docker compose down -v`; it deletes persistent database data. Back up with SQL Server `BACKUP DATABASE ... WITH CHECKSUM`; verify with `RESTORE VERIFYONLY ... WITH CHECKSUM`. Keep backups outside the repository and test restores to a separate target.

## Verified in this migration attempt

- Compose config valid; official SQL Server 2025 image pulled and used.
- Source backup validated and restored. Target SQL Server 2025 Linux CU11, compatibility 170.
- Target-only `SocietasAppLogin` and `SocietasAppRole` created; server sysadmin membership check returned 0. Flask connected as `SocietasAppLogin` to database `Societas`; `usp_ClubBudget_List` executed.
- Anonymous `/finance` returned 302 to `/login`; `/login` returned 200.
- Live A06 finance API test: 1/1 passed. Budget/expense/payment creation returned 201; unauthorized approval 403; authorized approval 200; overpayment and overbudget decision 400. Tagged fixtures were cleaned.
- Standard Python suite: 32 run, 22 passed, 10 skipped (opt-in live A06/A07 cases). A05 SQL rollback checks: 7/7 passed. A07 live SQL suite: 9/9 passed.
- Persistence marker was present after restarting both containers and removed after verification. Finance tables had zero rows after fixture cleanup.

The Docker Flask endpoint is on 5060 in this environment. Do not infer that a browser login or full UI workflow was verified; HTTP was checked without authenticating a real user. Existing Windows Flask processes on 5057 and 5058 were left untouched.

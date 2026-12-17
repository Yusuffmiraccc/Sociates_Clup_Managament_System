# Societas — Student Club Management System

Societas is a web-based student club management application for handling club records, event requests, room and equipment allocations, participant registrations, budgets, expense approvals, payments, inter-club collaboration, institutional handover records, audit events, and management reporting.

The application uses a Flask backend and Microsoft SQL Server. Its database layer contains the schema, constraints, stored procedures, triggers, functions, views, and security permissions used to enforce business rules.

> **Project status:** This repository contains implementation and test code, but a successful automated test run does not by itself prove that every workflow has been accepted on the target SQL Server version or through a browser-based end-to-end test. Review the test results and the limitations below before presenting or deploying the application.

## Contents

- [Features](#features)
- [Technology stack](#technology-stack)
- [Application roles](#application-roles)
- [Repository layout](#repository-layout)
- [Requirements](#requirements)
- [Configuration](#configuration)
- [Database setup](#database-setup)
- [Run with Docker Compose](#run-with-docker-compose)
- [Run locally on Windows](#run-locally-on-windows)
- [Tests and validation](#tests-and-validation)
- [Security notes](#security-notes)
- [Known validation limits](#known-validation-limits)
- [Course submission information](#course-submission-information)

## Features

- Authentication and role-aware access control.
- Club and membership management.
- Event types, event applications, review decisions, and cancellation workflows.
- Room and equipment allocation.
- Participant registration and duplicate-registration protection.
- Budgets, expense requests, approvals, payment records, and financial controls.
- Student-specific database rules K5–K10.
- Inter-club collaboration, invitations, and task coordination.
- Institutional memory, documents, decisions, tasks, and management handover.
- Audit-related database and application workflows.
- SQL-backed reporting for management decisions.

Feature availability in the codebase should not be interpreted as proof that every feature has passed live database and browser acceptance testing.

## Technology stack

| Layer | Technology |
|---|---|
| Backend | Python, Flask, Jinja2 |
| Frontend | HTML, CSS, vanilla JavaScript |
| Database | Microsoft SQL Server |
| Database access | `pyodbc`, Microsoft ODBC Driver 18 |
| Web server in containers | Gunicorn |
| Container orchestration | Docker Compose |
| Automated tests | pytest and Python `unittest` |
| Version control | Git and GitHub |

The repository has been exercised against SQL Server 2025 in the development environment. SQL Server 2016 compatibility and installation must be verified separately before claiming that the application has been validated on SQL Server 2016.

## Application roles

- **Student Affairs Coordinator** — manages shared definitions and oversees applications, allocations, and related workflows.
- **Club Representative** — manages the representative's club-related activity, applications, participants, and permitted collaboration tasks.
- **Financial Officer** — reviews budget and expense workflows and manages permitted payment and financial records.

Authorization must be enforced by the server and database operations where applicable. Hiding a control in the browser is not, by itself, an access-control mechanism.

## Repository layout

```text
.
├── app/                  # Flask application, routes, templates, static assets
├── database/
│   ├── schema/            # Database schema and feature migrations
│   ├── seed/              # Initial/reference data scripts
│   ├── security/          # Database principals and permission scripts
│   └── tests/             # SQL-oriented test scripts, where present
├── scripts/               # Setup and development utilities
├── tests/                 # Python automated tests
├── certs/                 # Local development certificates; do not publish private keys
├── .env.example           # Configuration template without real secrets
├── .gitignore
├── .dockerignore
├── Dockerfile
├── compose.yaml
├── requirements.txt
├── README.md
└── Benioku.txt             # Course-required run instructions and student-specific details
```

Local virtual environments, caches, database files, private keys, `.env` files, backups, and generated test output should not be committed.

## Requirements

For a local Windows development environment:

- Windows 10/11.
- Python compatible with the pinned dependencies.
- Microsoft SQL Server and a supported Microsoft ODBC driver.
- Git.
- For container-based execution: Docker Desktop with Linux containers enabled.

The Docker Compose configuration uses a SQL Server 2025 Express image and ODBC Driver 18 in the web container. Ensure that the required SQL Server EULA and licensing conditions are satisfied.

## Configuration

1. Copy `.env.example` to `.env` in the repository root.
2. Replace every example value with a strong, unique local value.
3. Confirm that the database name, host/port, login, and connection settings match the SQL Server instance you intend to use.
4. Keep `.env` out of Git. Never put real passwords, signing keys, access tokens, or connection strings in this README or `Benioku.txt`.

PowerShell:

```powershell
Copy-Item .env.example .env
```

The `.env.example` file is a template only. Its sample values are not production credentials and must be replaced before use.

## Database setup

**Important:** Treat database initialization scripts as setup tools, not as a reset procedure. Do not run them against a database containing data you need to preserve.

For a new, empty Windows LocalDB instance, the repository provides a setup script:

```powershell
.\scripts\setup_database.ps1 -ServerInstance '(localdb)\MSSQLLocalDB'
```

The script is intended for a new database and stops if the target `Societas` database already exists. It does not automatically restore or delete an existing database. Review the script and verify the target server and database before running it.

For SQL Server in Docker, use an empty/test instance and apply the schema, seed, and security scripts in the intended migration order using an appropriately privileged SQLCMD session. Do not assume that the LocalDB setup script supports SQL authentication inside a container.

Before applying migrations to an existing database:

1. Confirm the SQL Server instance and database name.
2. Create and verify a recoverable backup.
3. Review the migration scripts and their execution order.
4. Confirm that the scripts are appropriate for that database.
5. Run the procedure in a disposable test environment first whenever possible.

The application runtime should use a dedicated least-privilege database principal. Administrative credentials should not be used by the web application.

## Run with Docker Compose

1. Install and start Docker Desktop with Linux containers enabled.
2. Create `.env` from `.env.example` and configure strong local values.
3. Validate the Compose configuration:

   ```powershell
   docker compose config --quiet
   ```

4. Start the database service:

   ```powershell
   docker compose up -d db
   ```

5. Wait for the SQL Server health check to pass.
6. Initialize a **new, empty** database using the appropriate schema, seed, and security scripts. Confirm the target instance and database first.
7. Provision the dedicated application database principal and the required audit-signing configuration using the repository's relevant scripts and procedures.
8. Create the initial coordinator account using the project's supported provisioning flow.
9. Start or rebuild the application:

   ```powershell
   docker compose up -d --build
   ```

10. Open the login page:

    `http://127.0.0.1:8080/login`

    The host port may differ if `WEB_HOST_PORT` is configured in the local Compose environment.

Useful diagnostics:

```powershell
docker compose ps
docker compose logs --tail 100 web
docker compose logs --tail 100 db
```

Do not delete Docker volumes as a troubleshooting shortcut; a volume may contain persistent database or uploaded-document data.

## Run locally on Windows

Create and activate a virtual environment, then install the dependencies:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
```

Configure `SOCIETAS_SECRET_KEY` and `SOCIETAS_DB_CONNECTION` in the process environment with values appropriate for your local instance. Do not commit those values.

Start Flask:

```powershell
python -m flask --app app:create_app run --host 127.0.0.1 --port 5057
```

The local Python command does not provision SQL Server, create the database principal, or run migrations automatically. Complete and verify the database setup first.

## Tests and validation

Run the standard Python test suite:

```powershell
python -m pytest -q
```

Additional checks:

```powershell
python -m unittest discover -s tests -v
python -m compileall -q app tests
docker compose config --quiet
git diff --check
```

For JavaScript files, use Node.js syntax checks as appropriate:

```powershell
node --check app/static/js/finance.js
node --check app/static/js/participants.js
node --check app/static/js/events.js
```

Run live SQL integration tests only when their documented prerequisites are satisfied and the connection is confirmed to point to an isolated test database. Never point destructive or fixture-writing tests at a database containing real or required data.

**Latest test result reported during project cleanup:** `139 passed, 21 skipped`. Skipped tests are not evidence of successful live integration. Review the skip reasons and separately demonstrate the required database rules and workflows during the presentation.

## Security notes

- Never commit `.env`, passwords, signing keys, private TLS keys, database backups, or real user data.
- The `certs/dev/` directory is for local development certificate material; private keys must remain local.
- Rotate any credential that has been published in a public repository. Deleting a file from the latest commit does not erase it from earlier Git history.
- Use password hashing for application accounts and unique, strong secrets for local services.
- Use parameterized SQL calls; do not build SQL statements by concatenating untrusted input.
- Enforce authorization on the server and in database operations as appropriate.
- Keep database backups protected and verify recovery procedures.
- Before a public release, inspect tracked files and Git history for secrets.

## Known validation limits

- The latest reported automated test run passed 139 tests and skipped 21. The skip reasons must be reviewed before making a full acceptance claim.
- The development environment has used SQL Server 2025. Validation on SQL Server 2016 has not been established by that fact.
- Automated unit tests do not replace live SQL Server acceptance tests, browser end-to-end tests, or the live demonstration required by the course.
- Confirm the current database name and target instance before executing any SQL setup, migration, or test script.

## Course submission information

The course-required `Benioku.txt` is maintained separately from this README. It must contain the project letter, S and R values, the student's six assigned rule numbers, clear run instructions, a test username and password for each role, and the SQL Server version used.

For this project, the recorded student-specific values are:

- Project letter: **D**
- S: **16**
- R: **5**
- Assigned rules: **K5, K6, K7, K8, K9, K10**

The test account credentials must be verified against the actual local/test database and entered in the submission copy of `Benioku.txt`. Do not publish reusable passwords in a public GitHub repository.

param(
    [string]$ServerInstance = '(localdb)\MSSQLLocalDB',
    [string]$SqlCmdPath = 'sqlcmd'
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot

try { $null = Get-Command $SqlCmdPath -ErrorAction Stop }
catch { throw "sqlcmd was not found. Install SQL Server command-line tools and retry." }

# Fresh-database-only. Never restore, drop, overwrite, or migrate an existing DB.
& $SqlCmdPath -S $ServerInstance -E -b -l 8 -Q "IF DB_ID(N'Societas') IS NOT NULL THROW 52980,N'Societas already exists. Setup stopped without changing it; use a separate disposable SQL Server instance for a clean install.',1;"
if ($LASTEXITCODE -ne 0) { throw 'Could not confirm Societas is absent; no project SQL was applied.' }

function Invoke-SocietasSqlFile([string]$RelativePath) {
    $file = Join-Path $repoRoot $RelativePath
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "Required setup file is missing: $RelativePath" }
    & $SqlCmdPath -S $ServerInstance -E -b -l 15 -i $file
    if ($LASTEXITCODE -ne 0) { throw "SQL setup failed at $RelativePath. Societas may be partially initialized; this script did not drop or reset it." }
}

Invoke-SocietasSqlFile 'database/create_database.sql'
Invoke-SocietasSqlFile 'database/schema/01_create_user_tables.sql'
Invoke-SocietasSqlFile 'database/seed/01_insert_roles.sql'
Invoke-SocietasSqlFile 'database/seed/02_create_club_tables.sql'
Invoke-SocietasSqlFile 'database/schema/03_core_management.sql'
Invoke-SocietasSqlFile 'database/schema/05_create_event_participants.sql'
Invoke-SocietasSqlFile 'database/schema/06_budget_finance.sql'
Invoke-SocietasSqlFile 'database/schema/07_personal_rules_k5_k10.sql'
Invoke-SocietasSqlFile 'database/schema/08_collaborations.sql'
Invoke-SocietasSqlFile 'database/schema/09_corporate_memory.sql'

# Existing A10 audit schema is a startup dependency of login/session context.
$roleSql = "IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL CREATE ROLE SocietasAppRole AUTHORIZATION dbo;"
& $SqlCmdPath -S $ServerInstance -E -b -l 8 -d Societas -Q $roleSql
if ($LASTEXITCODE -ne 0) { throw 'Could not create the application-role prerequisite for audit schema.' }
Invoke-SocietasSqlFile 'database/schema/10_audit_logs.sql'
Invoke-SocietasSqlFile 'database/schema/11_reporting.sql'
Invoke-SocietasSqlFile 'database/schema/12_auth_authorization.sql'
Invoke-SocietasSqlFile 'database/security/03_core_management_app_permissions.sql'
Invoke-SocietasSqlFile 'database/security/06_finance_app_permissions.sql'
Invoke-SocietasSqlFile 'database/security/08_collaboration_app_permissions.sql'
Invoke-SocietasSqlFile 'database/security/09_corporate_memory_app_permissions.sql'
Invoke-SocietasSqlFile 'database/security/10_audit_logs_app_permissions.sql'
Invoke-SocietasSqlFile 'database/security/11_reporting_app_permissions.sql'
Invoke-SocietasSqlFile 'database/security/12_auth_authorization_app_permissions.sql'

Write-Output 'Societas schema setup completed on the confirmed-new database. No sample user, club, or transaction data was inserted.'
Write-Output 'Next: create the initial coordinator, provision a restricted app login, configure the audit signing key, and verify permissions.'

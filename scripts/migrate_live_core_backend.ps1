param([switch]$DryRun)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$databaseRoot = Join-Path $repoRoot 'database'
$migrationPath = '/tmp/societas_database/migrations/20261208_core_backend_repair.sql'
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$backupPath = "/var/opt/mssql/data/Societas_pre_core_backend_$stamp.bak"

Push-Location $repoRoot
try {
    $diskLine = docker compose exec -T db sh -lc 'df -Pk /var/opt/mssql/data | tail -n 1'
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect SQL Server backup volume; no migration was started.' }
    $diskFields = ($diskLine -split '\s+') | Where-Object { $_ }
    if ($diskFields.Count -lt 4 -or [long]$diskFields[3] -lt 50000) {
        throw 'SQL Server backup volume has less than 50 MB free; no migration was started.'
    }

    $preflightSql = @'
SET NOCOUNT ON;
IF DB_NAME()<>N'Societas' THROW 52830,N'Connected database is not Societas.',1;
IF DATABASEPROPERTYEX(N'Societas',N'Status')<>N'ONLINE' THROW 52831,N'Societas is not online.',1;
IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL OR DATABASE_PRINCIPAL_ID(N'SocietasAppLogin') IS NULL
    THROW 52832,N'Existing application role or login mapping is missing.',1;
IF NOT EXISTS(SELECT 1 FROM sys.database_role_members WHERE member_principal_id=DATABASE_PRINCIPAL_ID(N'SocietasAppLogin') AND role_principal_id=DATABASE_PRINCIPAL_ID(N'SocietasAppRole'))
    THROW 52833,N'SocietasAppLogin is not a member of SocietasAppRole.',1;
IF OBJECT_ID(N'dbo.AuditSigningKeys',N'U') IS NULL OR NOT EXISTS(SELECT 1 FROM dbo.AuditSigningKeys)
    THROW 52834,N'Existing A10 signing-key state is missing.',1;
SELECT DB_NAME() AS database_name,@@SERVERNAME AS instance_name,N'preflight passed' AS result;
'@
    $preflightSql | docker compose exec -T db sh -lc '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -d Societas -b -W -s "|" -P "$MSSQL_SA_PASSWORD"'
    if ($LASTEXITCODE -ne 0) { throw 'SQL preflight failed; no backup or migration was started.' }

    $backupSql = @"
BACKUP DATABASE [Societas] TO DISK=N'$backupPath' WITH COPY_ONLY,CHECKSUM,INIT,STATS=10;
"@
    $backupSql | docker compose exec -T db sh -lc '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -d master -b -r1 -P "$MSSQL_SA_PASSWORD"'
    if ($LASTEXITCODE -ne 0) { throw 'Societas backup failed; no migration was started.' }

    $verifySql = @"
RESTORE VERIFYONLY FROM DISK=N'$backupPath' WITH CHECKSUM;
"@
    $verifyOutput = $verifySql | docker compose exec -T db sh -lc '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -d master -b -r1 -W -P "$MSSQL_SA_PASSWORD"'
    if ($LASTEXITCODE -ne 0 -or $verifyOutput -notmatch 'backup set.*valid') {
        throw 'Fresh backup verification failed; no migration was started.'
    }

    docker compose cp $databaseRoot db:/tmp/societas_database
    if ($LASTEXITCODE -ne 0) { throw 'Could not copy reviewed SQL sources into the SQL container; no migration was started.' }

    $dryRunValue = if ($DryRun) { '1' } else { '0' }
    $repairCommand = '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -d master -b -r1 -P "$MSSQL_SA_PASSWORD" -v MigrationRoot=/tmp/societas_database DryRun={0} -i {1}' -f $dryRunValue,$migrationPath
    docker compose exec -T db sh -lc $repairCommand
    if ($LASTEXITCODE -ne 0) {
        throw 'Core backend repair failed. SQLCMD stopped and the transaction was rolled back; inspect the SQL error before retrying.'
    }

    $mode = if ($DryRun) { 'Dry run passed and rolled back' } else { 'Core backend repair committed' }
    Write-Output "$mode. Verified backup: $backupPath"
}
finally {
    Pop-Location
}

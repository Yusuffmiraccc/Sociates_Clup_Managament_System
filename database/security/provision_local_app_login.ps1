$ErrorActionPreference = 'Stop'

$secretDirectory = Join-Path $env:LOCALAPPDATA 'Societas'
$credentialPath = Join-Path $secretDirectory 'app-login.credential.xml'
if (Test-Path -LiteralPath $credentialPath) {
    throw "A DPAPI app credential already exists at $credentialPath. This script will not replace it. Review the existing login and credential manually."
}

$appPassword = [Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
$env:SOCIETAS_APP_SQL_PASSWORD = $appPassword

@'
import os
import pyodbc

password = os.environ['SOCIETAS_APP_SQL_PASSWORD']
connection = pyodbc.connect(
    'DRIVER={ODBC Driver 18 for SQL Server};'
    r'SERVER=(localdb)\MSSQLLocalDB;DATABASE=Societas;'
    'Trusted_Connection=yes;Encrypt=no;', autocommit=False,
)
try:
    cursor = connection.cursor()
    cursor.execute("SELECT 1 FROM sys.server_principals WHERE name=N'SocietasAppLogin'")
    escaped = password.replace("'", "''")
    if cursor.fetchone():
        raise RuntimeError('SocietasAppLogin already exists; refusing to change its password or permissions.')
    cursor.execute("EXEC(N'CREATE LOGIN [SocietasAppLogin] WITH PASSWORD = N''" + escaped + "'', CHECK_POLICY=ON, CHECK_EXPIRATION=OFF')")
    cursor.execute("IF DATABASE_PRINCIPAL_ID(N'SocietasAppLogin') IS NULL CREATE USER [SocietasAppLogin] FOR LOGIN [SocietasAppLogin]")
    cursor.execute("IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL CREATE ROLE [SocietasAppRole] AUTHORIZATION dbo")
    cursor.execute("IF NOT EXISTS (SELECT 1 FROM sys.database_role_members drm JOIN sys.database_principals r ON r.principal_id=drm.role_principal_id JOIN sys.database_principals m ON m.principal_id=drm.member_principal_id WHERE r.name=N'SocietasAppRole' AND m.name=N'SocietasAppLogin') ALTER ROLE [SocietasAppRole] ADD MEMBER [SocietasAppLogin]")
    cursor.execute("GRANT SELECT (UserID, FullName, Email, PasswordHash, IsActive) ON dbo.Users TO SocietasAppRole")
    cursor.execute("GRANT SELECT (EventParticipantID, EventID, UserID, Status, CreatedAt, UpdatedAt) ON dbo.EventParticipants TO SocietasAppRole")
    for procedure in (
        'usp_Club_List', 'usp_Club_Save', 'usp_Club_Users', 'usp_Club_UserCandidates',
        'usp_ClubMembership_Save', 'usp_EventType_List', 'usp_EventType_Save',
        'usp_Event_List', 'usp_Event_SaveDraft', 'usp_Event_Submit', 'usp_Event_Cancel',
        'sp_ReviewEvent', 'usp_Hall_List', 'usp_Hall_Save', 'usp_Equipment_List',
        'usp_Equipment_Save', 'usp_Resource_AllocateHall', 'usp_HallAllocation_List',
        'usp_HallAllocation_Release', 'usp_EquipmentAllocation_Save',
        'usp_EquipmentAllocation_Release', 'usp_EventParticipant_List',
        'usp_EventParticipant_Register', 'usp_EventParticipant_SetStatus',
        'usp_ClubBudget_List', 'usp_ClubBudget_Save', 'usp_ExpenseRequest_List',
        'usp_ExpenseRequest_Create', 'usp_ExpenseRequest_Submit',
        'usp_ExpenseRequest_Decide', 'usp_Payment_List', 'usp_Payment_Create',
    ):
        cursor.execute(f'GRANT EXECUTE ON dbo.{procedure} TO SocietasAppRole')
    connection.commit()
finally:
    connection.close()
'@ | & .\.venv\Scripts\python.exe -
 $provisionExitCode = $LASTEXITCODE
Remove-Item Env:SOCIETAS_APP_SQL_PASSWORD -ErrorAction SilentlyContinue
if ($provisionExitCode -ne 0) { throw 'Could not provision the LocalDB application login.' }

New-Item -ItemType Directory -Path $secretDirectory -Force | Out-Null
$securePassword = ConvertTo-SecureString $appPassword -AsPlainText -Force
[PSCredential]::new('SocietasAppLogin', $securePassword) |
    Export-Clixml -LiteralPath $credentialPath -Force
Remove-Item Env:SOCIETAS_APP_SQL_PASSWORD -ErrorAction SilentlyContinue
Remove-Variable appPassword, securePassword -ErrorAction SilentlyContinue
Write-Output "SocietasAppLogin provisioned with least-privilege rights. DPAPI credential stored at $credentialPath"

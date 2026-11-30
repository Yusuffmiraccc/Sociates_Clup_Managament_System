param([int]$Port = 5000)

$ErrorActionPreference = 'Stop'
$credentialPath = Join-Path $env:LOCALAPPDATA 'Societas\app-login.credential.xml'
if (-not (Test-Path -LiteralPath $credentialPath)) {
    throw "App login credential not found. Run database/security/provision_local_app_login.ps1 first."
}

$credential = Import-Clixml -LiteralPath $credentialPath
$password = $credential.GetNetworkCredential().Password
try {
    $env:SOCIETAS_DB_CONNECTION = "DRIVER={ODBC Driver 18 for SQL Server};SERVER=(localdb)\MSSQLLocalDB;DATABASE=Societas;UID=SocietasAppLogin;PWD=$password;Encrypt=no;"
    $env:SOCIETAS_SECRET_KEY = [Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    & .\.venv\Scripts\python.exe -m flask --app app:create_app run --host 127.0.0.1 --port $Port
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
finally {
    Remove-Item Env:SOCIETAS_DB_CONNECTION, Env:SOCIETAS_SECRET_KEY -ErrorAction SilentlyContinue
    Remove-Variable password -ErrorAction SilentlyContinue
}

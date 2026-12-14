import os
import getpass
import pyodbc
from pathlib import Path
from werkzeug.security import generate_password_hash

def load_env():
    for line in Path(".env").read_text(encoding="utf-8-sig").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        os.environ.setdefault(key.strip(), value.strip().strip('"').strip("'"))

load_env()

email = "coordinator.test@societas.local"
password = getpass.getpass("Yeni parola: ")
confirmation = getpass.getpass("Yeni parolayi tekrar girin: ")

if not password or password != confirmation:
    raise SystemExit("HATA: Parola bos olamaz ve iki giris eslesmelidir.")

db_user = "sa"
db_password = os.environ.get("MSSQL_SA_PASSWORD")

if not db_user or not db_password:
    raise SystemExit(".env icinde DB_USER veya DB_PASSWORD bulunamadi.")

def odbc_quote(value):
    return "{" + value.replace("}", "}}") + "}"

connection_string = (
    "DRIVER={ODBC Driver 18 for SQL Server};"
    "SERVER=127.0.0.1,14335;"
    "DATABASE=Societas;"
    f"UID={odbc_quote(db_user)};"
    f"PWD={odbc_quote(db_password)};"
    "Encrypt=yes;"
    "TrustServerCertificate=no;"
    "HostNameInCertificate=db;"
)

try:
    with pyodbc.connect(connection_string, autocommit=False) as conn:
        cursor = conn.cursor()
        cursor.execute("SELECT DB_NAME()")
        active_database = cursor.fetchone()[0]
        if active_database != "Societas":
            raise SystemExit(
                f"Refusing password update: expected Societas, connected to {active_database}."
            )
        cursor.execute(
            "SELECT UserID FROM dbo.Users WHERE Email = ? AND IsActive = 1",
            email,
        )
        row = cursor.fetchone()

        if row is None:
            raise SystemExit("Aktif kullanici bulunamadi; hicbir degisiklik yapilmadi.")

        password_hash = generate_password_hash(password, method="scrypt")
        cursor.execute(
            "UPDATE dbo.Users SET PasswordHash = ? WHERE UserID = ?",
            password_hash,
            row[0],
        )
        if cursor.rowcount != 1:
            raise RuntimeError("Tam olarak bir kullanici guncellenmedi.")

        conn.commit()
        print(f"Parola guncellendi. E-posta: {email}")
finally:
    password = None
    confirmation = None

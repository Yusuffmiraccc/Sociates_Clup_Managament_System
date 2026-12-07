
import getpass
import os

import pyodbc
from werkzeug.security import generate_password_hash


def main():
    connection_string = os.environ.get("SOCIETAS_ADMIN_DB_CONNECTION")
    if not connection_string:
        raise SystemExit("Set SOCIETAS_ADMIN_DB_CONNECTION to an approved administrator connection for the new database.")
    full_name = input("Coordinator full name: ").strip()
    email = input("Coordinator email: ").strip()
    password = getpass.getpass("Coordinator password: ")
    confirmation = getpass.getpass("Confirm password: ")
    if not full_name or len(full_name) > 100 or not email or len(email) > 255:
        raise SystemExit("Name or email is invalid.")
    if not password or password != confirmation:
        raise SystemExit("Passwords are empty or do not match.")
    password_hash = generate_password_hash(password, method="scrypt")
    del password, confirmation

    db = pyodbc.connect(connection_string, autocommit=False)
    try:
        cursor = db.cursor()
        if cursor.execute("SELECT 1 FROM dbo.Users WHERE Email=?", email).fetchone():
            raise RuntimeError("This email already exists. Existing accounts are never modified by this script.")
        role = cursor.execute("SELECT RoleID FROM dbo.Roles WHERE RoleName=?", "Student Affairs Coordinator").fetchone()
        if not role:
            raise RuntimeError("Coordinator role is missing; apply the role seed first.")
        cursor.execute("INSERT dbo.Users(FullName,Email,PasswordHash,IsActive) VALUES(?,?,?,1)", full_name, email, password_hash)
        user_id = cursor.execute("SELECT CONVERT(int,SCOPE_IDENTITY())").fetchone()[0]
        cursor.execute("INSERT dbo.UserRoles(UserID,RoleID) VALUES(?,?)", user_id, role[0])
        db.commit()
        print("Coordinator account created.")
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()


if __name__ == "__main__":
    main()

"""Read-only authentication against the existing Societas Users table."""

from app.repositories.participants import connect
from werkzeug.security import check_password_hash


class AuthRepository:
    def __init__(self, connection_factory=connect):
        self.connection_factory = connection_factory

    def authenticate(self, email, password):
        with self.connection_factory() as db:
            cursor = db.cursor()
            cursor.execute(
                "SELECT UserID, PasswordHash, IsActive FROM dbo.Users WHERE Email = ?",
                email,
            )
            row = cursor.fetchone()
        if not row or not row[2] or not row[1]:
            return None
        try:
            return int(row[0]) if check_password_hash(row[1], password) else None
        except (ValueError, TypeError):
            return None

    def current_roles(self):
        """Resolve the active actor's current roles through its signed SQL context."""
        with self.connection_factory() as db:
            cursor = db.cursor()
            cursor.execute("EXEC dbo.usp_Auth_CurrentRoles")
            roles = [row[0] for row in cursor.fetchall()]
            db.commit()
            return roles

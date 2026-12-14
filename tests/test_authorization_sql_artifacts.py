from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
SCHEMA = (ROOT / "database" / "schema" / "12_auth_authorization.sql").read_text(encoding="utf-8")
PERMISSIONS = (ROOT / "database" / "security" / "12_auth_authorization_app_permissions.sql").read_text(encoding="utf-8")
SETUP = (ROOT / "scripts" / "setup_database.ps1").read_text(encoding="utf-8")


class AuthorizationSqlArtifactTests(unittest.TestCase):
    def test_current_roles_comes_from_signed_actor_context(self):
        self.assertIn("CREATE OR ALTER PROCEDURE dbo.usp_Auth_CurrentRoles", SCHEMA)
        self.assertIn("WITH EXECUTE AS OWNER", SCHEMA)
        self.assertIn("EXEC dbo.usp_Audit_ResolveContext", SCHEMA)
        self.assertIn("@ActorKind<>'USER' OR @ActorUserID IS NULL", SCHEMA)
        self.assertIn("u.UserID=@ActorUserID AND u.IsActive=1", SCHEMA)

    def test_app_role_receives_only_execute_on_the_role_procedure(self):
        self.assertIn("GRANT EXECUTE ON dbo.usp_Auth_CurrentRoles TO SocietasAppRole", PERMISSIONS)
        self.assertNotIn("GRANT SELECT", PERMISSIONS.upper())
        self.assertIn("database/schema/12_auth_authorization.sql", SETUP)
        self.assertIn("database/security/12_auth_authorization_app_permissions.sql", SETUP)


if __name__ == "__main__":
    unittest.main()

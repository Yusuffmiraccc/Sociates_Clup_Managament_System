import unittest
from pathlib import Path

from _sqlserver_safety import require_connection_target, require_current_database, require_strict_tls


class _FakeCursor:
    def __init__(self, database):
        self.database = database
        self.statement = None

    def execute(self, statement):
        self.statement = statement

    def fetchone(self):
        return (self.database,)


class _FakeConnection:
    def __init__(self, database):
        self._cursor = _FakeCursor(database)
        self.rolled_back = False

    def cursor(self):
        return self._cursor

    def rollback(self):
        self.rolled_back = True


class SqlServerSafetyTests(unittest.TestCase):
    def test_connection_target_requires_exact_database_and_endpoint(self):
        connection = (
            "DRIVER={ODBC Driver 18 for SQL Server};SERVER={a07-db,1433};"
            "DATABASE=Societas;PWD={secret;value};Encrypt=yes;TrustServerCertificate=no;"
        )
        require_connection_target(connection, "Societas", expected_server="a07-db,1433")

    def test_connection_target_rejects_authoritative_database(self):
        with self.assertRaisesRegex(RuntimeError, "Societas_A06_Test"):
            require_connection_target("SERVER=db,1433;DATABASE=Societas_Import", "Societas_A06_Test")

    def test_connection_target_rejects_wrong_server(self):
        with self.assertRaisesRegex(RuntimeError, "isolated"):
            require_connection_target(
                "SERVER=db,1433;DATABASE=Societas",
                "Societas",
                expected_server="a07-db,1433",
            )

    def test_strict_tls_requires_encryption_and_certificate_validation(self):
        require_strict_tls(
            "SERVER=db,1433;DATABASE=Societas_A11_Test;Encrypt=yes;TrustServerCertificate=no"
        )
        for connection in (
            "SERVER=db,1433;DATABASE=Societas_A11_Test;Encrypt=no;TrustServerCertificate=no",
            "SERVER=db,1433;DATABASE=Societas_A11_Test;Encrypt=yes;TrustServerCertificate=yes",
        ):
            with self.subTest(connection=connection), self.assertRaisesRegex(RuntimeError, "require Encrypt"):
                require_strict_tls(connection)

    def test_audit_key_provisioning_rejects_relaxed_tls(self):
        root = Path(__file__).resolve().parents[1]
        source = (root / "scripts" / "provision_audit_signing_key.py").read_text(encoding="utf-8-sig")
        self.assertIn("_require_strict_tls(connection_string)", source)
        self.assertIn("TrustServerCertificate=no", source)
        self.assertIn("HostNameInCertificate=db", source)
        self.assertNotIn("TrustServerCertificate=yes", source)

    def test_password_reset_requires_strict_tls_and_societas_database(self):
        root = Path(__file__).resolve().parents[1]
        source = (root / "reset_docker_user_password.py").read_text(encoding="utf-8-sig")
        self.assertIn("TrustServerCertificate=no", source)
        self.assertIn("HostNameInCertificate=db", source)
        self.assertNotIn("TrustServerCertificate=yes", source)
        self.assertIn('cursor.execute("SELECT DB_NAME()")', source)
        self.assertIn('active_database != "Societas"', source)

    def test_active_database_is_checked_before_write(self):
        connection = _FakeConnection("Societas_Import")
        with self.assertRaisesRegex(RuntimeError, "Societas_A06_Test"):
            require_current_database(connection, "Societas_A06_Test")
        self.assertTrue(connection.rolled_back)
        self.assertEqual(connection._cursor.statement, "SELECT DB_NAME()")

    def test_active_database_accepts_exact_disposable_database(self):
        connection = _FakeConnection("Societas_A11_Test")
        require_current_database(connection, "Societas_A11_Test")
        self.assertFalse(connection.rolled_back)

    def test_fixture_sql_scripts_are_locked_to_stage_specific_test_databases(self):
        root = Path(__file__).resolve().parents[1]
        for path in (root / "database" / "tests").glob("06_*.sql"):
            with self.subTest(script=path.name):
                self.assertIn("DB_NAME() <> N'Societas_A06_Test'", path.read_text(encoding="utf-8-sig"))
                self.assertNotIn("USE Societas;", path.read_text(encoding="utf-8-sig"))

    def test_live_suites_use_explicit_test_database_guards(self):
        root = Path(__file__).resolve().parents[1]
        expected = {
            "test_finance_live_sqlserver.py": "Societas_A06_Test",
            "test_a08_live_sqlserver.py": "Societas_A08_Test",
            "test_corporate_memory_live_sqlserver.py": "Societas_A09_Test",
            "test_audit_live_sqlserver.py": "Societas_A10_Test",
            "test_reporting_live_sqlserver.py": "Societas_A11_Test",
        }
        for filename, database in expected.items():
            with self.subTest(filename=filename):
                source = (root / "tests" / filename).read_text(encoding="utf-8-sig")
                self.assertIn(database, source)
                self.assertIn("require_current_database", source)
                self.assertIn("require_strict_tls", source)
        a07 = (root / "tests" / "test_asama07_live_sqlserver.py").read_text(encoding="utf-8-sig")
        self.assertIn('expected_server="a07-db,1433"', a07)
        self.assertIn('require_current_database(db, "Societas"', a07)


if __name__ == "__main__":
    unittest.main()

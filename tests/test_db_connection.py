import os
import unittest
from unittest.mock import Mock, patch

from app.repositories.participants import connect


class DatabaseConnectionConfigurationTests(unittest.TestCase):
    def test_database_connection_requires_explicit_identity_configuration(self):
        with patch.dict(os.environ):
            os.environ.pop("SOCIETAS_DB_CONNECTION", None)
            with patch("app.repositories.participants.pyodbc.connect") as driver_connect:
                with self.assertRaisesRegex(RuntimeError, "SOCIETAS_DB_CONNECTION"):
                    connect()
                driver_connect.assert_not_called()

    def test_database_connection_uses_explicit_environment_value(self):
        db = Mock()
        cursor = db.cursor.return_value
        with patch.dict(os.environ, {
            "SOCIETAS_DB_CONNECTION": "DRIVER={Test Driver};SERVER=test;",
            "SOCIETAS_SECRET_KEY": "unit-test-secret-that-is-at-least-32-bytes-long",
        }):
            with patch("app.repositories.participants.pyodbc.connect", return_value=db) as driver_connect:
                self.assertIs(connect(), db)
        driver_connect.assert_called_once_with("DRIVER={Test Driver};SERVER=test;", autocommit=False)
        self.assertGreaterEqual(cursor.execute.call_count, 4)
        self.assertIn("sp_set_session_context", cursor.execute.call_args_list[-1].args[0])


if __name__ == "__main__":
    unittest.main()

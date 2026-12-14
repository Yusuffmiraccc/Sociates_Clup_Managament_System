import unittest
from unittest.mock import Mock, patch

import pyodbc

from app import create_app


class ReportingApiTests(unittest.TestCase):
    def setUp(self):
        self.repository = Mock()
        self.repository.run.return_value = [{"EventID": 7, "StartDateTime": None}]
        self.app = create_app({
            "TESTING": True,
            "SECRET_KEY": "stage12-test-secret-which-is-at-least-32-bytes",
            "REPORTING_REPOSITORY": self.repository,
        })
        self.client = self.app.test_client()

    def login(self, actor=23):
        with self.client.session_transaction() as session:
            session["user_id"] = actor

    def test_health_is_available_without_database(self):
        self.assertEqual(self.client.get("/health").json, {"status": "ok"})
        root = self.client.get("/")
        self.assertEqual(root.status_code, 302)
        self.assertEqual(root.headers["Location"], "/login")

    def test_database_health_reports_availability_and_failure_safely(self):
        database = Mock()
        with patch("app.repositories.participants.connect", return_value=database):
            response = self.client.get("/health/db")
        self.assertEqual(response.status_code, 200)
        database.close.assert_called_once()
        with patch("app.repositories.participants.connect", side_effect=RuntimeError("secret details")):
            response = self.client.get("/health/db")
        self.assertEqual(response.status_code, 503)
        self.assertNotIn(b"secret details", response.data)

    def test_report_requires_session_identity(self):
        self.assertEqual(self.client.get("/api/reports/club-events").status_code, 401)

    def test_report_binds_actor_and_validated_filters(self):
        self.login()
        response = self.client.get("/api/reports/club-events?from=2026-01-01T10:00:00&clubId=4")
        self.assertEqual(response.status_code, 200)
        self.repository.run.assert_called_once_with(
            "usp_Report_ClubEvents", (23, __import__("datetime").datetime(2026, 1, 1, 10), None, 4, None, None)
        )

    def test_invalid_filters_and_unknown_reports_do_not_query_database(self):
        self.login()
        self.assertEqual(self.client.get("/api/reports/hall-usage?hallId=1;drop").status_code, 400)
        self.assertEqual(self.client.get("/api/reports/no-such-report").status_code, 404)
        self.repository.run.assert_not_called()

    def test_database_failure_is_not_reported_as_success_or_leaked(self):
        self.login()
        self.repository.run.side_effect = pyodbc.Error("server=private;password=secret")
        response = self.client.get("/api/reports/budget-expenses")
        self.assertEqual(response.status_code, 503)
        self.assertNotIn(b"secret", response.data)


if __name__ == "__main__":
    unittest.main()

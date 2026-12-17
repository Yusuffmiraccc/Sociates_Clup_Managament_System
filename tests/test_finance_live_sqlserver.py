"""Optional real SQL Server/API test; requires tagged SQL fixtures from database/tests/06_setup_finance_test_data.sql."""

import os
import json
import unittest
import uuid
import re
import pyodbc

from app import create_app
from app.repositories.participants import connect
from _sqlserver_safety import require_connection_target, require_current_database, require_strict_tls


TEST_DATABASE = "Societas_A06_Test"


def fixture_connect():
    """Use an explicitly authorized test connection only for fixture ID lookup.

    API calls continue to use ``connect()`` and therefore the configured
    application identity. This keeps fixture discovery separate from runtime
    authorization without granting the app login direct table access.
    """
    connection_string = os.environ.get("SOCIETAS_TEST_FIXTURE_CONNECTION")
    if not connection_string:
        raise RuntimeError("A06 requires an explicit disposable fixture connection.")
    require_connection_target(connection_string, TEST_DATABASE, label="A06 fixture")
    require_strict_tls(connection_string, label="A06 fixture")
    db = pyodbc.connect(connection_string, autocommit=False)
    try:
        require_current_database(db, TEST_DATABASE, label="A06 fixture")
    except Exception:
        db.close()
        raise
    return db


@unittest.skipUnless(os.environ.get("SOCIETAS_RUN_SQLSERVER_TESTS") == "1", "set SOCIETAS_RUN_SQLSERVER_TESTS=1 with A06 SQL fixtures installed")
class LiveFinanceApiTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        app_connection = os.environ.get("SOCIETAS_DB_CONNECTION")
        require_connection_target(app_connection, TEST_DATABASE, label="A06 application")
        require_strict_tls(app_connection, label="A06 application")
        db = pyodbc.connect(app_connection, autocommit=True)
        try:
            require_current_database(db, TEST_DATABASE, label="A06 application")
        finally:
            db.close()

    def setUp(self):
        connection = fixture_connect()
        try:
            cursor = connection.cursor()
            cursor.execute(
                """SELECT Email,UserID FROM dbo.Users
                   WHERE Email IN (N'CODEX_A06_20261125_coord@example.invalid',
                     N'CODEX_A06_20261125_finance@example.invalid',
                     N'CODEX_A06_20261125_rep@example.invalid',
                     N'CODEX_A06_20261125_outsider@example.invalid')"""
            )
            self.users = {email: user_id for email, user_id in cursor.fetchall()}
            if len(self.users) != 4:
                self.fail("Run database/tests/06_setup_finance_test_data.sql before this live test.")
            cursor.execute("SELECT EventID FROM dbo.Events WHERE Title=N'__CODEX_A06_20261125_EVENT_1__'")
            row = cursor.fetchone()
            self.event_id = row[0] if row else None
        finally:
            connection.close()
        if len(self.users) != 4 or self.event_id is None:
            self.fail("Run database/tests/06_setup_finance_test_data.sql before this live test.")
        self.app = create_app({"TESTING": True, "SECRET_KEY": os.environ["SOCIETAS_SECRET_KEY"]})
        self.client = self.app.test_client()

    @staticmethod
    def observe(label, response):
        print(f"HTTP {label} -> {response.status_code}; body={json.dumps(response.get_json(), ensure_ascii=True)}")

    def login_as(self, email):
        with self.client.session_transaction() as session:
            active = session.get("user_id") is not None
        if active:
            self.post("/logout")
        page = self.client.get("/login")
        token = re.search(rb'name="csrf_token" value="([^"]+)', page.data).group(1).decode()
        response = self.client.post("/login", data={
            "email": email, "password": "A06-live-only-password", "csrf_token": token,
        })
        self.assertEqual(response.status_code, 302, response.data)
        return response

    def post(self, *args, **kwargs):
        with self.client.session_transaction() as session:
            token = session.get("csrf_token")
        kwargs.setdefault("headers", {})["X-CSRF-Token"] = token or ""
        return self.client.post(*args, **kwargs)

    def test_live_budget_expense_approval_payment_and_authorization(self):
        coordinator = "CODEX_A06_20261125_coord@example.invalid"
        finance_user = "CODEX_A06_20261125_finance@example.invalid"
        rep = "CODEX_A06_20261125_rep@example.invalid"
        outsider = "CODEX_A06_20261125_outsider@example.invalid"

        self.login_as(finance_user)
        budgets = self.client.get("/api/finance/budgets?academicYear=2026-2027")
        self.assertEqual(budgets.status_code, 200, budgets.json)
        club_id = self._tagged_club_id()
        save = self.post("/api/finance/budgets", json={
            "clubId": club_id,
            "academicYear": "2026-2027", "budgetAmount": "20000.00",
        })
        self.observe("POST /api/finance/budgets", save)
        self.assertEqual(save.status_code, 201, save.json)
        budgets = self.client.get("/api/finance/budgets?academicYear=2026-2027")
        self.assertEqual(len(budgets.json["budgets"]), 1)
        expenses = self.client.get("/api/finance/expenses?status=Approved")
        self.assertEqual(expenses.status_code, 200, expenses.json)
        payments = self.client.get("/api/finance/payments")
        self.assertEqual(payments.status_code, 200, payments.json)

        self.login_as(rep)
        draft = self.post("/api/finance/expenses", json={
            "eventId": self.event_id, "academicYear": "2026-2027", "expenseType": "API test",
            "amount": "1.00", "description": "__A06_API_LIVE__", "initialStatus": "Draft",
        })
        self.observe("POST /api/finance/expenses (draft)", draft)
        self.assertEqual(draft.status_code, 201, draft.json)
        expense_id = draft.json["expense"]["ExpenseRequestID"]

        self.login_as(outsider)
        forbidden_transition = self.post(f"/api/finance/expenses/{expense_id}/approve", json={})
        self.observe("POST /api/finance/expenses/<id>/approve (outsider)", forbidden_transition)
        self.assertEqual(forbidden_transition.status_code, 403, forbidden_transition.json)
        submitted = self.post(f"/api/finance/expenses/{expense_id}/submit", json={})
        self.assertEqual(submitted.status_code, 403, submitted.json)

        self.login_as(rep)
        submitted = self.post(f"/api/finance/expenses/{expense_id}/submit", json={})
        self.observe("POST /api/finance/expenses/<id>/submit (owner)", submitted)
        self.assertEqual(submitted.status_code, 200, submitted.json)

        self.login_as(finance_user)
        approved = self.post(f"/api/finance/expenses/{expense_id}/approve", json={})
        self.observe("POST /api/finance/expenses/<id>/approve (finance)", approved)
        self.assertEqual(approved.status_code, 200, approved.json)
        payment = self.post("/api/finance/payments", json={
            "expenseRequestId": expense_id, "paymentAmount": "1.00",
            "idempotencyKey": str(uuid.uuid4()), "notes": "API integration",
        })
        self.observe("POST /api/finance/payments", payment)
        self.assertEqual(payment.status_code, 201, payment.json)

        self.login_as(rep)
        payment_limit_expense = self.post("/api/finance/expenses", json={
            "eventId": self.event_id, "academicYear": "2026-2027", "expenseType": "Payment limit API test",
            "amount": "100.00", "description": "__A06_API_PAYMENT_LIMIT__",
        })
        self.assertEqual(payment_limit_expense.status_code, 201, payment_limit_expense.json)
        payment_limit_id = payment_limit_expense.json["expense"]["ExpenseRequestID"]
        self.login_as(finance_user)
        payment_limit_approved = self.post(f"/api/finance/expenses/{payment_limit_id}/approve", json={})
        self.assertEqual(payment_limit_approved.status_code, 200, payment_limit_approved.json)
        partial = self.post("/api/finance/payments", json={
            "expenseRequestId": payment_limit_id, "paymentAmount": "50.00",
            "idempotencyKey": str(uuid.uuid4()), "notes": "__A06_API_PAYMENT_LIMIT_PARTIAL__",
        })
        self.observe("POST /api/finance/payments (partial)", partial)
        self.assertEqual(partial.status_code, 201, partial.json)
        overpayment = self.post("/api/finance/payments", json={
            "expenseRequestId": payment_limit_id, "paymentAmount": "60.00",
            "idempotencyKey": str(uuid.uuid4()), "notes": "__A06_API_PAYMENT_LIMIT_OVER__",
        })
        self.observe("POST /api/finance/payments (exceeds remaining amount)", overpayment)
        self.assertEqual(overpayment.status_code, 400, overpayment.json)
        self.assertEqual(overpayment.json["error"], "Ödeme toplamı onaylanmış gider tutarını aşamaz.")
        payment_rows = self.client.get(f"/api/finance/payments?expenseRequestId={payment_limit_id}")
        self.assertEqual(payment_rows.status_code, 200, payment_rows.json)
        self.assertEqual(len(payment_rows.json["payments"]), 1)
        self.assertEqual(str(payment_rows.json["payments"][0]["PaymentAmount"]), "50.00")

        self.login_as(rep)
        over_budget = self.post("/api/finance/expenses", json={
            "eventId": self.event_id, "academicYear": "2026-2027", "expenseType": "Overrun API test",
            "amount": "20000.01", "description": "__A06_API_OVERRUN__",
        })
        self.assertEqual(over_budget.status_code, 201, over_budget.json)
        self.login_as(finance_user)
        rejected = self.post(
            f"/api/finance/expenses/{over_budget.json['expense']['ExpenseRequestID']}/approve", json={},
        )
        self.observe("POST /api/finance/expenses/<id>/approve (over budget)", rejected)
        self.assertEqual(rejected.status_code, 400, rejected.json)
        self.assertIn("onay", rejected.json["error"].lower())
        self.assertNotIn("ODBC", rejected.json["error"])

        self.login_as(outsider)
        denied = self.post("/api/finance/budgets", json={
            "clubId": club_id,
            "academicYear": "2026-2027", "budgetAmount": "100000.00",
        })
        self.assertEqual(denied.status_code, 403, denied.json)
        self.assertNotIn("ODBC", denied.json["error"])

    @staticmethod
    def _tagged_club_id():
        connection = fixture_connect()
        try:
            row = connection.cursor().execute(
                "SELECT ClubID FROM dbo.Clubs WHERE ClubName=N'__CODEX_A06_20261125_CLUB_A__'"
            ).fetchone()
            if row is None:
                raise AssertionError("Tagged A06 club fixture is missing")
            return row[0]
        finally:
            connection.close()


if __name__ == "__main__":
    unittest.main()

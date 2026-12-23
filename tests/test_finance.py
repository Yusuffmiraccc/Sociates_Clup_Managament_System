import unittest
import pyodbc

from app import create_app


class FakeFinanceRepository:
    def __init__(self):
        self.calls = []
        self.error = None

    def list_clubs_for_budget(self, *args):
        self.calls.append(("list_clubs_for_budget", args))
        return [{"ClubID": 2, "ClubName": "Yazılım Kulübü"}]

    def list_events_for_expense(self, *args):
        self.calls.append(("list_events_for_expense", args))
        return [{"EventID": 8, "ClubID": 2, "Title": "Python Atölyesi", "Status": "Approved"}]

    def list_budgets(self, *args):
        self.calls.append(("list_budgets", args))
        return [{"ClubID": 2, "AcademicYear": "2026-2027", "BudgetAmount": "100.00"}]

    def save_budget(self, *args):
        self.calls.append(("save_budget", args))
        if self.error:
            raise self.error
        return {"ClubBudgetID": 4, "BudgetAmount": args[2], "WasCreated": True}

    def list_expenses(self, *args):
        self.calls.append(("list_expenses", args))
        return []

    def create_expense(self, *args):
        self.calls.append(("create_expense", args))
        if self.error:
            raise self.error
        return {"ExpenseRequestID": 5, "Status": "Pending", "Amount": args[3]}

    def decide_expense(self, *args):
        self.calls.append(("decide_expense", args))
        return {"ExpenseRequestID": args[0], "Status": args[1]}

    def submit_expense(self, *args):
        self.calls.append(("submit_expense", args))
        return {"ExpenseRequestID": args[0], "Status": "Pending"}

    def list_payments(self, *args):
        self.calls.append(("list_payments", args))
        return []

    def create_payment(self, *args):
        self.calls.append(("create_payment", args))
        return {"PaymentID": 9, "PaymentAmount": args[1], "IdempotencyKey": args[2]}


class FakeAuthRepository:
    def authenticate(self, email, password):
        return 12 if email == "user@example.invalid" and password == "correct" else None


class FinanceApiTests(unittest.TestCase):
    def setUp(self):
        self.repo = FakeFinanceRepository()
        self.app = create_app({"TESTING": True, "SECRET_KEY": "test-only",
                               "FINANCE_REPOSITORY": self.repo})
        self.client = self.app.test_client()

    def login(self):
        with self.client.session_transaction() as session:
            session["user_id"] = 12
            session["csrf_token"] = "test-csrf"

    def post(self, *args, **kwargs):
        kwargs.setdefault("headers", {})["X-CSRF-Token"] = "test-csrf"
        return self.client.post(*args, **kwargs)

    def test_finance_page_renders(self):
        response = self.client.get("/finance")
        self.assertEqual(response.status_code, 302)
        self.assertIn(b"/login", response.data)

    def test_real_login_route_sets_authenticated_session_and_csrf(self):
        self.app.config["AUTH_REPOSITORY"] = FakeAuthRepository()
        page = self.client.get("/login?next=/finance")
        self.assertEqual(page.status_code, 200)
        import re
        #token = re.search(rb'name="csrf_token" value="([^"]+)', page.data).group(1).decode()
        token = re.search(
            rb'name="csrf_token"\s+value="([^"]+)',
            page.data
        ).group(1).decode()
        response = self.client.post("/login", data={"email": "user@example.invalid", "password": "correct", "csrf_token": token, "next": "/finance"})
        self.assertEqual(response.status_code, 302)
        self.assertEqual(response.location, "/finance")
        with self.client.session_transaction() as session:
            self.assertEqual(session["user_id"], 12)
            self.assertTrue(session["csrf_token"])

    def test_authenticated_mutation_requires_csrf(self):
        self.login()
        response = self.client.post("/api/finance/budgets", json={
            "clubId": 2, "academicYear": "2026-2027", "budgetAmount": "100.00",
        })
        self.assertEqual(response.status_code, 400)
        self.assertEqual(self.repo.calls, [])

    def test_finance_routes_require_login(self):
        self.assertEqual(self.client.get("/api/finance/budgets").status_code, 401)
        self.assertEqual(self.post("/api/finance/budgets", json={}).status_code, 401)
        self.assertEqual(self.post("/api/finance/payments", json={}).status_code, 401)

    def test_finance_clubs_endpoint_returns_clubs_for_budget_assignment(self):
        self.login()
        response = self.client.get("/api/finance/clubs")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json["clubs"][0]["ClubName"], "Yazılım Kulübü")
        self.assertEqual(self.repo.calls[-1][0], "list_clubs_for_budget")

    def test_representative_events_endpoint_returns_event_options(self):
        self.login()
        response = self.client.get("/api/finance/events")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json["events"][0]["EventID"], 8)
        self.assertEqual(self.repo.calls[-1][0], "list_events_for_expense")

    def test_create_budget_passes_decimal_actor_and_returns_created(self):
        self.login()
        response = self.post("/api/finance/budgets", json={
            "clubId": 2, "academicYear": "2026-2027", "budgetAmount": "100.00",
        })
        self.assertEqual(response.status_code, 201)
        self.assertEqual(self.repo.calls[-1][0], "save_budget")
        self.assertEqual(str(self.repo.calls[-1][1][2]), "100.00")
        self.assertEqual(self.repo.calls[-1][1][3], 12)

    def test_invalid_year_and_money_are_rejected_before_database(self):
        self.login()
        for payload in (
            {"clubId": 2, "academicYear": "2026-2028", "budgetAmount": 10},
            {"clubId": 2, "academicYear": "2026-2027", "budgetAmount": -1},
            {"clubId": 2, "academicYear": "2026-2027", "budgetAmount": "1.001"},
        ):
            self.assertEqual(self.post("/api/finance/budgets", json=payload).status_code, 400)
        self.assertEqual(self.repo.calls, [])

    def test_create_expense_and_payment(self):
        self.login()
        expense = self.post("/api/finance/expenses", json={
            "eventId": 8, "academicYear": "2026-2027", "expenseType": "Venue", "amount": "20.50",
        })
        self.assertEqual(expense.status_code, 201)
        payment = self.post("/api/finance/payments", json={
            "expenseRequestId": 5, "paymentAmount": "10.00",
            "idempotencyKey": "a2762396-057c-4f5d-a14f-b1c8c9b21334",
        })
        self.assertEqual(payment.status_code, 201)
        self.assertEqual(self.repo.calls[-1][0], "create_payment")
        self.assertEqual(self.repo.calls[-1][1][3], 12)

    def test_draft_is_explicit_and_can_be_submitted(self):
        self.login()
        response = self.post("/api/finance/expenses", json={
            "eventId": 8, "academicYear": "2026-2027", "expenseType": "Venue", "amount": "20.50",
            "initialStatus": "Draft",
        })
        self.assertEqual(response.status_code, 201)
        self.assertEqual(self.repo.calls[-1][1][-1], "Draft")
        submitted = self.post("/api/finance/expenses/5/submit", json={})
        self.assertEqual(submitted.status_code, 200)
        self.assertEqual(self.repo.calls[-1], ("submit_expense", (5, 12)))

    def test_database_business_error_is_returned_without_driver_details(self):
        self.login()
        self.repo.error = pyodbc.Error("42000", "[42000] [Microsoft][ODBC Driver 18 for SQL Server][SQL Server]Gider onayı bütçeyi aşar. (52011) (SQLExecDirectW)")
        response = self.post("/api/finance/budgets", json={
            "clubId": 2, "academicYear": "2026-2027", "budgetAmount": "100.00",
        })
        self.assertEqual(response.status_code, 400)
        self.assertEqual(response.json["error"], "Gider onayı bütçeyi aşar.")

    def test_mojibake_business_error_is_repaired_for_display(self):
        self.login()
        self.repo.error = pyodbc.Error("42000", "[42000] [Microsoft][ODBC Driver 18 for SQL Server][SQL Server]Gider talebini karara baÄŸlamak iÃ§in finans yetkisi gerekir. (52001) (SQLExecDirectW)")
        response = self.post("/api/finance/budgets", json={
            "clubId": 2, "academicYear": "2026-2027", "budgetAmount": "100.00",
        })
        self.assertEqual(response.status_code, 403)
        self.assertEqual(
            response.json["error"].encode("unicode_escape"),
            "Gider talebini karara bağlamak için finans yetkisi gerekir.".encode("unicode_escape"),
        )

    def test_a07_event_rule_error_is_a_conflict_with_safe_message(self):
        self.login()
        self.repo.error = pyodbc.Error("42000", "[42000] [Microsoft][ODBC Driver 18 for SQL Server][SQL Server]Gider talebi yalnızca Approved etkinlik için oluşturulabilir. (52720) (SQLExecDirectW)")
        response = self.post("/api/finance/expenses", json={
            "eventId": 8, "academicYear": "2026-2027", "expenseType": "Test", "amount": "1.00",
        })
        self.assertEqual(response.status_code, 409)
        self.assertEqual(response.json["error"], "Gider talebi yalnızca Approved etkinlik için oluşturulabilir.")

    def test_invalid_payment_key_and_expense_amount_rejected(self):
        self.login()
        invalid_payment = self.post("/api/finance/payments", json={
            "expenseRequestId": 2, "paymentAmount": 5, "idempotencyKey": "bad-key",
        })
        invalid_expense = self.post("/api/finance/expenses", json={
            "eventId": 1, "academicYear": "2026-2027", "expenseType": "Room", "amount": 0,
        })
        self.assertEqual(invalid_payment.status_code, 400)
        self.assertEqual(invalid_expense.status_code, 400)
        self.assertEqual(self.repo.calls, [])

    def test_decision_route_uses_expected_decision(self):
        self.login()
        self.assertEqual(self.post("/api/finance/expenses/7/approve", json={}).status_code, 200)
        self.assertEqual(self.repo.calls[-1], ("decide_expense", (7, "Approved", 12, None)))


if __name__ == "__main__":
    unittest.main()

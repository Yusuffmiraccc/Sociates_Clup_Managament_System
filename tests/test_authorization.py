import unittest
from unittest.mock import Mock, patch

from app import create_app
from app.authorization import CLUB_REPRESENTATIVE, COORDINATOR, FINANCIAL_OFFICER, _ROLE_POLICIES


class AuthorizationTests(unittest.TestCase):
    def setUp(self):
        self.repository = Mock()
        self.repository.save_club.return_value = {"ClubID": 5}
        self.repository.allocations.return_value = []
        self.repository.equipment_allocations.return_value = []
        self.finance_repository = Mock()
        self.finance_repository.list_clubs_for_budget.return_value = [{"ClubID": 5, "ClubName": "Test Kulübü"}]
        self.finance_repository.list_events_for_expense.return_value = [{"EventID": 7, "Title": "Test Etkinliği", "Status": "Approved"}]
        self.finance_repository.save_budget.return_value = {"WasCreated": True}
        self.audit = Mock()
        self.app = create_app({
            "TESTING": True,
            "SECRET_KEY": "authorization-test-secret-key-with-more-than-32-bytes",
            "CORE_MANAGEMENT_REPOSITORY": self.repository,
            "FINANCE_REPOSITORY": self.finance_repository,
            "AUDIT_REPOSITORY": self.audit,
            "AUTHORIZATION_ROLE_PROVIDER": lambda _actor: self.roles,
        })
        self.client = self.app.test_client()
        self.roles = [CLUB_REPRESENTATIVE]
        self.client.get("/login")

    def login(self, actor=17):
        with self.client.session_transaction() as session:
            session["user_id"] = actor
            session["csrf_token"] = "csrf-test"

    def test_anonymous_api_is_401(self):
        self.assertEqual(self.client.get("/api/clubs").status_code, 401)

    def test_dashboard_event_summary_is_representative_only(self):
        self.login()
        for role in (COORDINATOR, FINANCIAL_OFFICER):
            with self.subTest(role=role):
                self.roles = [role]
                self.assertEqual(self.client.get("/api/dashboard/events").status_code, 403)

    def test_dashboard_role_flags_preserve_existing_multi_role_precedence(self):
        self.login()
        for roles, expected in (
            ([COORDINATOR, CLUB_REPRESENTATIVE], ('data-can-events="1"', 'data-can-budget="1"', 'data-can-halls="1"')),
            ([CLUB_REPRESENTATIVE, FINANCIAL_OFFICER], ('data-can-events="1"', 'data-can-budget="1"', 'data-can-halls="0"')),
        ):
            with self.subTest(roles=roles):
                self.roles = roles
                html = self.client.get("/dashboard").get_data(as_text=True)
                for flag in expected:
                    self.assertIn(flag, html)

    def test_my_club_page_is_limited_to_club_representatives(self):
        self.login()
        self.roles = [FINANCIAL_OFFICER]
        self.assertEqual(self.client.get("/my-club").status_code, 403)
        self.roles = [CLUB_REPRESENTATIVE]
        self.assertEqual(self.client.get("/my-club").status_code, 200)

    def test_official_pages_enforce_documented_roles(self):
        self.login()
        for role, allowed, denied in (
            (CLUB_REPRESENTATIVE, ("/events", "/finance", "/my-club"), ("/definitions", "/allocations", "/reports")),
            (COORDINATOR, ("/definitions", "/events", "/allocations", "/reports"), ("/finance", "/my-club")),
            (FINANCIAL_OFFICER, ("/finance", "/reports"), ("/definitions", "/events", "/allocations", "/my-club")),
        ):
            with self.subTest(role=role):
                self.roles = [role]
                for path in allowed:
                    self.assertEqual(self.client.get(path).status_code, 200, path)
                for path in denied:
                    self.assertEqual(self.client.get(path).status_code, 403, path)

    def test_dashboard_renders_for_each_authorized_role(self):
        self.login()
        for role in (COORDINATOR, CLUB_REPRESENTATIVE, FINANCIAL_OFFICER):
            with self.subTest(role=role):
                self.roles = [role]
                response = self.client.get("/dashboard")
                self.assertEqual(response.status_code, 200)
                self.assertIn("Ana Panel", response.get_data(as_text=True))

    def test_navigation_uses_database_role_names(self):
        self.login()
        cases = (
            (CLUB_REPRESENTATIVE, "/events", ("/events", "/finance", "/my-club"), ("/definitions", "/allocations", "/reports")),
            (COORDINATOR, "/definitions", ("/definitions", "/events", "/allocations", "/reports"), ("/finance", "/my-club")),
            (FINANCIAL_OFFICER, "/finance", ("/finance", "/reports"), ("/definitions", "/events", "/allocations", "/my-club")),
        )
        for role, path, visible, hidden in cases:
            with self.subTest(role=role):
                self.roles = [role]
                response = self.client.get(path)
                html = response.get_data(as_text=True)
                self.assertEqual(response.status_code, 200)
                for href in visible:
                    self.assertIn(f'href="{href}"', html)
                for href in hidden:
                    self.assertNotIn(f'href="{href}"', html)

    def test_my_club_read_only_allocation_apis_are_role_scoped(self):
        self.login()
        for role in (CLUB_REPRESENTATIVE, COORDINATOR):
            with self.subTest(role=role):
                self.roles = [role]
                self.assertEqual(self.client.get("/api/resources/allocations").status_code, 200)
                self.assertEqual(self.client.get("/api/resources/equipment-allocations").status_code, 200)
        self.roles = [FINANCIAL_OFFICER]
        self.assertEqual(self.client.get("/api/resources/allocations").status_code, 403)
        self.assertEqual(self.client.get("/api/resources/equipment-allocations").status_code, 403)

    def test_unmapped_protected_endpoint_is_denied_by_default(self):
        self.login()
        with patch.dict(_ROLE_POLICIES):
            _ROLE_POLICIES.pop("core.list_clubs")
            response = self.client.get("/api/clubs")
        self.assertEqual(response.status_code, 403)
        self.repository.list_clubs.assert_not_called()

    def test_stale_session_role_is_not_trusted(self):
        self.login()
        with self.client.session_transaction() as session:
            session["roles"] = [COORDINATOR]
        self.roles = [CLUB_REPRESENTATIVE]
        response = self.client.post("/api/clubs", json={"clubName": "Test"}, headers={"X-CSRF-Token": "csrf-test"})
        self.assertEqual(response.status_code, 403)
        self.repository.save_club.assert_not_called()

    def test_coordinator_can_create_club(self):
        self.login()
        self.roles = [COORDINATOR]
        response = self.client.post("/api/clubs", json={"clubName": "Test"}, headers={"X-CSRF-Token": "csrf-test"})
        self.assertEqual(response.status_code, 201)
        self.repository.save_club.assert_called_once()

    def test_finance_role_uses_existing_database_role_name(self):
        self.assertEqual(FINANCIAL_OFFICER, "Financial Officer")
        self.login()
        self.roles = [FINANCIAL_OFFICER]
        response = self.client.post("/api/finance/budgets", json={
            "clubId": 5, "academicYear": "2026-2027", "budgetAmount": "0.00"
        }, headers={"X-CSRF-Token": "csrf-test"})
        self.assertEqual(response.status_code, 201)
        self.finance_repository.save_budget.assert_called_once()

    def test_finance_only_budget_and_event_option_routes(self):
        self.login()
        self.roles = [FINANCIAL_OFFICER]
        response = self.client.get("/api/finance/clubs")
        self.assertEqual(response.status_code, 200)
        self.finance_repository.list_clubs_for_budget.assert_called_once_with(17)
        self.assertEqual(self.client.get("/api/finance/events").status_code, 403)

        self.finance_repository.reset_mock()
        self.roles = [CLUB_REPRESENTATIVE]
        self.assertEqual(self.client.get("/api/finance/clubs").status_code, 403)
        self.assertEqual(self.client.get("/api/finance/events").status_code, 200)
        self.finance_repository.list_clubs_for_budget.assert_not_called()
        self.finance_repository.list_events_for_expense.assert_called_once_with(17)
        self.assertEqual(self.client.get("/api/finance/payments").status_code, 403)

    def test_representative_cannot_manage_budget(self):
        self.login()
        response = self.client.post("/api/finance/budgets", json={
            "clubId": 5, "academicYear": "2026-2027", "budgetAmount": "0.00"
        }, headers={"X-CSRF-Token": "csrf-test"})
        self.assertEqual(response.status_code, 403)
        self.finance_repository.save_budget.assert_not_called()

    def test_finance_role_cannot_create_club_expense_request(self):
        self.login()
        self.roles = [FINANCIAL_OFFICER]
        response = self.client.post("/api/finance/expenses", json={
            "eventId": 5, "academicYear": "2026-2027", "expenseType": "Travel", "amount": "10.00"
        }, headers={"X-CSRF-Token": "csrf-test"})
        self.assertEqual(response.status_code, 403)
        self.finance_repository.create_expense.assert_not_called()

    def test_login_post_requires_csrf_token(self):
        response = self.client.post("/login", data={"email": "x@example.test", "password": "x"})
        self.assertEqual(response.status_code, 400)

    def test_bad_login_is_generic_and_does_not_create_session(self):
        auth_repository = Mock()
        auth_repository.authenticate.return_value = None
        self.app.config["AUTH_REPOSITORY"] = auth_repository
        with self.client.session_transaction() as session:
            token = session["csrf_token"]
        response = self.client.post("/login", data={
            "email": "nobody@example.test", "password": "bad", "csrf_token": token,
        })
        self.assertEqual(response.status_code, 401)
        self.assertIn("E-posta veya parola hatalı", response.get_data(as_text=True))
        with self.client.session_transaction() as session:
            self.assertNotIn("user_id", session)

    def test_successful_login_requires_database_roles(self):
        auth_repository = Mock()
        auth_repository.authenticate.return_value = 17
        self.app.config["AUTH_REPOSITORY"] = auth_repository
        self.roles = [CLUB_REPRESENTATIVE]
        with self.client.session_transaction() as session:
            token = session["csrf_token"]
        response = self.client.post("/login", data={
            "email": "user@example.test", "password": "valid", "csrf_token": token,
        })
        self.assertEqual(response.status_code, 302)
        with self.client.session_transaction() as session:
            self.assertEqual(session["user_id"], 17)
            self.assertEqual(session["roles"], [CLUB_REPRESENTATIVE])

    def test_role_lookup_failure_does_not_issue_session(self):
        auth_repository = Mock()
        auth_repository.authenticate.return_value = 17
        self.app.config["AUTH_REPOSITORY"] = auth_repository
        self.app.config["AUTHORIZATION_ROLE_PROVIDER"] = Mock(side_effect=RuntimeError("DB unavailable"))
        with self.client.session_transaction() as session:
            token = session["csrf_token"]
        response = self.client.post("/login", data={
            "email": "user@example.test", "password": "valid", "csrf_token": token,
        })
        self.assertEqual(response.status_code, 503)
        with self.client.session_transaction() as session:
            self.assertNotIn("user_id", session)

    def test_account_without_role_is_denied(self):
        auth_repository = Mock()
        auth_repository.authenticate.return_value = 17
        self.app.config["AUTH_REPOSITORY"] = auth_repository
        self.roles = []
        with self.client.session_transaction() as session:
            token = session["csrf_token"]
        response = self.client.post("/login", data={
            "email": "user@example.test", "password": "valid", "csrf_token": token,
        })
        self.assertEqual(response.status_code, 403)
        with self.client.session_transaction() as session:
            self.assertNotIn("user_id", session)

    def test_logout_clears_session(self):
        self.login()
        response = self.client.post("/logout", headers={"X-CSRF-Token": "csrf-test"})
        self.assertEqual(response.status_code, 302)
        with self.client.session_transaction() as session:
            self.assertNotIn("user_id", session)
        self.assertEqual(self.client.get("/api/clubs").status_code, 401)

    def test_csrf_rejects_state_change(self):
        self.login()
        response = self.client.post("/api/clubs", json={"clubName": "Test"})
        self.assertEqual(response.status_code, 400)

    def test_login_rejects_unsafe_next_targets_and_keeps_internal_paths(self):
        auth_repository = Mock()
        auth_repository.authenticate.return_value = 17
        self.app.config["AUTH_REPOSITORY"] = auth_repository
        self.roles = [CLUB_REPRESENTATIVE]
        for unsafe in (
            "//evil.example",
            "https://evil.example",
            "\\\\evil.example",
            "/\\evil.example",
            "/\tevil.example",
            "/finance\r\nX-Test: 1",
            "\x00/finance",
            "/\x7fevil",
        ):
            with self.subTest(unsafe=unsafe):
                with self.client.session_transaction() as session:
                    session.pop("user_id", None)
                page = self.client.get("/login", query_string={"next": unsafe})
                self.assertEqual(page.status_code, 200)
                #self.assertIn('name="next" value="/finance"', page.get_data(as_text=True))
                self.assertRegex(
                    page.get_data(as_text=True),
                    r'name="next"\s+value="/finance"',
                )
                with self.client.session_transaction() as session:
                    token = session["csrf_token"]
                response = self.client.post("/login", data={
                    "email": "user@example.test",
                    "password": "valid",
                    "csrf_token": token,
                    "next": unsafe,
                })
                self.assertEqual(response.status_code, 302)
                self.assertEqual(response.headers.get("Location"), "/finance")

        for safe in ("/events", "/participants?eventId=12"):
            with self.subTest(safe=safe):
                with self.client.session_transaction() as session:
                    session.pop("user_id", None)
                    token = session["csrf_token"]
                response = self.client.post("/login", data={
                    "email": "user@example.test",
                    "password": "valid",
                    "csrf_token": token,
                    "next": safe,
                })
                self.assertEqual(response.status_code, 302)
                self.assertEqual(response.headers.get("Location"), safe)


if __name__ == "__main__":
    unittest.main()

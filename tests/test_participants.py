import unittest
import pyodbc

from app import create_app


class FakeRepository:
    def __init__(self):
        self.rows = []
        self.status = None

    def list_for_event(self, event_id, actor_user_id=None):
        return [r for r in self.rows if r["EventID"] == event_id]

    def register(self, event_id, user_id):
        if not any(r["EventID"] == event_id and r["UserID"] == user_id for r in self.rows):
            self.rows.append({"EventParticipantID": len(self.rows) + 1, "EventID": event_id,
                              "UserID": user_id, "FullName": "Test User", "Status": "Registered"})
        return next(r for r in self.rows if r["EventID"] == event_id and r["UserID"] == user_id)

    def get_for_user(self, event_id, user_id):
        return next((r for r in self.rows if r["EventID"] == event_id and r["UserID"] == user_id), None)

    def set_status(self, event_id, user_id, status):
        row = self.get_for_user(event_id, user_id)
        if row:
            row["Status"] = status
        return row


class ParticipantApiTests(unittest.TestCase):
    def setUp(self):
        self.repo = FakeRepository()
        self.app = create_app({"TESTING": True, "SECRET_KEY": "test",
                               "PARTICIPANT_REPOSITORY": self.repo})
        self.client = self.app.test_client()

    def login(self):
        with self.client.session_transaction() as session:
            session["user_id"] = 7
            session["csrf_token"] = "test-csrf"

    def post(self, *args, **kwargs):
        kwargs.setdefault("headers", {})["X-CSRF-Token"] = "test-csrf"
        return self.client.post(*args, **kwargs)

    def patch(self, *args, **kwargs):
        kwargs.setdefault("headers", {})["X-CSRF-Token"] = "test-csrf"
        return self.client.patch(*args, **kwargs)

    def test_register_then_list(self):
        self.login()
        response = self.post("/api/events/12/participants")
        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.json["participant"]["Status"], "Registered")
        listed = self.client.get("/api/events/12/participants")
        self.assertEqual(len(listed.json["participants"]), 1)

    def test_registration_requires_authenticated_identity(self):
        response = self.post("/api/events/12/participants")
        self.assertEqual(response.status_code, 401)
        self.assertEqual(self.client.get("/api/events/12/participants").status_code, 401)

    def test_client_cannot_choose_user_identity(self):
        self.login()
        response = self.post("/api/events/12/participants", json={"userId": 99})
        self.assertEqual(response.status_code, 400)

    def test_invalid_event_and_status_are_rejected(self):
        self.login()
        self.assertEqual(self.client.get("/api/events/no/participants").status_code, 400)
        self.assertEqual(self.patch("/api/events/12/participants/me", json={"status": "Maybe"}).status_code, 400)

    def test_status_update(self):
        self.login()
        self.post("/api/events/12/participants")
        response = self.patch("/api/events/12/participants/me", json={"status": "Cancelled"})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json["participant"]["Status"], "Cancelled")

    def test_a07_overlap_error_is_a_conflict_with_safe_message(self):
        self.login()
        self.repo.register = lambda *args: (_ for _ in ()).throw(
            pyodbc.Error("42000", "[42000] [Microsoft][ODBC Driver 18 for SQL Server][SQL Server]Katılımcı zamanları çakışan başka bir onaylı etkinliğe kayıtlı. (52740) (SQLExecDirectW)")
        )
        response = self.post("/api/events/12/participants")
        self.assertEqual(response.status_code, 409)
        self.assertEqual(response.json["error"], "Katılımcı zamanları çakışan başka bir onaylı etkinliğe kayıtlı.")

    def test_mojibake_business_error_is_repaired_for_display(self):
        self.login()
        self.repo.register = lambda *args: (_ for _ in ()).throw(
            pyodbc.Error("42000", "[42000] [Microsoft][ODBC Driver 18 for SQL Server][SQL Server]KullanÄ±cÄ±nÄ±n bu etkinlik iÃ§in zaten bir katÄ±lÄ±mcÄ± kaydÄ± var. (52803) (SQLExecDirectW)")
        )
        response = self.post("/api/events/12/participants")
        self.assertEqual(response.status_code, 409)
        self.assertEqual(response.json["error"].encode("unicode_escape"),
                         "Kullanıcının bu etkinlik için zaten bir katılımcı kaydı var.".encode("unicode_escape"))


if __name__ == "__main__":
    unittest.main()

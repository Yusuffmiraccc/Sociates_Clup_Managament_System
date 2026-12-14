import unittest
import pyodbc

from app import create_app


class FakeCollaborationRepository:
    def __init__(self):
        self.calls = []
        self.error = None

    def _call(self, name, args, result):
        self.calls.append((name, args))
        if self.error:
            raise self.error
        return result

    def list(self, actor): return self._call("list", (actor,), [])
    def invitations(self, actor): return self._call("invitations", (actor,), [])
    def detail(self, cid, actor): return self._call("detail", (cid, actor), {"CollaborationID": cid, "Title": "Demo"})
    def clubs(self, cid, actor): return self._call("clubs", (cid, actor), [])
    def tasks(self, cid, actor): return self._call("tasks", (cid, actor), [])
    def active_clubs(self, actor): return self._call("active_clubs", (actor,), [])
    def create(self, *args): return self._call("create", args, {"CollaborationID": 3, "Title": args[0]})
    def invite(self, *args): return self._call("invite", args, {"CollaborationID": args[0], "ClubID": args[1], "InvitationStatus": "Pending"})
    def respond(self, *args): return self._call("respond", args, {"CollaborationID": args[0], "ClubID": args[1], "InvitationStatus": args[3]})
    def create_task(self, *args): return self._call("create_task", args, {"CollaborationTaskID": 4, "Status": "Open"})
    def update_task(self, *args): return self._call("update_task", args, {"CollaborationTaskID": args[0], "Status": args[1]})
    def set_status(self, *args): return self._call("set_status", args, {"CollaborationID": args[0], "Status": args[1]})


class CollaborationApiTests(unittest.TestCase):
    def setUp(self):
        self.repo = FakeCollaborationRepository()
        self.app = create_app({"TESTING": True, "SECRET_KEY": "test", "COLLABORATION_REPOSITORY": self.repo})
        self.client = self.app.test_client()

    def login(self, user=17):
        with self.client.session_transaction() as session:
            session["user_id"] = user
            session["csrf_token"] = "token"

    def mutate(self, method, path, **kwargs):
        kwargs.setdefault("headers", {})["X-CSRF-Token"] = "token"
        return getattr(self.client, method)(path, **kwargs)

    def test_legacy_page_requires_login_and_redirects_to_my_club(self):
        self.assertEqual(self.client.get("/collaborations").status_code, 302)
        self.login()
        response = self.client.get("/collaborations")
        self.assertEqual(response.status_code, 302)
        self.assertEqual(response.headers["Location"], "/my-club")

    def test_api_reads_require_login(self):
        for path in ("/api/collaborations", "/api/collaborations/clubs", "/api/collaborations/invitations", "/api/collaborations/1"):
            self.assertEqual(self.client.get(path).status_code, 401)

    def test_create_uses_session_actor_not_client_actor(self):
        self.login(17)
        response = self.mutate("post", "/api/collaborations", json={"createdByClubId": "5", "title": "Plan", "actorUserId": 999})
        self.assertEqual(response.status_code, 201)
        self.assertEqual(self.repo.calls[-1], ("create", ("Plan", None, 5, 17, None)))

    def test_create_rejects_invalid_payload_before_repository(self):
        self.login()
        for payload in ({}, {"createdByClubId": 5, "title": "  "}, {"createdByClubId": 5, "title": "Ok", "relatedEventId": "x"}):
            self.assertEqual(self.mutate("post", "/api/collaborations", json=payload).status_code, 400)
        self.assertEqual(self.repo.calls, [])

    def test_create_requires_csrf(self):
        self.login()
        response = self.client.post("/api/collaborations", json={"createdByClubId": 5, "title": "Plan"})
        self.assertEqual(response.status_code, 400)
        self.assertEqual(self.repo.calls, [])

    def test_list_and_invitations_use_session_identity(self):
        self.login(33)
        self.assertEqual(self.client.get("/api/collaborations").status_code, 200)
        self.assertEqual(self.client.get("/api/collaborations/invitations").status_code, 200)
        self.assertEqual(self.repo.calls, [("list", (33,)), ("invitations", (33,))])

    def test_detail_composes_related_collections(self):
        self.login()
        response = self.client.get("/api/collaborations/8")
        self.assertEqual(response.status_code, 200)
        self.assertEqual([call[0] for call in self.repo.calls], ["detail", "clubs", "tasks"])

    def test_bad_or_missing_detail_id(self):
        self.login()
        self.assertEqual(self.client.get("/api/collaborations/x").status_code, 400)

    def test_invite_validation(self):
        self.login()
        self.assertEqual(self.mutate("post", "/api/collaborations/1/invites", json={"clubId": "no"}).status_code, 400)
        self.assertEqual(self.repo.calls, [])

    def test_invite_passes_actor_and_target_to_authorized_repository(self):
        self.login(55)
        response = self.mutate("post", "/api/collaborations/2/invites", json={"clubId": "9", "responsibility": "Stage"})
        self.assertEqual(response.status_code, 201)
        self.assertEqual(self.repo.calls[-1], ("invite", (2, 9, 55, "Stage")))

    def test_invitation_response_accept_and_reject(self):
        self.login(56)
        for decision in ("Accepted", "Rejected"):
            response = self.mutate("post", "/api/collaborations/2/invitations/9/respond", json={"decision": decision})
            self.assertEqual(response.status_code, 200)
        self.assertEqual([call[1][3] for call in self.repo.calls], ["Accepted", "Rejected"])

    def test_invalid_invitation_decision_rejected(self):
        self.login()
        self.assertEqual(self.mutate("post", "/api/collaborations/2/invitations/9/respond", json={"decision": "Maybe"}).status_code, 400)
        self.assertEqual(self.repo.calls, [])

    def test_task_create_validates_date_and_inputs(self):
        self.login()
        self.assertEqual(self.mutate("post", "/api/collaborations/2/tasks", json={"assignedClubId": 3, "title": "Task", "dueDate": "2026-02-30"}).status_code, 400)
        self.assertEqual(self.repo.calls, [])

    def test_task_create_passes_session_actor(self):
        self.login(57)
        response = self.mutate("post", "/api/collaborations/2/tasks", json={"assignedClubId": "3", "title": "Prepare", "dueDate": "2026-12-01", "actorUserId": 1})
        self.assertEqual(response.status_code, 201)
        self.assertEqual(self.repo.calls[-1][1][-1], 57)

    def test_invalid_task_status_rejected(self):
        self.login()
        self.assertEqual(self.mutate("patch", "/api/collaborations/tasks/2", json={"status": "Done"}).status_code, 400)
        self.assertEqual(self.repo.calls, [])

    def test_close_requires_supported_terminal_status(self):
        self.login(57)
        self.assertEqual(self.mutate("patch", "/api/collaborations/2/status", json={"status": "Open"}).status_code, 400)
        response = self.mutate("patch", "/api/collaborations/2/status", json={"status": "Completed"})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(self.repo.calls[-1], ("set_status", (2, "Completed", 57)))

    def test_business_permission_error_is_forbidden(self):
        self.login()
        self.repo.error = pyodbc.Error("42000", "[SQL Server]Yetki yok. (52811) (SQLExecDirectW)")
        response = self.mutate("post", "/api/collaborations/2/tasks", json={"assignedClubId": 3, "title": "Task"})
        self.assertEqual(response.status_code, 403)
        self.assertEqual(response.json["error"], "Yetki yok.")

    def test_unexpected_database_error_is_sanitized(self):
        self.login()
        self.repo.error = pyodbc.Error("08001", "secret server details")
        response = self.client.get("/api/collaborations")
        self.assertEqual(response.status_code, 503)
        self.assertNotIn("secret", response.json["error"])


if __name__ == "__main__":
    unittest.main()

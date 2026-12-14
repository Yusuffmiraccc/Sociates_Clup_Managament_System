import unittest

import pyodbc

from app import create_app


class FakeCoreRepository:
    def __init__(self):
        self.calls = []
        self.error = None

    def _call(self, name, *args):
        self.calls.append((name, args))
        if self.error:
            raise self.error
        return {"id": 12, "name": name}

    def clubs(self, actor): return self._call("clubs", actor)
    def save_club(self, *args): return self._call("save_club", *args)
    def members(self, *args): return self._call("members", *args)
    def user_candidates(self, *args): return self._call("user_candidates", *args)
    def save_membership(self, *args): return self._call("save_membership", *args)
    def event_types(self, actor): return self._call("event_types", actor)
    def save_event_type(self, *args): return self._call("save_event_type", *args)
    def events(self, actor): return self._call("events", actor)
    def save_event(self, *args): return self._call("save_event", *args)
    def submit_event(self, *args): return self._call("submit_event", *args)
    def review_event(self, *args): return self._call("review_event", *args)
    def cancel_event(self, *args): return self._call("cancel_event", *args)
    def halls(self, actor): return self._call("halls", actor)
    def save_hall(self, *args): return self._call("save_hall", *args)
    def equipment(self, actor): return self._call("equipment", actor)
    def save_equipment(self, *args): return self._call("save_equipment", *args)
    def allocations(self, actor): return self._call("allocations", actor)
    def equipment_allocations(self, actor): return self._call("equipment_allocations", actor)
    def allocate_hall(self, *args): return self._call("allocate_hall", *args)
    def release_hall(self, *args): return self._call("release_hall", *args)
    def allocate_equipment(self, *args): return self._call("allocate_equipment", *args)
    def release_equipment(self, *args): return self._call("release_equipment", *args)


class CoreManagementApiTests(unittest.TestCase):
    def setUp(self):
        self.repo = FakeCoreRepository()
        self.app = create_app({"TESTING": True, "SECRET_KEY": "core-management-test-secret-32-bytes", "CORE_MANAGEMENT_REPOSITORY": self.repo})
        self.client = self.app.test_client()

    def login(self):
        with self.client.session_transaction() as session:
            session["user_id"] = 17
            session["csrf_token"] = "csrf-test"

    def mutate(self, method, path, json=None):
        return getattr(self.client, method)(path, json=json, headers={"X-CSRF-Token": "csrf-test"})

    def test_new_pages_require_login_and_render_for_authenticated_users(self):
        for path in ("/definitions", "/events", "/allocations", "/my-club"):
            self.assertEqual(self.client.get(path).status_code, 302)
        self.login()
        for path in ("/definitions", "/events", "/allocations", "/my-club"):
            response = self.client.get(path)
            self.assertEqual(response.status_code, 200, path)

    def test_api_requires_authenticated_session(self):
        self.assertEqual(self.client.get("/api/clubs").status_code, 401)
        self.assertEqual(self.client.get("/api/events").status_code, 401)

    def test_equipment_allocations_are_listed_through_the_scoped_repository(self):
        self.login()
        response = self.client.get("/api/resources/equipment-allocations")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(self.repo.calls[-1], ("equipment_allocations", (17,)))

    def test_club_create_uses_session_actor(self):
        self.login()
        response = self.mutate("post", "/api/clubs", {"clubName": "Robotics", "createdByUserId": 999})
        self.assertEqual(response.status_code, 201)
        self.assertEqual(self.repo.calls[-1][0], "save_club")
        self.assertEqual(self.repo.calls[-1][1][0], 17)

    def test_mutations_require_csrf(self):
        self.login()
        response = self.client.post("/api/event-types", json={"eventTypeName": "Talk"})
        self.assertEqual(response.status_code, 400)
        self.assertFalse(self.repo.calls)

    def test_event_date_range_validated_before_database(self):
        self.login()
        response = self.mutate("post", "/api/events", {
            "clubId": 2, "eventTypeId": 3, "title": "Test", "startDateTime": "2027-01-02T14:00:00",
            "endDateTime": "2027-01-02T13:00:00", "expectedParticipants": 20,
        })
        self.assertEqual(response.status_code, 400)
        self.assertFalse(self.repo.calls)

    def test_event_creation_passes_actor_and_validated_values(self):
        self.login()
        response = self.mutate("post", "/api/events", {
            "clubId": 2, "eventTypeId": 3, "title": "Test", "startDateTime": "2027-01-02T14:00:00",
            "endDateTime": "2027-01-02T15:00:00", "expectedParticipants": 20,
        })
        self.assertEqual(response.status_code, 201)
        self.assertEqual(self.repo.calls[-1][1][0], 17)
        self.assertEqual(self.repo.calls[-1][1][1:3], (None, 2))

    def test_invalid_equipment_stock_rejected_before_database(self):
        self.login()
        response = self.mutate("post", "/api/resources/equipment", {
            "equipmentName": "Projector", "quantity": 2, "outOfServiceQuantity": 3,
        })
        self.assertEqual(response.status_code, 400)
        self.assertFalse(self.repo.calls)

    def test_database_authorization_errors_are_sanitized(self):
        self.login()
        for code in (52311, 52365, 52368):
            with self.subTest(code=code):
                self.repo.error = pyodbc.Error("denied", f"[SQL Server]access denied ({code})")
                response = self.mutate("post", "/api/clubs", {"clubName": "Robotics"})
                self.assertEqual(response.status_code, 403)
                self.assertEqual(response.json["error"], "İşlem için yetkiniz yok.")
                self.assertNotIn("access denied", response.text)


if __name__ == "__main__":
    unittest.main()

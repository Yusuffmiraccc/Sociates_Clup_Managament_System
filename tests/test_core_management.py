import unittest
from datetime import datetime, timedelta

import pyodbc

from app import create_app


class FakeCoreRepository:
    def __init__(self):
        self.calls = []
        self.error = None
        self.club_rows = [{"ClubID": 2, "ClubName": "Test Club", "IsActive": True}]
        self.event_type_rows = [{"EventTypeID": 3, "EventTypeName": "Seminar", "IsActive": True}]
        self.event_rows = []

    def _call(self, name, *args):
        self.calls.append((name, args))
        if self.error:
            raise self.error
        return {"id": 12, "name": name}

    def clubs(self, actor): return self._call("clubs", actor)
    def representative_clubs(self, actor):
        self.calls.append(("representative_clubs", (actor,)))
        if self.error: raise self.error
        return self.club_rows
    def save_club(self, *args): return self._call("save_club", *args)
    def members(self, *args): return self._call("members", *args)
    def user_candidates(self, *args): return self._call("user_candidates", *args)
    def save_membership(self, *args): return self._call("save_membership", *args)
    def event_types(self, actor):
        self.calls.append(("event_types", (actor,)))
        if self.error: raise self.error
        return self.event_type_rows
    def save_event_type(self, *args): return self._call("save_event_type", *args)
    def events(self, actor): return self._call("events", actor)
    def representative_dashboard_events(self, actor, club_id):
        self.calls.append(("representative_dashboard_events", (actor, club_id)))
        if self.error: raise self.error
        return [event for event in self.event_rows if event["ClubID"] == club_id]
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

    def test_current_representative_club_and_active_event_types_use_existing_api_shapes(self):
        self.login()
        club = self.client.get("/api/my-club")
        types = self.client.get("/api/event-types")
        self.assertEqual(club.status_code, 200)
        self.assertEqual(club.json, {"club": self.repo.club_rows[0]})
        self.assertEqual(types.status_code, 200)
        self.assertEqual(types.json["eventTypes"], self.repo.event_type_rows)
        self.assertEqual(self.repo.calls[0], ("representative_clubs", (17,)))
        self.assertEqual(self.repo.calls[1], ("event_types", (17,)))

    def test_dashboard_event_summary_is_server_scoped_to_active_representative_club(self):
        self.login()
        self.repo.club_rows = [{"ClubID": 9, "ClubName": "My Club", "IsActive": True}]
        self.repo.event_rows = [
            {"EventID": 1, "ClubID": 9, "Title": "My event"},
            {"EventID": 2, "ClubID": 99, "Title": "Other club event"},
        ]

        response = self.client.get("/api/dashboard/events?clubId=99")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json["events"], [self.repo.event_rows[0]])
        self.assertIn(("representative_dashboard_events", (17, 9)), self.repo.calls)

    def test_passive_representative_club_can_create_event_draft(self):
        self.login()
        self.repo.club_rows = [{"ClubID": 9, "ClubName": "Passive club", "IsActive": False}]
        start = datetime.now().replace(microsecond=0) + timedelta(days=14)
        response = self.mutate("post", "/api/events", {
            "eventTypeId": 3,
            "title": "Passive club event",
            "startDateTime": start.isoformat(timespec="minutes"),
            "endDateTime": (start + timedelta(hours=1)).isoformat(timespec="minutes"),
            "expectedParticipants": 1,
        })
        self.assertEqual(response.status_code, 201)
        self.assertIn(("representative_clubs", (17,)), self.repo.calls)
        self.assertEqual(self.repo.calls[-1][0], "save_event")
        self.assertEqual(self.repo.calls[-1][1][2], 9)

    def test_event_review_k6_errors_are_clear_and_do_not_expose_sql_details(self):
        self.login()
        for code, message in (
            (52702, "Bu kulüp pasif durumda olduğu için etkinlik onaylanamaz."),
            (52703, "Etkinlik onayı için etkinliğe ait aktif salon tahsisi gereklidir."),
            (52704, "Etkinlik başlangıç zamanı bitiş zamanından önce olmalıdır."),
        ):
            with self.subTest(code=code):
                self.repo.error = pyodbc.Error("sql", f"[SQL Server]private detail ({code})")
                response = self.mutate("post", "/api/events/12/review", {"decision": "Approved"})
                self.assertEqual(response.status_code, 409)
                self.assertEqual(response.json["error"], message)
                self.assertNotIn("private detail", response.text)
        self.repo.error = None

    def test_current_representative_club_database_errors_are_actionable(self):
        self.login()
        self.repo.error = pyodbc.Error("sql", "[SQL Server]representative role missing (52381)")
        response = self.client.get("/api/my-club")
        self.assertEqual(response.status_code, 403)
        self.assertIn("kulüp temsilcisi rolü", response.json["error"])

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
        for end in ("2027-01-02T14:00", "2027-01-02T13:00"):
            with self.subTest(end=end):
                response = self.mutate("post", "/api/events", {
                    "clubId": 999, "eventTypeId": 3, "title": "Test",
                    "startDateTime": "2027-01-02T14:00", "endDateTime": end,
                    "expectedParticipants": 20,
                })
                self.assertEqual(response.status_code, 400)
        self.assertFalse(any(call[0] == "save_event" for call in self.repo.calls))

    def test_event_creation_passes_actor_and_validated_values(self):
        self.login()
        start = datetime.now().replace(hour=10, minute=0, second=0, microsecond=0) + timedelta(days=1)
        end = start + timedelta(hours=2)
        response = self.mutate("post", "/api/events", {
            "clubId": 999, "eventTypeId": 3, "title": "Test",
            "startDateTime": start.isoformat(timespec="minutes"),
            "endDateTime": end.isoformat(timespec="minutes"),
            "expectedParticipants": 20,
        })
        self.assertEqual(response.status_code, 201)
        save_call = next(call for call in self.repo.calls if call[0] == "save_event")
        self.assertEqual(save_call[1][0], 17)
        self.assertEqual(save_call[1][1:3], (None, 2))

    def test_near_date_is_allowed_for_draft_creation(self):
        self.login()
        start = datetime.now().replace(hour=10, minute=0, second=0, microsecond=0) + timedelta(days=1)
        end = start + timedelta(hours=1)
        response = self.mutate("post", "/api/events", {
            "eventTypeId": 3, "title": "Near date draft",
            "startDateTime": start.isoformat(timespec="minutes"),
            "endDateTime": end.isoformat(timespec="minutes"),
            "expectedParticipants": 1,
        })
        self.assertEqual(response.status_code, 201)
        self.assertTrue(any(call[0] == "save_event" for call in self.repo.calls))

    def test_event_submission_uses_session_actor(self):
        self.login()
        response = self.mutate("post", "/api/events/12/submit", {})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(self.repo.calls[-1], ("submit_event", (17, 12)))

    def test_event_submission_database_failures_are_diagnostic_and_sanitized(self):
        self.login()
        cases = ((52382, 401), (52383, 403), (52384, 404), (52385, 404), (52386, 409), (52387, 409), (52388, 409))
        for code, expected_status in cases:
            with self.subTest(code=code):
                self.login()
                self.repo.error = pyodbc.Error("sql", f"[SQL Server]private database detail ({code})")
                response = self.mutate("post", "/api/events/12/submit", {})
                self.assertEqual(response.status_code, expected_status)
                self.assertNotIn("private database detail", response.text)
                if code == 52388:
                    self.assertIn("7 gün", response.json["error"])
                if code == 52382:
                    with self.client.session_transaction() as session:
                        self.assertNotIn("user_id", session)
                self.repo.error = None

    def test_hall_validation_error_is_not_misreported_as_event_notice_period(self):
        self.login()
        self.repo.error = pyodbc.Error("sql", "[SQL Server]hall details are invalid (52360)")
        response = self.mutate("post", "/api/resources/halls", {
            "hallName": "Main Hall", "capacity": 10,
        })
        self.assertEqual(response.status_code, 400)
        self.assertIn("Salon", response.json["error"])
        self.assertNotIn("7 gün", response.json["error"])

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
                self.assertEqual(response.json["error"], "Bu işlem için yetkiniz yok.")
                self.assertNotIn("access denied", response.text)


if __name__ == "__main__":
    unittest.main()

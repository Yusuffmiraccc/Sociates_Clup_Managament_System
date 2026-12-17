"""Live K5-K10 tests against a disposable Societas database and test-only SQL login."""

from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta
from decimal import Decimal
import os
import re
import unittest

import pyodbc

from app.repositories.participants import connect as app_connect
from _sqlserver_safety import require_connection_target, require_current_database, require_strict_tls


def connect():
    connection_string = os.environ.get("SOCIETAS_DB_CONNECTION")
    require_connection_target(
        connection_string,
        "Societas",
        expected_server="a07-db,1433",
        label="A07 disposable suite",
    )
    require_strict_tls(connection_string, label="A07 disposable suite")
    db = app_connect()
    try:
        require_current_database(db, "Societas", label="A07 disposable suite")
    except Exception:
        db.close()
        raise
    return db


@unittest.skipUnless(os.environ.get("SOCIETAS_RUN_SQLSERVER_TESTS") == "1", "set SOCIETAS_RUN_SQLSERVER_TESTS=1 to use the live Societas SQL Server")
class Stage07LiveSqlServerTests(unittest.TestCase):
    # Fixed, suite-specific namespace: an interrupted run is cleaned on the next
    # invocation. A session application lock below serializes concurrent runs.
    tag = "__CODEX_A07_DISPOSABLE_20261211__"
    _lock_resource = "Societas:A07:DisposableIntegrationSuite"

    @classmethod
    def setUpClass(cls):
        cls.prefix = cls.tag
        cls._fixture_lock_connection = connect()
        cls._fixture_lock_acquired = False
        try:
            lock_cursor = cls._fixture_lock_connection.cursor()
            lock_cursor.execute(
                """DECLARE @result int;
                   EXEC @result=sys.sp_getapplock @Resource=?, @LockMode='Exclusive',
                        @LockOwner='Session', @LockTimeout=0, @DbPrincipal='public';
                   IF @result < 0 THROW 52991, N'Another A07 live test run owns the fixture lock.', 1;""",
                cls._lock_resource,
            )
            cls._fixture_lock_connection.commit()
            cls._fixture_lock_acquired = True
            cls._cleanup()
            cursor = cls._fixture_lock_connection.cursor()
            cursor.execute("SELECT RoleID FROM dbo.Roles WHERE RoleName=N'Student Affairs Coordinator'")
            role_row = cursor.fetchone()
            if role_row is None:
                raise RuntimeError("Required coordinator role is missing from the isolated A07 database.")
            coordinator_role = role_row[0]
            cursor.execute(
                "SET NOCOUNT ON; INSERT dbo.EventTypes(EventTypeName,Description,IsActive) VALUES(?,N'A07 live test fixture',1); SELECT CONVERT(int,SCOPE_IDENTITY())",
                cls.tag + "_EVENT_TYPE",
            )
            cls.event_type = cursor.fetchone()[0]
            test_users = (
                ("coordinator", "A07 disposable coordinator"),
                ("representative", "A07 disposable representative"),
                ("representative_other", "A07 disposable second representative"),
                ("representative_inactive_club", "A07 disposable passive-club representative"),
                ("representative_no_club", "A07 disposable representative without club"),
                ("participant_a", "A07 disposable participant A"),
                ("participant_b", "A07 disposable participant B"),
                ("participant_c", "A07 disposable participant C"),
            )
            user_ids = {}
            for suffix, full_name in test_users:
                cursor.execute(
                    "SET NOCOUNT ON; INSERT dbo.Users(FullName,Email,PasswordHash,IsActive) VALUES(?,?,N'A07_TEST_ONLY_HASH',1); SELECT CONVERT(int,SCOPE_IDENTITY())",
                    full_name, cls.tag + "_" + suffix + "@example.invalid",
                )
                user_ids[suffix] = cursor.fetchone()[0]
            cls.coordinator = user_ids["coordinator"]
            cls.representative = user_ids["representative"]
            cls.representative_other = user_ids["representative_other"]
            cls.representative_inactive_club = user_ids["representative_inactive_club"]
            cls.representative_no_club = user_ids["representative_no_club"]
            cls.participant_a = user_ids["participant_a"]
            cls.participant_b = user_ids["participant_b"]
            cls.participant_c = user_ids["participant_c"]
            cursor.execute("INSERT dbo.UserRoles(UserID,RoleID) VALUES(?,?)", cls.coordinator, coordinator_role)
            cursor.execute("SELECT RoleID FROM dbo.Roles WHERE RoleName=N'Club Representative'")
            representative_role_row = cursor.fetchone()
            if representative_role_row is None:
                raise RuntimeError("Required representative role is missing from the isolated A07 database.")
            representative_role = representative_role_row[0]
            for representative_id in (cls.representative, cls.representative_other, cls.representative_inactive_club, cls.representative_no_club):
                cursor.execute("INSERT dbo.UserRoles(UserID,RoleID) VALUES(?,?)", representative_id, representative_role)
            cursor.execute("SET NOCOUNT ON; INSERT dbo.Clubs(ClubName,Description,IsActive,FoundedDate,AdvisorName) VALUES(?,?,1,'2026-01-01',N'A07 fixture'); SELECT CONVERT(int,SCOPE_IDENTITY())", cls.tag + "_ACTIVE", "A07 isolated test fixture")
            cls.club_a = cursor.fetchone()[0]
            for representative_id in (cls.representative, cls.representative_other):
                cursor.execute(
                    "INSERT dbo.ClubMemberships(ClubID,UserID,MembershipType,IsActive) VALUES(?,?,N'Representative',1)",
                    cls.club_a, representative_id,
                )
            cursor.execute("SET NOCOUNT ON; INSERT dbo.Clubs(ClubName,Description,IsActive,FoundedDate,AdvisorName) VALUES(?,?,1,'2026-01-01',N'A07 fixture'); SELECT CONVERT(int,SCOPE_IDENTITY())", cls.tag + "_OTHER", "A07 isolated test fixture")
            cls.club_b = cursor.fetchone()[0]
            cursor.execute("SET NOCOUNT ON; INSERT dbo.Clubs(ClubName,Description,IsActive,FoundedDate,AdvisorName) VALUES(?,?,0,'2026-01-01',N'A07 fixture'); SELECT CONVERT(int,SCOPE_IDENTITY())", cls.tag + "_INACTIVE", "A07 isolated test fixture")
            cls.inactive_club = cursor.fetchone()[0]
            cursor.execute(
                "INSERT dbo.ClubMemberships(ClubID,UserID,MembershipType,IsActive) VALUES(?,?,N'Representative',1)",
                cls.inactive_club, cls.representative_inactive_club,
            )
            cls.halls = []
            for idx in range(24):
                cursor.execute("SET NOCOUNT ON; INSERT dbo.Halls(HallName,Capacity,Location,IsActive) VALUES(?,?,N'A07 test',1); SELECT CONVERT(int,SCOPE_IDENTITY())", cls.tag + f"_H{idx:02d}", 100)
                cls.halls.append(cursor.fetchone()[0])
            cursor.execute("SET NOCOUNT ON; INSERT dbo.Halls(HallName,Capacity,Location,IsActive) VALUES(?,?,N'A07 test',1); SELECT CONVERT(int,SCOPE_IDENTITY())", cls.tag + "_H_CAP2", 2)
            cls.hall_capacity_2 = cursor.fetchone()[0]
            cursor.execute("SET NOCOUNT ON; INSERT dbo.Halls(HallName,Capacity,Location,IsActive) VALUES(?,?,N'A07 test',1); SELECT CONVERT(int,SCOPE_IDENTITY())", cls.tag + "_H_CAP1", 1)
            cls.hall_capacity_1 = cursor.fetchone()[0]
            cursor.execute("SET NOCOUNT ON; INSERT dbo.Halls(HallName,Capacity,Location,IsActive) VALUES(?,?,N'A07 test',0); SELECT CONVERT(int,SCOPE_IDENTITY())", cls.tag + "_H_INACTIVE", 100)
            cls.hall_inactive = cursor.fetchone()[0]
            cursor.execute("INSERT dbo.ClubBudgets(ClubID,AcademicYear,BudgetAmount) VALUES(?,'2099-2100',1000.00)", cls.club_a)
            cls._fixture_lock_connection.commit()
        except Exception:
            cls._fixture_lock_connection.rollback()
            try:
                if cls._fixture_lock_acquired:
                    cls._cleanup()
            finally:
                cls._fixture_lock_connection.close()
            raise
        cls._hall_index = 0

    @classmethod
    def _delete_tagged_events(cls, cursor, tag):
        event_match = "LEFT(e.Title, LEN(?)) = ?"
        cursor.execute(
            f"""DELETE p FROM dbo.Payments p
                JOIN dbo.ExpenseRequests er ON er.ExpenseRequestID=p.ExpenseRequestID
                JOIN dbo.Events e ON e.EventID=er.EventID
                WHERE {event_match}""", tag, tag,
        )
        cursor.execute(f"DELETE er FROM dbo.ExpenseRequests er JOIN dbo.Events e ON e.EventID=er.EventID WHERE {event_match}", tag, tag)
        cursor.execute(f"DELETE FROM dbo.EventParticipants WHERE EventID IN (SELECT EventID FROM dbo.Events WHERE LEFT(Title,LEN(?))=?)", tag, tag)
        cursor.execute(f"DELETE FROM dbo.HallAllocations WHERE EventID IN (SELECT EventID FROM dbo.Events WHERE LEFT(Title,LEN(?))=?)", tag, tag)
        cursor.execute("DELETE FROM dbo.Events WHERE LEFT(Title,LEN(?))=?", tag, tag)

    @classmethod
    def _cleanup(cls):
        tag = getattr(cls, "tag", "")
        if not tag:
            return
        try:
            db = connect()
            try:
                cursor = db.cursor()
                def tagged(column):
                    return f"LEFT({column}, LEN(?)) = ?"

                cls._delete_tagged_events(cursor, tag)
                cursor.execute(f"DELETE b FROM dbo.ClubBudgets b JOIN dbo.Clubs c ON c.ClubID=b.ClubID WHERE {tagged('c.ClubName')}", tag, tag)
                cursor.execute(f"DELETE m FROM dbo.ClubMemberships m JOIN dbo.Clubs c ON c.ClubID=m.ClubID WHERE {tagged('c.ClubName')}", tag, tag)
                cursor.execute(f"DELETE ur FROM dbo.UserRoles ur JOIN dbo.Users u ON u.UserID=ur.UserID WHERE {tagged('u.Email')}", tag, tag)
                cursor.execute(f"DELETE FROM dbo.Users WHERE {tagged('Email')}", tag, tag)
                cursor.execute(f"DELETE FROM dbo.Clubs WHERE {tagged('ClubName')}", tag, tag)
                cursor.execute(f"DELETE FROM dbo.Halls WHERE {tagged('HallName')}", tag, tag)
                cursor.execute(f"DELETE FROM dbo.EventTypes WHERE {tagged('EventTypeName')}", tag, tag)
                db.commit()
            except Exception:
                db.rollback()
                raise
            finally:
                db.close()
        except Exception:
            raise

    @classmethod
    def _cleanup_events(cls):
        tag = getattr(cls, "tag", "")
        if not tag:
            return
        db = connect()
        try:
            cls._delete_tagged_events(db.cursor(), tag)
            db.commit()
        except Exception:
            db.rollback()
            raise
        finally:
            db.close()

    @classmethod
    def tearDownClass(cls):
        try:
            if getattr(cls, "_fixture_lock_acquired", False):
                cls._cleanup()
        finally:
            lock_connection = getattr(cls, "_fixture_lock_connection", None)
            if lock_connection is not None:
                lock_connection.close()

    def setUp(self):
        db = connect()
        try:
            db.cursor().execute("UPDATE dbo.ClubBudgets SET BudgetAmount=1000.00 WHERE ClubID=? AND AcademicYear='2099-2100'", self.club_a)
            db.commit()
        finally:
            db.close()

    def tearDown(self):
        self._cleanup_events()

    def _hall(self):
        hall = self.halls[self._hall_index % len(self.halls)]
        type(self)._hall_index += 1
        return hall

    def _event(self, suffix, day, start="10:00", end="11:00", club=None, hall=None, status="Submitted", expected=1, allocate=True):
        db = connect()
        try:
            cursor = db.cursor()
            title = self.tag + suffix
            cursor.execute(
                """INSERT dbo.Events(ClubID,EventTypeID,CreatedByUserID,Title,Description,StartDateTime,EndDateTime,ExpectedParticipants,Status)
                   VALUES(?,?,?,?,?,?,?,?,?)""",
                club or self.club_a, self.event_type, self.coordinator, title, self.tag,
                datetime(2099, 5, day, *map(int, start.split(":"))),
                datetime(2099, 5, day, *map(int, end.split(":"))), expected, status,
            )
            cursor.execute("SELECT EventID FROM dbo.Events WHERE Title=?", title)
            event_id = cursor.fetchone()[0]
            if allocate:
                cursor.execute("EXEC dbo.sp_AllocateHall ?, ?", event_id, hall or self._hall())
                cursor.fetchall()
            db.commit()
            return event_id
        finally:
            db.close()

    def _review(self, event_id, decision="Approved"):
        db = connect()
        try:
            cursor = db.cursor()
            cursor.execute("EXEC dbo.sp_ReviewEvent ?, ?, ?, ?", event_id, self.coordinator, decision, "A07 test" if decision == "Rejected" else None)
            result = cursor.fetchone()
            db.commit()
            return result
        finally:
            db.close()

    def _draft_event(self, suffix, creator_id, status="Draft", start_offset_days=None):
        start = (
            datetime.now().replace(microsecond=0) + timedelta(days=start_offset_days)
            if start_offset_days is not None
            else datetime(2099, 6, 1, 10)
        )
        end = start + timedelta(hours=2)
        db = connect()
        try:
            cursor = db.cursor()
            cursor.execute(
                """INSERT dbo.Events(ClubID,EventTypeID,CreatedByUserID,Title,Description,StartDateTime,EndDateTime,ExpectedParticipants,Status)
                   VALUES(?,?,?,?,N'A07 submit test',?, ?,10,?)""",
                self.club_a, self.event_type, creator_id, self.tag + suffix,
                start, end, status,
            )
            event_id = cursor.execute("SELECT EventID FROM dbo.Events WHERE Title=?", self.tag + suffix).fetchone()[0]
            db.commit()
            return event_id
        except Exception:
            db.rollback()
            raise
        finally:
            db.close()

    def test_event_submit_enforces_seven_days_but_keeps_near_date_draft(self):
        event_id = self._draft_event(
            "_SUBMIT_TOO_SOON", self.representative, start_offset_days=6
        )
        with self.assertRaises(pyodbc.Error) as too_soon:
            db = connect()
            try:
                db.cursor().execute("EXEC dbo.usp_Event_Submit ?, ?", event_id, self.representative)
            finally:
                db.close()
        self.assertIn("52388", str(too_soon.exception))
        self.assertEqual(self._event_status(event_id), "Draft")

    def test_event_submit_accepts_own_draft_and_sets_list_eligibility(self):
        event_id = self._draft_event("_SUBMIT_SUCCESS", self.representative)
        db = connect()
        try:
            cursor = db.cursor()
            rows = cursor.execute("EXEC dbo.usp_Event_List ?", self.representative).fetchall()
            event = next(row for row in rows if row.EventID == event_id)
            self.assertTrue(event.CanSubmit)
            row = cursor.execute("EXEC dbo.usp_Event_Submit ?, ?", event_id, self.representative).fetchone()
            self.assertEqual(row.Status, "Submitted")
            db.commit()
            rows = db.cursor().execute("EXEC dbo.usp_Event_List ?", self.representative).fetchall()
            event = next(row for row in rows if row.EventID == event_id)
            self.assertFalse(event.CanSubmit)
        finally:
            db.close()

    def test_event_submit_rejects_missing_user_role_membership_owner_and_status(self):
        owned_draft = self._draft_event("_SUBMIT_OTHER_OWNER", self.representative)
        with self.assertRaises(pyodbc.Error) as other_owner:
            db = connect()
            try:
                db.cursor().execute("EXEC dbo.usp_Event_Submit ?, ?", owned_draft, self.representative_other)
            finally:
                db.close()
        self.assertIn("52385", str(other_owner.exception))

        submitted = self._draft_event("_SUBMIT_ALREADY_SENT", self.representative, status="Submitted")
        with self.assertRaises(pyodbc.Error) as wrong_status:
            db = connect()
            try:
                db.cursor().execute("EXEC dbo.usp_Event_Submit ?, ?", submitted, self.representative)
            finally:
                db.close()
        self.assertIn("52386", str(wrong_status.exception))

        with self.assertRaises(pyodbc.Error) as no_role:
            db = connect()
            try:
                db.cursor().execute("EXEC dbo.usp_Event_Submit ?, ?", owned_draft, self.coordinator)
            finally:
                db.close()
        self.assertIn("52383", str(no_role.exception))

        with self.assertRaises(pyodbc.Error) as no_membership:
            db = connect()
            try:
                db.cursor().execute("EXEC dbo.usp_Event_Submit ?, ?", owned_draft, self.representative_no_club)
            finally:
                db.close()
        self.assertIn("52383", str(no_membership.exception))

        db = connect()
        try:
            cursor = db.cursor()
            cursor.execute("UPDATE dbo.Users SET IsActive=0 WHERE UserID=?", self.representative)
            with self.assertRaises(pyodbc.Error) as inactive:
                cursor.execute("EXEC dbo.usp_Event_Submit ?, ?", owned_draft, self.representative)
            self.assertIn("52382", str(inactive.exception))
        finally:
            db.rollback()
            db.close()

        with self.assertRaises(pyodbc.Error) as inactive:
            db = connect()
            try:
                db.cursor().execute("EXEC dbo.usp_Event_Submit ?, ?", owned_draft, 2147483000)
            finally:
                db.close()
        self.assertIn("52382", str(inactive.exception))

        with self.assertRaises(pyodbc.Error) as missing:
            db = connect()
            try:
                db.cursor().execute("EXEC dbo.usp_Event_Submit ?, ?", 2147483000, self.representative)
            finally:
                db.close()
        self.assertIn("52384", str(missing.exception))

    def _register(self, event_id, user_id):
        db = connect()
        try:
            cursor = db.cursor()
            cursor.execute("EXEC dbo.usp_EventParticipant_Register ?, ?", event_id, user_id)
            row = cursor.fetchone()
            db.commit()
            return row
        finally:
            db.close()

    def _event_status(self, event_id):
        db = connect()
        try:
            return db.cursor().execute("SELECT Status FROM dbo.Events WHERE EventID=?", event_id).fetchone()[0]
        finally:
            db.close()

    def _tagged_expense_count(self, event_id):
        db = connect()
        try:
            return db.cursor().execute("SELECT COUNT(*) FROM dbo.ExpenseRequests WHERE EventID=?", event_id).fetchone()[0]
        finally:
            db.close()

    def test_k5_daily_two_event_limit_cancelled_slot_and_scope(self):
        first = self._event("_K5_A", 1, "08:00", "09:00")
        second = self._event("_K5_B", 1, "10:00", "11:00")
        third = self._event("_K5_C", 1, "12:00", "13:00")
        self._review(first)
        self._review(second)
        with self.assertRaises(pyodbc.Error) as raised:
            self._review(third)
        self.assertIn("52701", str(raised.exception))
        self.assertEqual(self._event_status(third), "Submitted")
        next_day = self._event("_K5_NEXT", 2)
        other_club = self._event("_K5_OTHER", 1, club=self.club_b)
        self._review(next_day)
        self._review(other_club)
        db = connect()
        try:
            cursor = db.cursor()
            cursor.execute("EXEC dbo.usp_Event_Cancel ?, ?", second, self.coordinator)
            cursor.fetchall()
            db.commit()
        finally:
            db.close()
        self._review(third)
        self.assertEqual(self._event_status(third), "Approved")

    def test_k5_concurrent_last_approval_serializes(self):
        existing = self._event("_K5_RACE_EXISTING", 3, "08:00", "09:00")
        contender_a = self._event("_K5_RACE_A", 3, "10:00", "11:00")
        contender_b = self._event("_K5_RACE_B", 3, "12:00", "13:00")
        self._review(existing)
        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(self._try_review, [contender_a, contender_b]))
        self.assertEqual(results.count("PASS"), 1)
        self.assertEqual(results.count("RULE"), 1)
        self.assertEqual(sum(self._event_status(event_id) == "Approved" for event_id in [existing, contender_a, contender_b]), 2)

    def _try_review(self, event_id):
        try:
            self._review(event_id)
            return "PASS"
        except pyodbc.Error as error:
            self.assertIn("52701", str(error))
            return "RULE"

    def test_k6_requires_active_club_hall_and_valid_time(self):
        valid = self._event("_K6_VALID", 4)
        self._review(valid)
        inactive_club = self._event("_K6_INACTIVE_CLUB", 5, club=self.inactive_club)
        with self.assertRaises(pyodbc.Error) as raised:
            self._review(inactive_club)
        self.assertIn("52702", str(raised.exception))
        no_hall = self._event("_K6_NO_HALL", 6, allocate=False)
        with self.assertRaises(pyodbc.Error) as raised:
            self._review(no_hall)
        self.assertIn("52703", str(raised.exception))
        self.assertEqual(self._event_status(no_hall), "Submitted")
        inactive_hall_event = self._event("_K6_INACTIVE_HALL", 7, allocate=False)
        db = connect()
        try:
            cursor = db.cursor()
            cursor.execute("INSERT dbo.HallAllocations(EventID,HallID,AllocationStatus) VALUES(?,?,N'Active')", inactive_hall_event, self.hall_inactive)
            db.commit()
        finally:
            db.close()

        with self.assertRaises(pyodbc.Error) as raised:
            self._review(inactive_hall_event)
        self.assertIn("52703", str(raised.exception))
        self.assertEqual(self._event_status(inactive_hall_event), "Submitted")
        db = connect()
        try:
            cursor = db.cursor()
            for suffix, start, end in (
                ("EQUAL", datetime(2099, 5, 8, 10), datetime(2099, 5, 8, 10)),
                ("REVERSED", datetime(2099, 5, 8, 11), datetime(2099, 5, 8, 10)),
            ):
                with self.subTest(interval=suffix), self.assertRaises(pyodbc.Error):
                    cursor.execute("INSERT dbo.Events(ClubID,EventTypeID,CreatedByUserID,Title,StartDateTime,EndDateTime,ExpectedParticipants,Status) VALUES(?,?,?,?,?,?,1,N'Draft')",
                                   self.club_a, self.event_type, self.coordinator, self.tag + "_K6_BAD_TIME_" + suffix,
                                   start, end)
                    db.commit()
                db.rollback()
        finally:
            db.close()

    def test_k6_passive_club_rep_can_create_and_submit_but_not_approve(self):
        db = connect()
        try:
            cursor = db.cursor()
            clubs = cursor.execute(
                "EXEC dbo.usp_Club_RepresentativeCurrent ?", self.representative_inactive_club
            ).fetchall()
            self.assertEqual([row.ClubID for row in clubs], [self.inactive_club])

            start = datetime(2099, 7, 1, 10)
            cursor.execute(
                "EXEC dbo.usp_Event_SaveDraft NULL, ?, ?, ?, ?, ?, ?, ?, ?",
                self.inactive_club, self.event_type, self.representative_inactive_club,
                self.tag + "_K6_PASSIVE_DRAFT", self.tag,
                start, start + timedelta(hours=1), 1,
            )
            event_id = cursor.fetchone().EventID
            db.commit()
        finally:
            db.close()

        db = connect()
        try:
            cursor = db.cursor()
            row = cursor.execute(
                "EXEC dbo.usp_Event_Submit ?, ?", event_id, self.representative_inactive_club
            ).fetchone()
            self.assertEqual(row.Status, "Submitted")
            db.commit()
        finally:
            db.close()

        with self.assertRaises(pyodbc.Error) as denied:
            self._review(event_id)
        self.assertIn("52702", str(denied.exception))
        self.assertEqual(self._event_status(event_id), "Submitted")

    def test_k7_exact_budget_rejection_rejected_spend_and_rollback(self):
        event_id = self._event("_K7_APPROVED_EVENT", 9)
        self._review(event_id)
        db = connect()
        try:
            cursor = db.cursor()
            ids = []
            for amount, note in ((Decimal("600.00"), "K7_600"), (Decimal("400.00"), "K7_400"), (Decimal("0.01"), "K7_over")):
                cursor.execute("EXEC dbo.usp_ExpenseRequest_Create ?, '2099-2100', N'A07', ?, ?, ?, N'Pending'", event_id, amount, self.coordinator, self.tag + note)
                ids.append(cursor.fetchone()[0])
                db.commit()
        finally:
            db.close()
        self._decide(ids[0], "Approved")
        self._decide(ids[1], "Approved")
        with self.assertRaises(pyodbc.Error) as raised:
            self._decide(ids[2], "Approved")
        self.assertIn("52011", str(raised.exception))
        self.assertEqual(self._expense_status(ids[2]), "Pending")
        db = connect()
        try:
            cursor = db.cursor()
            with self.assertRaises(pyodbc.Error) as direct:
                cursor.execute("UPDATE dbo.ExpenseRequests SET Status=N'Approved',DecidedByUserID=?,DecidedAt=SYSDATETIME() WHERE ExpenseRequestID=?", self.coordinator, ids[2])
                db.commit()
            self.assertIn("52710", str(direct.exception))
            db.rollback()
        finally:
            db.close()
        self.assertEqual(self._expense_status(ids[2]), "Pending")
        self.assertEqual(self._budget_available(), "0.00")
        with self.assertRaises(pyodbc.Error) as raised:
            db = connect()
            try:
                cursor = db.cursor()
                cursor.execute("UPDATE dbo.ClubBudgets SET BudgetAmount=999.99 WHERE ClubID=? AND AcademicYear='2099-2100'", self.club_a)
                db.commit()
            finally:
                db.close()
        self.assertIn("52711", str(raised.exception))

    def test_k7_rejected_spend_excluded_and_unpaid_approval_consumes_budget(self):
        event_id = self._event("_K7_REJECTED_BASE", 21)
        self._review(event_id)
        rejected_id = self._create_expense(event_id, "1000.00")
        approved_id = self._create_expense(event_id, "1000.00")
        self._decide(rejected_id, "Rejected")
        self._decide(approved_id, "Approved")
        self.assertEqual(self._budget_available(), "0.00")
        db = connect()
        try:
            cursor = db.cursor()
            cursor.execute("SELECT Status,(SELECT COUNT(*) FROM dbo.Payments WHERE ExpenseRequestID=?) FROM dbo.ExpenseRequests WHERE ExpenseRequestID=?", approved_id, approved_id)
            status, paid_count = cursor.fetchone()
            self.assertEqual(status, "Approved")
            self.assertEqual(paid_count, 0)
        finally:
            db.close()

    def _decide(self, expense_id, decision):
        db = connect()
        try:
            cursor = db.cursor()
            cursor.execute("EXEC dbo.usp_ExpenseRequest_Decide ?, ?, ?, ?", expense_id, decision, self.coordinator, "A07 test")
            cursor.fetchone()
            db.commit()
        finally:
            db.close()

    def _expense_status(self, expense_id):
        db = connect()
        try:
            return db.cursor().execute("SELECT Status FROM dbo.ExpenseRequests WHERE ExpenseRequestID=?", expense_id).fetchone()[0]
        finally:
            db.close()

    def _budget_available(self):
        db = connect()
        try:
            value = db.cursor().execute("SELECT dbo.fn_ClubAvailableBudget(?, '2099-2100')", self.club_a).fetchone()[0]
            return f"{value:.2f}"
        finally:
            db.close()

    def test_k8_only_approved_events_accept_expenses(self):
        draft = self._event("_K8_DRAFT", 10, status="Draft", allocate=False)
        submitted = self._event("_K8_SUBMITTED", 11)
        rejected = self._event("_K8_REJECTED", 12)
        cancelled = self._event("_K8_CANCELLED", 13)
        approved = self._event("_K8_APPROVED", 14)
        self._review(rejected, "Rejected")
        db = connect()
        try:
            cursor = db.cursor()
            cursor.execute("EXEC dbo.usp_Event_Cancel ?, ?", cancelled, self.coordinator)
            cursor.fetchall()
            db.commit()
        finally:
            db.close()
        for event_id in (draft, submitted, rejected, cancelled):
            with self.assertRaises(pyodbc.Error) as raised:
                self._create_expense(event_id, "1.00")
            self.assertIn("52720", str(raised.exception))
            self.assertEqual(self._tagged_expense_count(event_id), 0)
        db = connect()
        try:
            cursor = db.cursor()
            budget_id = cursor.execute("SELECT ClubBudgetID FROM dbo.ClubBudgets WHERE ClubID=? AND AcademicYear='2099-2100'", self.club_a).fetchone()[0]
            with self.assertRaises(pyodbc.Error) as direct:
                cursor.execute("INSERT dbo.ExpenseRequests(EventID,ClubID,ClubBudgetID,ExpenseType,Amount,RequestedByUserID,Status) VALUES(?,?,?,?,1.00,?,N'Pending')",
                               draft, self.club_a, budget_id, "A07 direct K8", self.coordinator)
                db.commit()
            self.assertIn("52720", str(direct.exception))
            db.rollback()
        finally:
            db.close()
        self.assertEqual(self._tagged_expense_count(draft), 0)
        with self.assertRaises(pyodbc.Error) as raised:
            self._create_expense(2147483000, "1.00")
        self.assertIn("52006", str(raised.exception))
        self._review(approved)
        self._create_expense(approved, "1.00")
        self.assertEqual(self._tagged_expense_count(approved), 1)

    def _create_expense(self, event_id, amount):
        db = connect()
        try:
            cursor = db.cursor()
            cursor.execute("EXEC dbo.usp_ExpenseRequest_Create ?, '2099-2100', N'A07', ?, ?, ?, N'Pending'", event_id, amount, self.coordinator, self.tag + "_K8")
            row = cursor.fetchone()
            db.commit()
            return row[0]
        finally:
            db.close()

    def test_k9_capacity_boundary_cancelled_slot_and_concurrency(self):
        event_id = self._event("_K9_CAP2", 15, hall=self.hall_capacity_2, expected=2)
        self._review(event_id)
        self._register(event_id, self.participant_a)
        self._register(event_id, self.participant_b)
        with self.assertRaises(pyodbc.Error) as raised:
            self._register(event_id, self.participant_c)
        self.assertIn("52731", str(raised.exception))
        self.assertEqual(self._participant_count(event_id), 2)
        self._set_participant_status(event_id, self.participant_a, "Cancelled")
        self._register(event_id, self.participant_c)
        self.assertEqual(self._participant_count(event_id), 2)

        race_event = self._event("_K9_RACE", 16, hall=self.hall_capacity_1, expected=1)
        self._review(race_event)
        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(self._try_register, [(race_event, self.participant_a), (race_event, self.participant_b)]))
        self.assertEqual(results.count("PASS"), 1)
        self.assertEqual(results.count("RULE"), 1)
        self.assertEqual(self._participant_count(race_event), 1)

        missing_hall = self._event("_K9_NO_HALL", 22, hall=self._hall())
        self._review(missing_hall)
        db = connect()
        try:
            db.cursor().execute("UPDATE dbo.HallAllocations SET AllocationStatus=N'Cancelled' WHERE EventID=? AND AllocationStatus=N'Active'", missing_hall)
            db.commit()
        finally:
            db.close()
        with self.assertRaises(pyodbc.Error) as raised:
            self._register(missing_hall, self.participant_a)
        self.assertIn("52730", str(raised.exception))

    def _try_register(self, args):
        try:
            self._register(*args)
            return "PASS"
        except pyodbc.Error as error:
            self.assertIn("52731", str(error))
            return "RULE"

    def _participant_count(self, event_id):
        db = connect()
        try:
            return db.cursor().execute("SELECT COUNT(*) FROM dbo.EventParticipants WHERE EventID=? AND Status IN(N'Registered',N'Attended')", event_id).fetchone()[0]
        finally:
            db.close()

    def _set_participant_status(self, event_id, user_id, status):
        db = connect()
        try:
            cursor = db.cursor()
            cursor.execute("EXEC dbo.usp_EventParticipant_SetStatus ?, ?, ?", event_id, user_id, status)
            cursor.fetchone()
            db.commit()
        finally:
            db.close()

    def test_k10_partial_nested_boundaries_cancellation_duplicates_and_users(self):
        partial_a = self._event("_K10_PART_A", 17, "10:00", "12:00", hall=self._hall())
        partial_b = self._event("_K10_PART_B", 17, "11:00", "13:00", hall=self._hall())
        self._review(partial_a)
        self._review(partial_b)
        self._register(partial_a, self.participant_a)
        with self.assertRaises(pyodbc.Error) as raised:
            self._register(partial_b, self.participant_a)
        self.assertIn("52740", str(raised.exception))
        self.assertEqual(self._participant_count(partial_b), 0)
        self._set_participant_status(partial_a, self.participant_a, "Cancelled")
        self._register(partial_b, self.participant_a)
        with self.assertRaises(pyodbc.Error) as duplicate:
            self._register(partial_b, self.participant_a)
        self.assertIn("52803", str(duplicate.exception))
        self._register(partial_a, self.participant_b)

        nested_a = self._event("_K10_NEST_A", 18, "09:00", "15:00", hall=self._hall())
        nested_b = self._event("_K10_NEST_B", 18, "10:00", "11:00", hall=self._hall())
        self._review(nested_a)
        self._review(nested_b)
        self._register(nested_a, self.participant_a)
        with self.assertRaises(pyodbc.Error) as nested:
            self._register(nested_b, self.participant_a)
        self.assertIn("52740", str(nested.exception))

        adjacent_a = self._event("_K10_ADJ_A", 19, "10:00", "11:00", hall=self._hall())
        adjacent_b = self._event("_K10_ADJ_B", 19, "11:00", "12:00", hall=self._hall())
        self._review(adjacent_a)
        self._review(adjacent_b)
        self._register(adjacent_a, self.participant_a)
        self._register(adjacent_b, self.participant_a)

        same_start_a = self._event("_K10_START_A", 23, "10:00", "11:00", hall=self._hall())
        same_start_b = self._event("_K10_START_B", 23, "10:00", "12:00", hall=self._hall())
        self._review(same_start_a)
        self._review(same_start_b)
        self._register(same_start_a, self.participant_a)
        with self.assertRaises(pyodbc.Error) as same_start:
            self._register(same_start_b, self.participant_a)
        self.assertIn("52740", str(same_start.exception))

    def test_k10_concurrent_overlapping_registrations_serialize(self):
        first = self._event("_K10_RACE_A", 20, "10:00", "12:00", hall=self._hall())
        second = self._event("_K10_RACE_B", 20, "11:00", "13:00", hall=self._hall())
        self._review(first)
        self._review(second)
        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(self._try_register_k10, [(first, self.participant_a), (second, self.participant_a)]))
        self.assertEqual(results.count("PASS"), 1)
        self.assertEqual(results.count("RULE"), 1)
        db = connect()
        try:
            count = db.cursor().execute("SELECT COUNT(*) FROM dbo.EventParticipants WHERE UserID=? AND EventID IN(?,?) AND Status=N'Registered'", self.participant_a, first, second).fetchone()[0]
            self.assertEqual(count, 1)
        finally:
            db.close()

    def _try_register_k10(self, args):
        try:
            self._register(*args)
            return "PASS"
        except pyodbc.Error as error:
            self.assertIn("52740", str(error))
            return "RULE"


if __name__ == "__main__":
    unittest.main()

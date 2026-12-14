"""Opt-in A11 SQL acceptance against an explicitly disposable test database.

Run with SOCIETAS_RUN_A11_SQLSERVER_TESTS=1 and an explicit
SOCIETAS_A11_TEST_CONNECTION whose initial catalog is Societas_A11_Test.
All fixture DML and temporary role membership are rolled back in one transaction.
"""

from contextlib import closing
from decimal import Decimal
import hmac
import os
from pathlib import Path
import unittest
import uuid

import pyodbc
from dotenv import dotenv_values

from app.audit import create_signed_context
from _sqlserver_safety import require_connection_target, require_current_database, require_strict_tls


RUN_LIVE = os.environ.get("SOCIETAS_RUN_A11_SQLSERVER_TESTS") == "1"


@unittest.skipUnless(
    RUN_LIVE,
    "set SOCIETAS_RUN_A11_SQLSERVER_TESTS=1 and an explicit A11 test connection",
)
class LiveReportingSqlServerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.connection_string = os.environ.get("SOCIETAS_A11_TEST_CONNECTION")
        if not cls.connection_string:
            raise unittest.SkipTest("explicit Societas_A11_Test connection is required")
        require_connection_target(
            cls.connection_string,
            "Societas_A11_Test",
            label="A11 reporting acceptance",
        )
        require_strict_tls(cls.connection_string, label="A11 reporting acceptance")
        env = dotenv_values(Path(__file__).resolve().parents[1] / ".env")
        cls.secret = os.environ.get("SOCIETAS_SECRET_KEY") or env.get("SOCIETAS_SECRET_KEY")
        if not cls.secret or cls.secret.startswith("replace-with-"):
            raise unittest.SkipTest("configured audit signing secret is required")
        pyodbc.pooling = False

    def _connect_test_db(self):
        db = pyodbc.connect(self.connection_string, autocommit=False)
        try:
            require_current_database(db, "Societas_A11_Test", label="A11 reporting acceptance")
        except Exception:
            db.close()
            raise
        return db, db.cursor()

    def _assert_test_database(self, cursor):
        cursor.execute("SELECT DB_NAME()")
        self.assertEqual(cursor.fetchone()[0], "Societas_A11_Test")

    def _write(self, cursor, statement, parameters=()):
        self._assert_test_database(cursor)
        cursor.execute(statement, parameters)

    def _insert_identity(self, cursor, statement, parameters=()):
        self._assert_test_database(cursor)
        cursor.execute("SET NOCOUNT ON; " + statement + "; SELECT CONVERT(int,SCOPE_IDENTITY());", parameters)
        return int(cursor.fetchone()[0])

    def _set_signed_context(self, cursor, actor_kind, actor_user_id, correlation_id=None):
        correlation_id = correlation_id or uuid.uuid4()
        context = create_signed_context(
            actor_user_id,
            correlation_id,
            self.secret,
            actor_kind=actor_kind,
        )
        kind, user_id, correlation, nonce, signature = context
        values = (
            ("societas_actor_kind", kind),
            ("societas_actor_id", user_id),
            ("societas_correlation_id", correlation),
            ("societas_audit_nonce", nonce),
            ("societas_audit_mac", signature.hex()),
        )
        for key, value in values:
            cursor.execute(
                "EXEC sys.sp_set_session_context @key=?, @value=?, @read_only=0",
                key,
                value,
            )
        return correlation

    def _call_rows(self, cursor, statement, parameters):
        cursor.execute(statement, parameters)
        return cursor.fetchall()

    def _call_as_app_role(self, cursor, app_user, statement, parameters):
        cursor.execute(f"EXECUTE AS USER = N'{app_user}'")
        try:
            return self._call_rows(cursor, statement, parameters)
        finally:
            cursor.execute("REVERT")

    def test_reports_security_boundaries_and_transactional_rollback(self):
        db, cursor = self._connect_test_db()
        tag = "A11_ACCEPT_" + uuid.uuid4().hex.upper() + "_"
        system_correlation = uuid.uuid4()
        app_user = tag + "APP"
        fixture_user_ids = []
        fixture_club_ids = []
        transaction_open = True
        try:
            cursor.execute("SELECT SigningKey FROM dbo.AuditSigningKeys WHERE KeyID=1")
            signing_key = cursor.fetchone()
            self.assertIsNotNone(signing_key, "A10 audit signing key is not provisioned")
            import hashlib

            expected_key = hmac.new(
                self.secret.encode("utf-8"), b"societas-audit-context-v1", hashlib.sha256
            ).digest()
            self.assertTrue(hmac.compare_digest(bytes(signing_key[0]), expected_key))

            cursor.execute("SELECT COUNT(*) FROM dbo.Users WHERE Email LIKE ?", tag + "%")
            self.assertEqual(cursor.fetchone()[0], 0, "fixture tag collision; no writes attempted")

            self._set_signed_context(cursor, "SYSTEM", None, system_correlation)

            coordinator_role = cursor.execute(
                "SELECT RoleID FROM dbo.Roles WHERE RoleName=N'Student Affairs Coordinator'"
            ).fetchone()
            representative_role = cursor.execute(
                "SELECT RoleID FROM dbo.Roles WHERE RoleName=N'Club Representative'"
            ).fetchone()
            self.assertIsNotNone(coordinator_role)
            self.assertIsNotNone(representative_role)
            event_type_id = self._insert_identity(
                cursor,
                "INSERT dbo.EventTypes(EventTypeName,Description,IsActive) VALUES(?,?,1)",
                (tag + "Type", "A11 rollback-only event type"),
            )
            del event_type_id  # EventTypes is not an IDENTITY source needed by later assertions.

            actor_id = self._insert_identity(
                cursor,
                "INSERT dbo.Users(FullName,Email,PasswordHash,IsActive) VALUES(?,?,N'A11_TEST_ONLY_HASH',1)",
                (tag + "Actor", tag + "actor@example.invalid"),
            )
            participant_id = self._insert_identity(
                cursor,
                "INSERT dbo.Users(FullName,Email,PasswordHash,IsActive) VALUES(?,?,N'A11_TEST_ONLY_HASH',1)",
                (tag + "Participant", tag + "participant@example.invalid"),
            )
            outsider_id = self._insert_identity(
                cursor,
                "INSERT dbo.Users(FullName,Email,PasswordHash,IsActive) VALUES(?,?,N'A11_TEST_ONLY_HASH',1)",
                (tag + "Outsider", tag + "outsider@example.invalid"),
            )
            inactive_id = self._insert_identity(
                cursor,
                "INSERT dbo.Users(FullName,Email,PasswordHash,IsActive) VALUES(?,?,N'A11_TEST_ONLY_HASH',0)",
                (tag + "Inactive", tag + "inactive@example.invalid"),
            )
            fixture_user_ids.extend((actor_id, participant_id, outsider_id, inactive_id))

            for user_id in (actor_id, participant_id, outsider_id):
                self._write(cursor, "INSERT dbo.UserRoles(UserID,RoleID) VALUES(?,?)", (user_id, representative_role[0]))
            self._write(cursor, "INSERT dbo.UserRoles(UserID,RoleID) VALUES(?,?)", (actor_id, coordinator_role[0]))

            club_id = self._insert_identity(
                cursor,
                "INSERT dbo.Clubs(ClubName,Description,FoundedDate,AdvisorName,IsActive) VALUES(?,?,?, ?,1)",
                (tag + "Club", "A11 rollback-only report fixture", "2030-01-01", "A11 test"),
            )
            empty_club_id = self._insert_identity(
                cursor,
                "INSERT dbo.Clubs(ClubName,Description,FoundedDate,AdvisorName,IsActive) VALUES(?,?,?, ?,1)",
                (tag + "EmptyClub", "A11 rollback-only empty club", "2030-01-01", "A11 test"),
            )
            fixture_club_ids.extend((club_id, empty_club_id))
            self._write(
                cursor,
                "INSERT dbo.ClubMemberships(ClubID,UserID,MembershipType,IsActive) VALUES(?,?,N'Representative',1)",
                (club_id, actor_id),
            )
            self._write(
                cursor,
                "INSERT dbo.ClubMemberships(ClubID,UserID,MembershipType,IsActive) VALUES(?,?,N'Representative',1)",
                (empty_club_id, actor_id),
            )

            hall_id = self._insert_identity(
                cursor,
                "INSERT dbo.Halls(HallName,Capacity,Location,IsActive) VALUES(?,10,N'A11 fixture',1)",
                (tag + "Hall",),
            )
            equipment_id = self._insert_identity(
                cursor,
                "INSERT dbo.Equipment(EquipmentName,Quantity,OutOfServiceQuantity,Description,IsActive) VALUES(?,5,1,N'A11 fixture',1)",
                (tag + "Equipment",),
            )
            budget_id = self._insert_identity(
                cursor,
                "INSERT dbo.ClubBudgets(ClubID,AcademicYear,BudgetAmount) VALUES(?,?,?)",
                (club_id, "2030-2031", Decimal("1000.00")),
            )
            event_id = self._insert_identity(
                cursor,
                "INSERT dbo.Events(ClubID,EventTypeID,CreatedByUserID,Title,Description,StartDateTime,EndDateTime,ExpectedParticipants,Status) "
                "VALUES(?,?,?,?,?,CONVERT(datetime2(0),N'2030-01-15T09:00:00'),CONVERT(datetime2(0),N'2030-01-15T10:00:00'),2,N'Submitted')",
                (club_id, cursor.execute("SELECT EventTypeID FROM dbo.EventTypes WHERE EventTypeName=?", tag + "Type").fetchone()[0], actor_id, tag + "Event", "A11 rollback-only report fixture"),
            )
            self._write(
                cursor,
                "INSERT dbo.HallAllocations(EventID,HallID,AllocationStatus) VALUES(?,?,N'Active')",
                (event_id, hall_id),
            )
            self._write(
                cursor,
                "UPDATE dbo.Events SET Status=N'Approved',ReviewedByUserID=?,ReviewedAt=SYSDATETIME() WHERE EventID=?",
                (actor_id, event_id),
            )

            self._write(
                cursor,
                "INSERT dbo.EventParticipants(EventID,UserID,Status) VALUES(?,?,N'Registered')",
                (event_id, actor_id),
            )
            self._write(
                cursor,
                "INSERT dbo.EventParticipants(EventID,UserID,Status) VALUES(?,?,N'Attended')",
                (event_id, participant_id),
            )

            expense_id = self._insert_identity(
                cursor,
                "INSERT dbo.ExpenseRequests(EventID,ClubID,ClubBudgetID,ExpenseType,Description,Amount,RequestedByUserID,Status) "
                "VALUES(?,?,?,?,?,?,?,N'Pending')",
                (event_id, club_id, budget_id, "A11 test", "A11 rollback-only expense", Decimal("100.00"), actor_id),
            )
            self._write(
                cursor,
                "UPDATE dbo.ExpenseRequests SET Status=N'Approved',DecidedByUserID=?,DecidedAt=SYSDATETIME() WHERE ExpenseRequestID=?",
                (actor_id, expense_id),
            )
            for amount in (Decimal("20.00"), Decimal("30.00")):
                self._write(
                    cursor,
                    "INSERT dbo.Payments(ExpenseRequestID,PaymentAmount,RecordedByUserID,IdempotencyKey,Notes) VALUES(?,?,?,?,N'A11 rollback-only')",
                    (expense_id, amount, actor_id, str(uuid.uuid4())),
                )

            self._write(
                cursor,
                "INSERT dbo.EquipmentAllocations(EventID,EquipmentID,Quantity,AllocationStatus) VALUES(?,?,2,N'Active')",
                (event_id, equipment_id),
            )
            self._write(
                cursor,
                "INSERT dbo.EquipmentAllocations(EventID,EquipmentID,Quantity,AllocationStatus) VALUES(?,?,1,N'Cancelled')",
                (event_id, equipment_id),
            )

            self._assert_test_database(cursor)
            cursor.execute(f"CREATE USER [{app_user}] WITHOUT LOGIN")
            self._assert_test_database(cursor)
            cursor.execute(f"ALTER ROLE SocietasAppRole ADD MEMBER [{app_user}]")

            self._set_signed_context(cursor, "USER", actor_id)
            cursor.execute("EXEC dbo.usp_Report_AssertActor ?", actor_id)

            with self.assertRaises(pyodbc.Error) as denied_view:
                self._call_as_app_role(
                    cursor,
                    app_user,
                    "SELECT TOP (0) HallAllocationID FROM dbo.vw_ReportHallUsage",
                    (),
                )
            self.assertIn("229", str(denied_view.exception))

            hall_rows = self._call_as_app_role(
                cursor,
                app_user,
                "EXEC dbo.usp_Report_HallUsage ?,?,?,?, ?,?",
                (actor_id, None, None, hall_id, "Approved", "Active"),
            )
            self.assertEqual(len(hall_rows), 1)
            self.assertEqual((hall_rows[0].HallID, hall_rows[0].EventID, hall_rows[0].ScheduledUsageMinutes), (hall_id, event_id, 60))

            boundary_rows = self._call_as_app_role(
                cursor,
                app_user,
                "EXEC dbo.usp_Report_HallUsage ?,?,?,?, ?,?",
                (actor_id, "2030-01-15T10:00:00", None, hall_id, "Approved", "Active"),
            )
            self.assertEqual(boundary_rows, [], "event ending exactly at FromDateTime must be excluded")
            empty_hall_rows = self._call_as_app_role(
                cursor,
                app_user,
                "EXEC dbo.usp_Report_HallUsage ?,?,?,?, ?,?",
                (actor_id, None, None, -1, None, None),
            )
            self.assertEqual(empty_hall_rows, [])

            club_rows = self._call_as_app_role(
                cursor,
                app_user,
                "EXEC dbo.usp_Report_ClubEvents ?,?,?,?,?,?",
                (actor_id, None, None, club_id, None, "Approved"),
            )
            self.assertEqual(len(club_rows), 1)
            self.assertEqual((club_rows[0].EventID, club_rows[0].FilteredClubEventCount), (event_id, 1))
            self.assertEqual((club_rows[0].RegistrationCount, club_rows[0].AttendedCount), (2, 1))
            empty_club_rows = self._call_as_app_role(
                cursor,
                app_user,
                "EXEC dbo.usp_Report_ClubEvents ?,?,?,?,?,?",
                (actor_id, None, None, empty_club_id, None, None),
            )
            self.assertEqual(len(empty_club_rows), 1)
            self.assertIsNone(empty_club_rows[0].EventID)
            self.assertEqual(empty_club_rows[0].RegistrationCount, 0)

            budget_rows = self._call_as_app_role(
                cursor,
                app_user,
                "EXEC dbo.usp_Report_BudgetExpenses ?,?,?",
                (actor_id, club_id, "2030-2031"),
            )
            self.assertEqual(len(budget_rows), 1)
            self.assertEqual(budget_rows[0].BudgetAmount, Decimal("1000.00"))
            self.assertEqual(budget_rows[0].ApprovedExpenseAmount, Decimal("100.00"))
            self.assertEqual(budget_rows[0].PaidAmount, Decimal("50.00"))
            self.assertEqual(budget_rows[0].ApprovedUnpaidAmount, Decimal("50.00"))
            self.assertEqual(budget_rows[0].AvailableBudget, Decimal("900.00"))
            no_budget_rows = self._call_as_app_role(
                cursor,
                app_user,
                "EXEC dbo.usp_Report_BudgetExpenses ?,?,?",
                (actor_id, empty_club_id, "2030-2031"),
            )
            self.assertEqual(len(no_budget_rows), 1)
            self.assertEqual((no_budget_rows[0].HasBudget, no_budget_rows[0].BudgetAmount), (False, Decimal("0.00")))

            equipment_rows = self._call_as_app_role(
                cursor,
                app_user,
                "EXEC dbo.usp_Report_EquipmentUsage ?,?,?,?,?,?",
                (actor_id, None, None, equipment_id, None, 1),
            )
            self.assertEqual(len(equipment_rows), 1)
            self.assertEqual(
                (equipment_rows[0].InventoryQuantity, equipment_rows[0].OutOfServiceQuantity,
                 equipment_rows[0].ActiveAllocatedQuantity, equipment_rows[0].CancelledAllocationQuantity,
                 equipment_rows[0].HistoricalAllocationQuantity, equipment_rows[0].AllocationRecordCount),
                (5, 1, 2, 1, 3, 2),
            )

            self._set_signed_context(cursor, "USER", actor_id)
            with self.assertRaises(pyodbc.Error) as mismatch:
                self._call_as_app_role(
                    cursor,
                    app_user,
                    "EXEC dbo.usp_Report_HallUsage ?,NULL,NULL,NULL,NULL,NULL",
                    (outsider_id,),
                )
            self.assertIn("52105", str(mismatch.exception))

            for key in (
                "societas_actor_kind",
                "societas_actor_id",
                "societas_correlation_id",
                "societas_audit_nonce",
                "societas_audit_mac",
            ):
                cursor.execute(
                    "EXEC sys.sp_set_session_context @key=?, @value=NULL, @read_only=0",
                    key,
                )
            with self.assertRaises(pyodbc.Error) as missing_context:
                self._call_as_app_role(
                    cursor,
                    app_user,
                    "EXEC dbo.usp_Report_HallUsage ?,NULL,NULL,NULL,NULL,NULL",
                    (actor_id,),
                )
            self.assertIn("52105", str(missing_context.exception))

            self._set_signed_context(cursor, "USER", inactive_id)
            with self.assertRaises(pyodbc.Error) as inactive_denial:
                self._call_as_app_role(
                    cursor,
                    app_user,
                    "EXEC dbo.usp_Report_HallUsage ?,NULL,NULL,NULL,NULL,NULL",
                    (inactive_id,),
                )
            self.assertIn("52104", str(inactive_denial.exception))

            self._set_signed_context(cursor, "USER", actor_id)
            cursor.execute(
                "EXEC sys.sp_set_session_context @key=N'societas_audit_mac',@value=?,@read_only=0",
                "00" * 32,
            )
            with self.assertRaises(pyodbc.Error) as invalid_signature:
                self._call_as_app_role(
                    cursor,
                    app_user,
                    "EXEC dbo.usp_Report_HallUsage ?,NULL,NULL,NULL,NULL,NULL",
                    (actor_id,),
                )
            self.assertIn("55014", str(invalid_signature.exception))

            self._set_signed_context(cursor, "USER", outsider_id)
            scoped_rows = self._call_as_app_role(
                cursor,
                app_user,
                "EXEC dbo.usp_Report_HallUsage ?,NULL,NULL,?,?,?",
                (outsider_id, hall_id, "Approved", "Active"),
            )
            self.assertEqual(scoped_rows, [], "non-member must not see another club's hall allocation")
            with self.assertRaises(pyodbc.Error) as budget_denial:
                self._call_as_app_role(
                    cursor,
                    app_user,
                    "EXEC dbo.usp_Report_BudgetExpenses ?,?,?",
                    (outsider_id, club_id, "2030-2031"),
                )
            self.assertIn("52123", str(budget_denial.exception))

        finally:
            if transaction_open:
                db.rollback()
            db.close()

        verify_db, verify_cursor = self._connect_test_db()
        try:
            verify_cursor.execute(
                "SELECT "
                "(SELECT COUNT(*) FROM dbo.Users WHERE Email LIKE ?) + "
                "(SELECT COUNT(*) FROM dbo.Clubs WHERE ClubName LIKE ?) + "
                "(SELECT COUNT(*) FROM dbo.Events WHERE Title LIKE ?) + "
                "(SELECT COUNT(*) FROM dbo.Equipment WHERE EquipmentName LIKE ?) + "
                "(SELECT COUNT(*) FROM dbo.EventTypes WHERE EventTypeName LIKE ?) + "
                "(SELECT COUNT(*) FROM dbo.AuditLogs WHERE CorrelationID=?) + "
                "(SELECT COUNT(*) FROM sys.database_principals WHERE name=?)",
                tag + "%", tag + "%", tag + "%", tag + "%", tag + "%",
                str(system_correlation), app_user,
            )
            self.assertEqual(verify_cursor.fetchone()[0], 0, "fixture rows, audit rows, or temporary role user survived rollback")
        finally:
            verify_db.rollback()
            verify_db.close()


if __name__ == "__main__":
    unittest.main()

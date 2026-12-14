import os
import unittest
import uuid
from datetime import date

import pyodbc
from flask import g, session

from app import create_app
from app.repositories.participants import connect
from _sqlserver_safety import require_connection_target, require_current_database, require_strict_tls


TEST_DATABASE = "Societas_A08_Test"


class A08LiveAcceptanceTests(unittest.TestCase):
    """A08 live tests: SA fixture connection for setup/cleanup, signed app connection for procedures."""

    @classmethod
    def setUpClass(cls):
        fixture_cs = os.environ.get("SOCIETAS_TEST_FIXTURE_CONNECTION")
        app_cs = os.environ.get("SOCIETAS_DB_CONNECTION")
        secret = os.environ.get("SOCIETAS_SECRET_KEY")

        if not fixture_cs:
            raise unittest.SkipTest("SOCIETAS_TEST_FIXTURE_CONNECTION tanımlı değil.")
        if not app_cs:
            raise RuntimeError("SOCIETAS_DB_CONNECTION tanımlı değil.")
        if not secret:
            raise RuntimeError("SOCIETAS_SECRET_KEY tanımlı değil.")

        require_connection_target(fixture_cs, TEST_DATABASE, label="A08 fixture")
        require_connection_target(app_cs, TEST_DATABASE, label="A08 application")
        require_strict_tls(fixture_cs, label="A08 fixture")
        require_strict_tls(app_cs, label="A08 application")
        app_db = pyodbc.connect(app_cs, autocommit=True)
        try:
            require_current_database(app_db, TEST_DATABASE, label="A08 application")
        finally:
            app_db.close()

        cls.fixture_conn = pyodbc.connect(fixture_cs, autocommit=False)
        cls.app = create_app({"SECRET_KEY": secret})
        cls._fixture_ids = {"users": [], "clubs": [], "collaborations": []}

        cur = cls.fixture_conn.cursor()
        dbname = cur.execute("SELECT DB_NAME()").fetchone()[0]
        if dbname != TEST_DATABASE:
            cls.fixture_conn.close()
            raise RuntimeError(
                f"Güvenlik nedeniyle test durduruldu. Beklenen {TEST_DATABASE}, "
                f"mevcut fixture veritabanı: {dbname}"
            )
        require_current_database(cls.fixture_conn, TEST_DATABASE, label="A08 fixture")

        required = cur.execute("""
            SELECT COUNT(*)
            FROM sys.procedures
            WHERE name IN (
                'usp_Collaboration_Create',
                'usp_Collaboration_Invite',
                'usp_Collaboration_Respond',
                'usp_Collaboration_Task_Create',
                'usp_Collaboration_Task_Update',
                'usp_Collaboration_SetStatus'
            )
        """).fetchone()[0]
        if required != 6:
            cls.fixture_conn.close()
            raise RuntimeError(f"Gerekli A08 prosedürleri eksik: {required}/6")

        role = cur.execute("""
            SELECT TOP (1) RoleID
            FROM dbo.Roles
            WHERE RoleName = N'Club Representative'
        """).fetchone()
        if role is None:
            cls.fixture_conn.close()
            raise RuntimeError("'Club Representative' rolü bulunamadı.")
        cls.role_id = role[0]

    @classmethod
    def tearDownClass(cls):
        if hasattr(cls, "fixture_conn"):
            try:
                cls.fixture_conn.rollback()
            except pyodbc.Error:
                pass
            cls.fixture_conn.close()

    def setUp(self):
        self.token = uuid.uuid4().hex
        self.user_ids = []
        self.club_ids = []
        self.collaboration_ids = []

        cur = self.__class__.fixture_conn.cursor()
        try:
            self.user1 = self._create_user(cur, "owner")
            self.user2 = self._create_user(cur, "invitee")
            self.club1 = self._create_club(cur, "owner")
            self.club2 = self._create_club(cur, "invitee")

            self._create_membership(cur, self.user1, self.club1)
            self._create_membership(cur, self.user2, self.club2)
            cur.execute(
                "INSERT dbo.UserRoles(UserID, RoleID) VALUES (?, ?), (?, ?)",
                self.user1, self.role_id, self.user2, self.role_id
            )
            self.__class__.fixture_conn.commit()
        except Exception:
            self.__class__.fixture_conn.rollback()
            self._cleanup_fixtures()
            raise

    def tearDown(self):
        self._cleanup_fixtures()

    def _create_user(self, cur, suffix):
        row = cur.execute("""
            SET NOCOUNT ON;
            INSERT dbo.Users(FullName, Email, PasswordHash, IsActive)
            VALUES (?, ?, N'A08_TEST_ONLY_HASH', 1);
            SELECT CONVERT(int, SCOPE_IDENTITY());
        """, f"A08 Test {suffix} {self.token}",
             f"a08_{self.token}_{suffix}@example.invalid").fetchone()
        user_id = int(row[0])
        self.user_ids.append(user_id)
        return user_id

    def _create_club(self, cur, suffix):
        row = cur.execute("""
            SET NOCOUNT ON;
            INSERT dbo.Clubs
                (ClubName, Description, IsActive, FoundedDate, AdvisorName)
            VALUES (?, N'Disposable A08 live-test fixture', 1, ?, N'A08 fixture');
            SELECT CONVERT(int, SCOPE_IDENTITY());
        """, f"A08_TEST_{self.token}_{suffix}", date(2026, 1, 1)).fetchone()
        club_id = int(row[0])
        self.club_ids.append(club_id)
        return club_id

    @staticmethod
    def _create_membership(cur, user_id, club_id):
        cur.execute("""
            INSERT dbo.ClubMemberships(ClubID, UserID, MembershipType, IsActive)
            VALUES (?, ?, N'Representative', 1)
        """, club_id, user_id)

    def _signed_execute(self, actor_id, sql, *params):
        # connect() creates the required signed audit session context.
        with self.__class__.app.test_request_context("/a08-live-test"):
            session["user_id"] = actor_id
            g.audit_correlation_id = str(uuid.uuid4()).upper()
            db = connect()
            try:
                cur = db.cursor()
                cur.execute(sql, *params)
                row = cur.fetchone()
                db.commit()
                return row
            except Exception:
                db.rollback()
                raise
            finally:
                db.close()

    def _create_collaboration(self):
        row = self._signed_execute(
            self.user1,
            """
            EXEC dbo.usp_Collaboration_Create
                @Title = ?, @Description = ?, @CreatedByClubID = ?,
                @CreatedByUserID = ?, @RelatedEventID = NULL
            """,
            f"A08 Test {self.token}", "Live acceptance test",
            self.club1, self.user1
        )
        self.assertIsNotNone(row)
        collaboration_id = int(row[0])
        self.collaboration_ids.append(collaboration_id)
        return collaboration_id

    def test_01_complete_collaboration_workflow(self):
        collaboration_id = self._create_collaboration()

        invited = self._signed_execute(
            self.user1,
            """
            EXEC dbo.usp_Collaboration_Invite
                @CollaborationID = ?, @ClubID = ?,
                @ActorUserID = ?, @Responsibility = ?
            """,
            collaboration_id, self.club2, self.user1, "Acceptance testing"
        )
        self.assertIsNotNone(invited)
        self.assertEqual(invited[2], "Pending")

        accepted = self._signed_execute(
            self.user2,
            """
            EXEC dbo.usp_Collaboration_Respond
                @CollaborationID = ?, @ClubID = ?,
                @ActorUserID = ?, @Decision = ?, @ResponseNote = ?
            """,
            collaboration_id, self.club2, self.user2,
            "Accepted", "Accepted by live test"
        )
        self.assertIsNotNone(accepted)
        self.assertEqual(accepted[2], "Accepted")

        task = self._signed_execute(
            self.user1,
            """
            EXEC dbo.usp_Collaboration_Task_Create
                @CollaborationID = ?, @AssignedClubID = ?,
                @Title = ?, @Description = ?, @DueDate = NULL,
                @ActorUserID = ?
            """,
            collaboration_id, self.club2,
            f"A08 Task {self.token}", "Acceptance task", self.user1
        )
        self.assertIsNotNone(task)
        task_id = int(task[0])
        self.assertEqual(task[5], "Open")

        updated = self._signed_execute(
            self.user2,
            """
            EXEC dbo.usp_Collaboration_Task_Update
                @CollaborationTaskID = ?, @Status = ?, @ActorUserID = ?
            """,
            task_id, "InProgress", self.user2
        )
        self.assertIsNotNone(updated)
        self.assertEqual(updated[5], "InProgress")

        completed_task = self._signed_execute(
            self.user2,
            """
            EXEC dbo.usp_Collaboration_Task_Update
                @CollaborationTaskID = ?, @Status = ?, @ActorUserID = ?
            """,
            task_id, "Completed", self.user2
        )
        self.assertIsNotNone(completed_task)
        self.assertEqual(completed_task[5], "Completed")

        closed = self._signed_execute(
            self.user1,
            """
            EXEC dbo.usp_Collaboration_SetStatus
                @CollaborationID = ?, @Status = ?, @ActorUserID = ?
            """,
            collaboration_id, "Completed", self.user1
        )
        self.assertIsNotNone(closed)
        self.assertEqual(closed[6], "Completed")

    def test_02_task_cannot_be_assigned_to_pending_club(self):
        collaboration_id = self._create_collaboration()
        self._signed_execute(
            self.user1,
            """
            EXEC dbo.usp_Collaboration_Invite
                @CollaborationID = ?, @ClubID = ?,
                @ActorUserID = ?, @Responsibility = ?
            """,
            collaboration_id, self.club2, self.user1, "Pending club"
        )

        with self.assertRaises(pyodbc.Error):
            self._signed_execute(
                self.user1,
                """
                EXEC dbo.usp_Collaboration_Task_Create
                    @CollaborationID = ?, @AssignedClubID = ?,
                    @Title = ?, @Description = ?, @DueDate = NULL,
                    @ActorUserID = ?
                """,
                collaboration_id, self.club2,
                f"Rejected task {self.token}", "Negative test", self.user1
            )

    def test_03_nonrepresentative_cannot_create_collaboration(self):
        cur = self.__class__.fixture_conn.cursor()
        outsider = self._create_user(cur, "outsider")
        self.__class__.fixture_conn.commit()

        with self.assertRaises(pyodbc.Error):
            self._signed_execute(
                outsider,
                """
                EXEC dbo.usp_Collaboration_Create
                    @Title = ?, @Description = ?, @CreatedByClubID = ?,
                    @CreatedByUserID = ?, @RelatedEventID = NULL
                """,
                f"Unauthorized {self.token}", "Negative test",
                self.club1, outsider
            )

    def _cleanup_fixtures(self):
        cls = self.__class__
        if not hasattr(cls, "fixture_conn"):
            return
        cur = cls.fixture_conn.cursor()
        try:
            # Delete only rows created by this test run; children before parents.
            if self.collaboration_ids:
                marks = ",".join("?" for _ in self.collaboration_ids)
                cur.execute(
                    f"DELETE FROM dbo.CollaborationTasks WHERE CollaborationID IN ({marks})",
                    *self.collaboration_ids
                )
                cur.execute(
                    f"DELETE FROM dbo.CollaborationClubs WHERE CollaborationID IN ({marks})",
                    *self.collaboration_ids
                )
                cur.execute(
                    f"DELETE FROM dbo.Collaborations WHERE CollaborationID IN ({marks})",
                    *self.collaboration_ids
                )
            if self.club_ids:
                marks = ",".join("?" for _ in self.club_ids)
                cur.execute(
                    f"DELETE FROM dbo.ClubMemberships WHERE ClubID IN ({marks})",
                    *self.club_ids
                )
            if self.user_ids:
                marks = ",".join("?" for _ in self.user_ids)
                cur.execute(
                    f"DELETE FROM dbo.UserRoles WHERE UserID IN ({marks})",
                    *self.user_ids
                )
            if self.club_ids:
                marks = ",".join("?" for _ in self.club_ids)
                cur.execute(f"DELETE FROM dbo.Clubs WHERE ClubID IN ({marks})", *self.club_ids)
            if self.user_ids:
                marks = ",".join("?" for _ in self.user_ids)
                cur.execute(f"DELETE FROM dbo.Users WHERE UserID IN ({marks})", *self.user_ids)
            cls.fixture_conn.commit()
        except Exception:
            cls.fixture_conn.rollback()
            raise


if __name__ == "__main__":
    unittest.main(verbosity=2)

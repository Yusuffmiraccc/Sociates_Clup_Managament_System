"""Opt-in A10 SQL acceptance. Uses test-only fixtures and the real restricted app login."""

from contextlib import closing
from datetime import date
import os
import unittest
import uuid

import pyodbc
from flask import g, session

from app import create_app
from app.repositories.participants import connect
from _sqlserver_safety import require_connection_target, require_current_database, require_strict_tls


TEST_DATABASE = "Societas_A10_Test"


@unittest.skipUnless(os.environ.get("SOCIETAS_RUN_A10_SQLSERVER_TESTS") == "1",
                     "set SOCIETAS_RUN_A10_SQLSERVER_TESTS=1 with provisioned key and fixture/app connections")
class LiveAuditSqlServerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.fixture_connection = os.environ.get("SOCIETAS_TEST_FIXTURE_CONNECTION")
        cls.app_connection = os.environ.get("SOCIETAS_DB_CONNECTION")
        cls.secret = os.environ.get("SOCIETAS_SECRET_KEY")
        if not cls.fixture_connection or not cls.app_connection or not cls.secret:
            raise unittest.SkipTest("explicit fixture/app SQL connections and Flask secret are required")
        require_connection_target(cls.fixture_connection, TEST_DATABASE, label="A10 fixture")
        require_connection_target(cls.app_connection, TEST_DATABASE, label="A10 application")
        require_strict_tls(cls.fixture_connection, label="A10 fixture")
        require_strict_tls(cls.app_connection, label="A10 application")
        app_db = pyodbc.connect(cls.app_connection, autocommit=True)
        try:
            require_current_database(app_db, TEST_DATABASE, label="A10 application")
        finally:
            app_db.close()
        cls.tag = "CODEX_A10_" + uuid.uuid4().hex + "_"
        cls.app = create_app({"SECRET_KEY": cls.secret})
        with closing(pyodbc.connect(cls.fixture_connection, autocommit=False)) as db:
            require_current_database(db, TEST_DATABASE, label="A10 fixture")
            c = db.cursor()
            c.execute("SELECT COUNT(*) FROM dbo.Users WHERE LEFT(Email,LEN(?))=? OR LEFT(FullName,LEN(?))=?", cls.tag, cls.tag, cls.tag, cls.tag)
            if c.fetchone()[0]:
                raise AssertionError("A10 fixture tag collision; no writes attempted")
            c.execute("SELECT RoleID FROM dbo.Roles WHERE RoleName=N'Club Representative'")
            role = c.fetchone()
            if not role:
                raise unittest.SkipTest("Club Representative role is not installed")
            cls.role_id = role[0]
            c.execute("SET NOCOUNT ON; INSERT dbo.Users(FullName,Email,PasswordHash,IsActive) VALUES(?,?,N'A10_TEST_ONLY_HASH',1); SELECT CONVERT(int,SCOPE_IDENTITY())", cls.tag + "actor", cls.tag + "actor@example.invalid")
            cls.actor_id = c.fetchone()[0]
            c.execute("SET NOCOUNT ON; INSERT dbo.Clubs(ClubName,Description,IsActive,FoundedDate,AdvisorName) VALUES(?,?,1,?,N'A10 fixture'); SELECT CONVERT(int,SCOPE_IDENTITY())", cls.tag + "CLUB", "A10 disposable audit fixture", date(2026, 1, 1))
            cls.club_id = c.fetchone()[0]
            c.execute("INSERT dbo.UserRoles(UserID,RoleID) VALUES(?,?)", cls.actor_id, cls.role_id)
            c.execute("INSERT dbo.ClubMemberships(ClubID,UserID,MembershipType,IsActive) VALUES(?,?,N'Representative',1)", cls.club_id, cls.actor_id)
            db.commit()

    @classmethod
    def tearDownClass(cls):
        if not getattr(cls, "fixture_connection", None) or not getattr(cls, "tag", None):
            return
        require_connection_target(cls.fixture_connection, TEST_DATABASE, label="A10 cleanup")
        require_strict_tls(cls.fixture_connection, label="A10 cleanup")
        with closing(pyodbc.connect(cls.fixture_connection, autocommit=False)) as db:
            require_current_database(db, TEST_DATABASE, label="A10 cleanup")
            c = db.cursor()
            c.execute("DELETE d FROM dbo.ClubDecisions d JOIN dbo.Clubs cl ON cl.ClubID=d.ClubID WHERE LEFT(cl.ClubName,LEN(?))=? AND LEFT(d.Title,LEN(?))=?", cls.tag, cls.tag, cls.tag, cls.tag)
            c.execute("DELETE cm FROM dbo.ClubMemberships cm JOIN dbo.Users u ON u.UserID=cm.UserID WHERE LEFT(u.Email,LEN(?))=?", cls.tag, cls.tag)
            c.execute("DELETE ur FROM dbo.UserRoles ur JOIN dbo.Users u ON u.UserID=ur.UserID WHERE LEFT(u.Email,LEN(?))=?", cls.tag, cls.tag)
            c.execute("DELETE FROM dbo.Clubs WHERE LEFT(ClubName,LEN(?))=?", cls.tag, cls.tag)
            c.execute("DELETE FROM dbo.Users WHERE LEFT(Email,LEN(?))=?", cls.tag, cls.tag)
            c.execute("SELECT (SELECT COUNT(*) FROM dbo.Users WHERE LEFT(Email,LEN(?))=?) + (SELECT COUNT(*) FROM dbo.Clubs WHERE LEFT(ClubName,LEN(?))=?)", cls.tag, cls.tag, cls.tag, cls.tag)
            if c.fetchone()[0]:
                db.rollback()
                raise AssertionError("A10 tagged user or club remains after cleanup")
            db.commit()

    def _signed_app_connection(self, correlation_id):
        with self.app.test_request_context("/a10-test"):
            session["user_id"] = self.actor_id
            g.audit_correlation_id = str(correlation_id)
            db = connect()
            try:
                require_current_database(db, TEST_DATABASE, label="A10 application")
            except Exception:
                db.close()
                raise
            return db

    def test_signed_actor_write_rollback_and_direct_impersonation_denial(self):
        correlation = uuid.uuid4()
        db = self._signed_app_connection(correlation)
        try:
            c = db.cursor()
            c.execute("EXEC dbo.usp_A09_CreateDecision ?, ?, ?, ?, ?, ?, ?, ?",
                      self.club_id, self.actor_id, self.tag + "COMMIT", "test-only summary",
                      date(2026, 11, 29), None, None, None)
            decision_id = c.fetchone()[0]
            db.commit()
        finally:
            db.close()
        with closing(pyodbc.connect(self.fixture_connection)) as fixture:
            row = fixture.cursor().execute(
                "SELECT ActorKind,ActorUserID,Module,ActionName,Outcome,EntityType,EntityID,CorrelationID "
                "FROM dbo.AuditLogs WHERE CorrelationID=? AND EntityType=N'ClubDecisions'", str(correlation)
            ).fetchone()
            self.assertIsNotNone(row)
            self.assertEqual((row[0], row[1], row[2], row[3], row[4], row[5]),
                             ("USER", self.actor_id, "A09", "CREATED", "SUCCESS", "ClubDecisions"))
            self.assertEqual(row[6], "DecisionID=" + str(decision_id))

        rollback_correlation = uuid.uuid4()
        db = self._signed_app_connection(rollback_correlation)
        try:
            c = db.cursor()
            c.execute("EXEC dbo.usp_A09_CreateDecision ?, ?, ?, ?, ?, ?, ?, ?",
                      self.club_id, self.actor_id, self.tag + "ROLLBACK", "rollback-only summary",
                      date(2026, 11, 29), None, None, None)
            db.rollback()
        finally:
            db.close()
        with closing(pyodbc.connect(self.fixture_connection)) as fixture:
            c = fixture.cursor()
            c.execute("SELECT COUNT(*) FROM dbo.ClubDecisions WHERE Title=?", self.tag + "ROLLBACK")
            self.assertEqual(c.fetchone()[0], 0)
            c.execute("SELECT COUNT(*) FROM dbo.AuditLogs WHERE CorrelationID=? AND EntityType=N'ClubDecisions'", str(rollback_correlation))
            self.assertEqual(c.fetchone()[0], 0)

        forged = pyodbc.connect(self.app_connection, autocommit=False)
        try:
            require_current_database(forged, TEST_DATABASE, label="A10 application")
            c = forged.cursor()
            for key, value in (("societas_actor_kind", "USER"), ("societas_actor_id", self.actor_id),
                               ("societas_correlation_id", str(uuid.uuid4())),
                               ("societas_audit_nonce", str(uuid.uuid4())),
                               ("societas_audit_mac", "00" * 32)):
                c.execute("EXEC sys.sp_set_session_context @key=?, @value=?, @read_only=1", key, value)
            with self.assertRaises(pyodbc.Error) as error:
                c.execute("EXEC dbo.usp_Audit_Record 'A09','CREATED',N'ClubDecisions',N'forged','SUCCESS',NULL")
            self.assertIn("55014", str(error.exception))
            forged.rollback()
        finally:
            forged.close()

    def test_app_login_has_no_direct_audit_storage_permissions(self):
        db = pyodbc.connect(self.app_connection, autocommit=False)
        try:
            require_current_database(db, TEST_DATABASE, label="A10 application")
            c = db.cursor()
            statements = (
                "SELECT TOP(0) * FROM dbo.AuditLogs",
                "INSERT dbo.AuditLogs(ActorKind,Module,ActionName,Outcome,CorrelationID) SELECT 'SYSTEM','A09','CREATED','SUCCESS',NEWID() WHERE 1=0",
                "UPDATE dbo.AuditLogs SET ActionName=ActionName WHERE 1=0",
                "DELETE FROM dbo.AuditLogs WHERE 1=0",
                "SELECT TOP(0) * FROM dbo.AuditSigningKeys",
            )
            for statement in statements:
                with self.assertRaises(pyodbc.Error) as error:
                    c.execute(statement)
                self.assertIn("229", str(error.exception))
            db.rollback()
        finally:
            db.close()


if __name__ == "__main__":
    unittest.main()

"""Opt-in live A09 acceptance through HTTP + SQL Server.

Requires SOCIETAS_RUN_A09_SQLSERVER_TESTS=1,
SOCIETAS_TEST_FIXTURE_CONNECTION (a disposable-fixture-capable SQL identity),
SOCIETAS_DB_CONNECTION (the real restricted application login), and Docker access
to the running Societas web container. Generated credentials exist only in memory.
"""
from contextlib import closing
from datetime import date
from http.cookiejar import CookieJar
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import HTTPCookieProcessor, Request, build_opener
import hashlib
import json
import os
import re
import secrets
import subprocess
import unittest
import uuid

import pyodbc
from werkzeug.security import generate_password_hash
from _sqlserver_safety import require_connection_target, require_current_database, require_strict_tls


TEST_DATABASE = "Societas_A09_Test"


def _digestable(value):
    if hasattr(value, "isoformat"):
        return value.isoformat()
    if isinstance(value, bytes):
        return value.hex()
    return value


def _fingerprint(db, table):
    cursor = db.cursor()
    cursor.execute("SELECT c.name FROM sys.indexes i JOIN sys.index_columns ic ON ic.object_id=i.object_id AND ic.index_id=i.index_id JOIN sys.columns c ON c.object_id=ic.object_id AND c.column_id=ic.column_id WHERE i.object_id=OBJECT_ID(?) AND i.is_primary_key=1 ORDER BY ic.key_ordinal", "dbo." + table)
    keys = [r[0] for r in cursor.fetchall()]
    if not keys:
        raise AssertionError("Missing primary key for snapshot table " + table)
    cursor.execute("SELECT * FROM dbo.[" + table + "] ORDER BY " + ",".join("[" + key + "]" for key in keys))
    names = [col[0] for col in cursor.description]
    digest = hashlib.sha256()
    count = 0
    for row in cursor.fetchall():
        digest.update(json.dumps([_digestable(x) for x in row], ensure_ascii=True, separators=(",", ":")).encode())
        digest.update(b"\n")
        count += 1
    return count, digest.hexdigest()


class HttpSession:
    def __init__(self, base):
        self.base = base.rstrip("/")
        self.opener = build_opener(HTTPCookieProcessor(CookieJar()))
        self.csrf = None

    def request(self, method, path, body=None, headers=None):
        req = Request(self.base + path, data=body, headers=headers or {}, method=method)
        try:
            with self.opener.open(req, timeout=20) as response:
                return response.status, response.read(), response.headers
        except HTTPError as exc:
            return exc.code, exc.read(), exc.headers

    def json(self, method, path, payload=None):
        data = None if payload is None else json.dumps(payload).encode()
        headers = {"Accept": "application/json"}
        if data is not None:
            headers["Content-Type"] = "application/json"
        if method not in {"GET", "HEAD"}:
            headers["X-CSRF-Token"] = self.csrf or ""
        code, raw, _ = self.request(method, path, data, headers)
        try:
            return code, json.loads(raw.decode() or "{}")
        except (ValueError, UnicodeDecodeError):
            return code, {"text": raw[:200].decode(errors="replace")}

    def login(self, email, password):
        code, page, _ = self.request("GET", "/login?next=%2Fclub-memory")
        if code != 200:
            raise AssertionError("Login page HTTP " + str(code))
        token = re.search(rb'name="csrf_token" value="([^"]+)', page)
        if not token:
            raise AssertionError("Login CSRF field missing")
        form = urlencode({"email": email, "password": password, "csrf_token": token.group(1).decode(), "next": "/club-memory"}).encode()
        code, page, _ = self.request("POST", "/login", form, {"Content-Type": "application/x-www-form-urlencoded"})
        if code != 200 or b"Kurumsal haf\xc4\xb1za" not in page:
            raise AssertionError("Generated fixture login failed; HTTP " + str(code))
        token = re.search(rb'<meta name="csrf-token" content="([^"]+)', page)
        if not token:
            raise AssertionError("Authenticated A09 page/CSRF token missing")
        self.csrf = token.group(1).decode()

    def upload_pdf(self, club_id, title, filename, content):
        boundary = "----A09" + uuid.uuid4().hex
        pieces = []
        def field(name, value):
            pieces.append(("--" + boundary + "\r\nContent-Disposition: form-data; name=\"" + name + "\"\r\n\r\n" + str(value) + "\r\n").encode())
        field("clubId", club_id)
        field("title", title)
        field("category", "Handover")
        pieces.append(("--" + boundary + "\r\nContent-Disposition: form-data; name=\"file\"; filename=\"" + filename + "\"\r\nContent-Type: application/pdf\r\n\r\n").encode() + content + b"\r\n")
        pieces.append(("--" + boundary + "--\r\n").encode())
        body = b"".join(pieces)
        headers = {"Content-Type": "multipart/form-data; boundary=" + boundary, "X-CSRF-Token": self.csrf or "", "Accept": "application/json"}
        code, raw, _ = self.request("POST", "/api/memory/documents", body, headers)
        try:
            return code, json.loads(raw.decode() or "{}")
        except ValueError:
            return code, {"text": raw[:200].decode(errors="replace")}


@unittest.skipUnless(os.environ.get("SOCIETAS_RUN_A09_SQLSERVER_TESTS") == "1", "set SOCIETAS_RUN_A09_SQLSERVER_TESTS=1 with app + fixture DB connections")
class LiveCorporateMemoryAcceptance(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.fixture_connection = os.environ.get("SOCIETAS_TEST_FIXTURE_CONNECTION")
        cls.app_connection = os.environ.get("SOCIETAS_DB_CONNECTION")
        if not cls.fixture_connection or not cls.app_connection:
            raise unittest.SkipTest("explicit fixture and application connection strings are required")
        require_connection_target(cls.fixture_connection, TEST_DATABASE, label="A09 fixture")
        require_connection_target(cls.app_connection, TEST_DATABASE, label="A09 application")
        require_strict_tls(cls.fixture_connection, label="A09 fixture")
        require_strict_tls(cls.app_connection, label="A09 application")
        if re.search(r"(?:^|;)\s*UID\s*=\s*sa\s*(?:;|$)", cls.app_connection, re.I):
            raise AssertionError("The runtime application connection must not use sa")
        app_db = pyodbc.connect(cls.app_connection, autocommit=True)
        try:
            require_current_database(app_db, TEST_DATABASE, label="A09 application")
        finally:
            app_db.close()
        cls.base = os.environ.get("SOCIETAS_LIVE_BASE_URL", "http://127.0.0.1:8080")
        cls.web_container = os.environ.get("SOCIETAS_LIVE_WEB_CONTAINER", "sociatesclupmanagamentsystem-web-1")
        cls.tag = "CODEX_A09CLOSE_" + uuid.uuid4().hex.upper()
        cls.passwords = [secrets.token_urlsafe(30) for _ in range(3)]
        cls.emails = [cls.tag + suffix for suffix in ("_outgoing@example.invalid", "_incoming@example.invalid", "_outsider@example.invalid")]
        cls.protected_tables = ["Users", "UserRoles", "ClubMemberships", "Clubs", "Events", "ClubBudgets", "ExpenseRequests", "Payments"]
        with closing(pyodbc.connect(cls.fixture_connection, autocommit=False)) as db:
            require_current_database(db, TEST_DATABASE, label="A09 fixture")
            cls.before = {table: _fingerprint(db, table) for table in cls.protected_tables}
            c = db.cursor()
            cls.a09_tables = ["ClubDocuments", "ClubDecisions", "ClubTasks", "ManagementHandovers", "HandoverDocuments", "HandoverDecisions", "HandoverTasks"]
            cls.a09_before = {table: c.execute("SELECT COUNT_BIG(*) FROM dbo.[" + table + "]").fetchone()[0] for table in cls.a09_tables}
            c.execute("SELECT (SELECT COUNT(*) FROM dbo.Users WHERE LEFT(Email,LEN(?))=?) + (SELECT COUNT(*) FROM dbo.Clubs WHERE LEFT(ClubName,LEN(?))=?)", cls.tag, cls.tag, cls.tag, cls.tag)
            if c.fetchone()[0]:
                raise AssertionError("Unique A09 fixture tag collision; no writes attempted")
            c.execute("SELECT RoleID FROM dbo.Roles WHERE RoleName=N'Club Representative'")
            role = c.fetchone()
            if not role:
                raise AssertionError("Club Representative role is missing")
            cls.role_id = role[0]
            c.execute("SET NOCOUNT ON; INSERT dbo.Clubs(ClubName,Description,IsActive,FoundedDate,AdvisorName) VALUES(?,?,1,?,?); SELECT CONVERT(int,SCOPE_IDENTITY())", cls.tag + "_CLUB_A", "A09 isolated close fixture", date(2026, 1, 1), "A09 test")
            cls.club_a = c.fetchone()[0]
            c.execute("SET NOCOUNT ON; INSERT dbo.Clubs(ClubName,Description,IsActive,FoundedDate,AdvisorName) VALUES(?,?,1,?,?); SELECT CONVERT(int,SCOPE_IDENTITY())", cls.tag + "_CLUB_B", "A09 isolated close fixture", date(2026, 1, 1), "A09 test")
            cls.club_b = c.fetchone()[0]
            cls.users = []
            for index, (email, password) in enumerate(zip(cls.emails, cls.passwords)):
                c.execute("SET NOCOUNT ON; INSERT dbo.Users(FullName,Email,PasswordHash,IsActive) VALUES(?,?,?,1); SELECT CONVERT(int,SCOPE_IDENTITY())", cls.tag + " user " + str(index + 1), email, generate_password_hash(password))
                user_id = c.fetchone()[0]
                cls.users.append(user_id)
                c.execute("INSERT dbo.UserRoles(UserID,RoleID) VALUES(?,?)", user_id, cls.role_id)
                club_id = cls.club_a if index < 2 else cls.club_b
                membership_type = "Representative" if index != 1 else "Member"
                c.execute("INSERT dbo.ClubMemberships(ClubID,UserID,MembershipType,IsActive) VALUES(?,?,?,1)", club_id, user_id, membership_type)
            db.commit()
        cls.a, cls.b, cls.outsider = cls.users
        cls.sessions = []
        try:
            for email, password in zip(cls.emails, cls.passwords):
                s = HttpSession(cls.base)
                s.login(email, password)
                cls.sessions.append(s)
        except Exception:
            cls.tearDownClass()
            raise

    @classmethod
    def tearDownClass(cls):
        if not getattr(cls, "fixture_connection", None) or not getattr(cls, "tag", None):
            return
        cleanup_error = None
        try:
            require_connection_target(cls.fixture_connection, TEST_DATABASE, label="A09 cleanup")
            require_strict_tls(cls.fixture_connection, label="A09 cleanup")
            with closing(pyodbc.connect(cls.fixture_connection, autocommit=False)) as db:
                require_current_database(db, TEST_DATABASE, label="A09 cleanup")
                c = db.cursor()
                c.execute("SELECT StorageKey FROM dbo.ClubDocuments WHERE LEFT(Title,LEN(?))=?", cls.tag, cls.tag)
                keys = [str(uuid.UUID(str(row[0]))) for row in c.fetchall()]
                for key in keys:
                    if not re.fullmatch(r"[0-9a-fA-F-]{36}", key):
                        raise AssertionError("Refusing file cleanup for an unexpected storage key")
                    document_root = os.environ.get("SOCIETAS_LIVE_DOCUMENT_ROOT")
                    if document_root:
                        root = os.path.realpath(document_root)
                        path = os.path.realpath(os.path.join(root, key))
                        if os.path.commonpath([root, path]) != root:
                            raise AssertionError("Refusing file cleanup outside the configured document root")
                        if os.path.exists(path):
                            os.remove(path)
                    else:
                        subprocess.run(["docker", "exec", cls.web_container, "python", "-c", "import os,sys; p='/var/lib/societas/documents/'+sys.argv[1]; os.path.commonpath(['/var/lib/societas/documents',os.path.realpath(p)]) == '/var/lib/societas/documents' or sys.exit(3); os.path.exists(p) and os.remove(p)", key], check=True, capture_output=True, text=True, timeout=20)
                for table in ("HandoverDocuments", "HandoverDecisions", "HandoverTasks"):
                    c.execute("DELETE x FROM dbo.[" + table + "] x JOIN dbo.ManagementHandovers h ON h.HandoverID=x.HandoverID WHERE LEFT(h.Title,LEN(?))=?", cls.tag, cls.tag)
                c.execute("DELETE FROM dbo.ManagementHandovers WHERE LEFT(Title,LEN(?))=?", cls.tag, cls.tag)
                for table in ("ClubTasks", "ClubDecisions", "ClubDocuments"):
                    c.execute("DELETE FROM dbo.[" + table + "] WHERE LEFT(Title,LEN(?))=?", cls.tag, cls.tag)
                c.execute("DELETE m FROM dbo.ClubMemberships m JOIN dbo.Users u ON u.UserID=m.UserID WHERE LEFT(u.Email,LEN(?))=?", cls.tag, cls.tag)
                c.execute("DELETE ur FROM dbo.UserRoles ur JOIN dbo.Users u ON u.UserID=ur.UserID WHERE LEFT(u.Email,LEN(?))=?", cls.tag, cls.tag)
                c.execute("DELETE FROM dbo.Users WHERE LEFT(Email,LEN(?))=?", cls.tag, cls.tag)
                c.execute("DELETE FROM dbo.Clubs WHERE LEFT(ClubName,LEN(?))=?", cls.tag, cls.tag)
                db.commit()
            with closing(pyodbc.connect(cls.fixture_connection, autocommit=False)) as db:
                c = db.cursor()
                c.execute("SELECT (SELECT COUNT(*) FROM dbo.Users WHERE LEFT(Email,LEN(?))=?) + (SELECT COUNT(*) FROM dbo.Clubs WHERE LEFT(ClubName,LEN(?))=?)", cls.tag, cls.tag, cls.tag, cls.tag)
                if c.fetchone()[0]: raise AssertionError("tagged users or clubs remain after cleanup")
                for table in ("ClubDocuments", "ClubDecisions", "ClubTasks", "ManagementHandovers"):
                    c.execute("SELECT COUNT_BIG(*) FROM dbo.[" + table + "] WHERE LEFT(Title,LEN(?))=?", cls.tag, cls.tag)
                    if c.fetchone()[0]: raise AssertionError("tagged A09 records remain in " + table)
                for table in ("HandoverDocuments", "HandoverDecisions", "HandoverTasks"):
                    c.execute("SELECT COUNT_BIG(*) FROM dbo.[" + table + "] x JOIN dbo.ManagementHandovers h ON h.HandoverID=x.HandoverID WHERE LEFT(h.Title,LEN(?))=?", cls.tag, cls.tag)
                    if c.fetchone()[0]: raise AssertionError("tagged handover links remain in " + table)
                cls.a09_after = {table: c.execute("SELECT COUNT_BIG(*) FROM dbo.[" + table + "]").fetchone()[0] for table in cls.a09_tables}
                cls.after = {table: _fingerprint(db, table) for table in cls.protected_tables}
                if cls.a09_after != cls.a09_before:
                    raise AssertionError("A09 table counts differ after fixture cleanup")
                if cls.after != cls.before:
                    raise AssertionError("protected user/club/event/finance snapshots differ after cleanup")
        except Exception as exc:
            cleanup_error = exc
        if cleanup_error:
            raise cleanup_error

    def _assert_api(self, session, method, path, status, payload=None):
        code, data = session.json(method, path, payload)
        self.assertEqual(code, status, (method, path, code, data))
        return data

    @staticmethod
    def _local_document_file(storage_key):
        document_root = os.environ.get("SOCIETAS_LIVE_DOCUMENT_ROOT")
        if not document_root:
            return None
        root = os.path.realpath(document_root)
        path = os.path.realpath(os.path.join(root, storage_key))
        if os.path.commonpath([root, path]) != root:
            raise AssertionError("Refusing file access outside the configured document root")
        return root, path

    def test_a09_http_sql_file_and_handover_acceptance(self):
        a, b, outsider = self.sessions
        prefix = self.tag
        for kind in ("documents", "decisions", "tasks", "handovers"):
            self._assert_api(a, "GET", f"/api/memory/{kind}?clubId={self.club_a}", 200)

        raw = b"%PDF-1.7\nA09 private fixture payload\n"
        status, created = a.upload_pdf(self.club_a, prefix + "_DOC", "../../evidence.pdf", raw)
        self.assertEqual(status, 201, created)
        document_id = created["document"]["DocumentID"]
        with closing(pyodbc.connect(self.fixture_connection)) as db:
            doc = db.cursor().execute("SELECT ClubID,UploadedByUserID,Title,StorageKey,OriginalFileName,FileSize FROM dbo.ClubDocuments WHERE DocumentID=?", document_id).fetchone()
        self.assertIsNotNone(doc)
        self.assertEqual((doc[0], doc[1], doc[2], doc[4], doc[5]), (self.club_a, self.a, prefix + "_DOC", "evidence.pdf", len(raw)))
        storage_key = str(uuid.UUID(str(doc[3])))
        self.assertRegex(storage_key, r"^[0-9a-fA-F-]{36}$")
        verify_private = "import os,sys,json; root=os.path.realpath(os.environ.get('SOCIETAS_DOCUMENT_STORAGE_PATH','')); p=os.path.join(root,sys.argv[1]); alt=os.path.realpath('/app/instance/club_documents/'+sys.argv[1]); print(json.dumps({'privateRoot':root,'privateExists':os.path.isfile(p),'privateKeys':os.listdir(root) if os.path.isdir(root) else [],'instanceExists':os.path.isfile(alt)}))"
        local_document = self._local_document_file(storage_key)
        if local_document:
            root, path = local_document
            alternate = os.path.realpath(os.path.join("/app/instance/club_documents", storage_key))
            volume = json.dumps({"privateRoot": root, "privateExists": os.path.isfile(path),
                                 "privateKeys": os.listdir(root) if os.path.isdir(root) else [],
                                 "instanceExists": os.path.isfile(alternate)})
        else:
            volume = subprocess.run(["docker", "exec", self.web_container, "python", "-c", verify_private, storage_key], check=True, capture_output=True, text=True, timeout=20).stdout.strip()
        evidence = json.loads(volume)
        self.assertTrue(evidence["privateExists"], "private-volume file missing for storage key; observed=" + json.dumps(evidence, ensure_ascii=True))
        code, downloaded, _ = a.request("GET", f"/api/memory/documents/{document_id}/download")
        self.assertEqual(code, 200)
        self.assertEqual(downloaded, raw)
        hold_file = "import os,sys; p='/var/lib/societas/documents/'+sys.argv[1]; os.replace(p,p+'.hold')"
        restore_file = "import os,sys; p='/var/lib/societas/documents/'+sys.argv[1]; os.replace(p+'.hold',p)"
        if local_document:
            os.replace(path, path + ".hold")
        else:
            subprocess.run(["docker", "exec", self.web_container, "python", "-c", hold_file, storage_key], check=True, capture_output=True, timeout=20)
        try:
            missing_code, _, _ = a.request("GET", f"/api/memory/documents/{document_id}/download")
            self.assertEqual(missing_code, 404)
        finally:
            if local_document:
                os.replace(path + ".hold", path)
            else:
                subprocess.run(["docker", "exec", self.web_container, "python", "-c", restore_file, storage_key], check=True, capture_output=True, timeout=20)
        print("PASS A09 private volume upload + authorized byte-identical download")

        forged_pdf = b"not really a pdf"
        bad_boundary = "----A09" + uuid.uuid4().hex
        bad_body = (f"--{bad_boundary}\r\nContent-Disposition: form-data; name=\"clubId\"\r\n\r\n{self.club_a}\r\n--{bad_boundary}\r\nContent-Disposition: form-data; name=\"title\"\r\n\r\n{prefix}_BAD\r\n--{bad_boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"bad.pdf\"\r\nContent-Type: application/pdf\r\n\r\n".encode() + forged_pdf + f"\r\n--{bad_boundary}--\r\n".encode())
        bad_code, _, _ = a.request("POST", "/api/memory/documents", bad_body, {"Content-Type": "multipart/form-data; boundary=" + bad_boundary, "X-CSRF-Token": a.csrf})
        self.assertEqual(bad_code, 400)
        with closing(pyodbc.connect(self.fixture_connection)) as db:
            self.assertEqual(db.cursor().execute("SELECT COUNT(*) FROM dbo.ClubDocuments WHERE Title=?", prefix + "_BAD").fetchone()[0], 0)
        print("PASS A09 invalid upload rejected without metadata")

        decision = self._assert_api(a, "POST", "/api/memory/decisions", 201, {"clubId": self.club_a, "title": prefix + "_DECISION", "detail": "A09 isolated decision", "decisionDate": "2026-11-28", "documentId": document_id})["decision"]
        decision_id = decision["DecisionID"]
        task = self._assert_api(a, "POST", "/api/memory/tasks", 201, {"clubId": self.club_a, "title": prefix + "_TASK_DONE", "description": "transition fixture", "assignedToUserId": self.b, "priority": "Normal"})["task"]
        task_id = task["TaskID"]
        self._assert_api(a, "PATCH", f"/api/memory/tasks/{task_id}", 409, {"status": "Completed"})
        with closing(pyodbc.connect(self.fixture_connection)) as db:
            state = db.cursor().execute("SELECT Status,AssignedToUserID FROM dbo.ClubTasks WHERE TaskID=?", task_id).fetchone()
        self.assertEqual(tuple(state), ("Open", self.b))
        self._assert_api(a, "PATCH", f"/api/memory/tasks/{task_id}", 200, {"status": "InProgress"})
        self._assert_api(a, "PATCH", f"/api/memory/tasks/{task_id}", 200, {"status": "Completed"})
        open_task = self._assert_api(a, "POST", "/api/memory/tasks", 201, {"clubId": self.club_a, "title": prefix + "_TASK_OPEN", "assignedToUserId": self.b})["task"]["TaskID"]
        with closing(pyodbc.connect(self.fixture_connection)) as db:
            c = db.cursor()
            c.execute("SELECT ClubID,RecordedByUserID,RelatedDocumentID FROM dbo.ClubDecisions WHERE DecisionID=?", decision_id)
            self.assertEqual(tuple(c.fetchone()), (self.club_a, self.a, document_id))
            c.execute("SELECT Status,AssignedToUserID FROM dbo.ClubTasks WHERE TaskID=?", task_id)
            self.assertEqual(tuple(c.fetchone()), ("Completed", self.b))
        print("PASS A09 decision, assignment, invalid transition rollback, valid task transitions + SQL parity")

        handover = self._assert_api(a, "POST", "/api/memory/handovers", 201, {"clubId": self.club_a, "outgoingUserId": self.a, "incomingUserId": self.b, "title": prefix + "_HANDOVER", "notes": "isolated"})["handover"]
        handover_id = handover["HandoverID"]
        for kind, record_id in (("Document", document_id), ("Decision", decision_id), ("Task", open_task)):
            self._assert_api(a, "POST", f"/api/memory/handovers/{handover_id}/links", 201, {"kind": kind, "recordId": record_id})
        self._assert_api(a, "POST", f"/api/memory/handovers/{handover_id}/actions", 200, {"action": "start"})
        details = self._assert_api(a, "GET", f"/api/memory/handovers/{handover_id}", 200)
        self.assertEqual((len(details["documents"]), len(details["decisions"]), len(details["tasks"])), (1, 1, 1))
        self._assert_api(a, "POST", f"/api/memory/handovers/{handover_id}/actions", 409, {"action": "complete", "handoverDate": "2026-11-28"})
        self._assert_api(a, "POST", f"/api/memory/handovers/{handover_id}/actions", 200, {"action": "confirm"})
        self._assert_api(a, "POST", f"/api/memory/handovers/{handover_id}/actions", 200, {"action": "confirm"})
        with closing(pyodbc.connect(self.fixture_connection)) as db:
            sig = db.cursor().execute("SELECT Status,OutgoingConfirmedAt,IncomingConfirmedAt FROM dbo.ManagementHandovers WHERE HandoverID=?", handover_id).fetchone()
        self.assertEqual(sig[0], "InProgress")
        self.assertIsNotNone(sig[1]); self.assertIsNone(sig[2])
        self._assert_api(outsider, "POST", f"/api/memory/handovers/{handover_id}/actions", 403, {"action": "confirm"})
        self._assert_api(outsider, "POST", f"/api/memory/handovers/{handover_id}/actions", 403, {"action": "complete", "handoverDate": "2026-11-28"})
        self._assert_api(b, "POST", f"/api/memory/handovers/{handover_id}/actions", 200, {"action": "confirm"})
        completed = self._assert_api(a, "POST", f"/api/memory/handovers/{handover_id}/actions", 200, {"action": "complete", "handoverDate": "2026-11-28"})
        self.assertEqual(completed["handover"]["Status"], "Completed")
        with closing(pyodbc.connect(self.fixture_connection)) as db:
            final = db.cursor().execute("SELECT Status,OutgoingConfirmedAt,IncomingConfirmedAt,HandoverDate FROM dbo.ManagementHandovers WHERE HandoverID=?", handover_id).fetchone()
        self.assertEqual(final[0], "Completed"); self.assertIsNotNone(final[1]); self.assertIsNotNone(final[2]); self.assertEqual(str(final[3]), "2026-11-28")
        with closing(pyodbc.connect(self.fixture_connection)) as db:
            c=db.cursor()
            c.execute("SELECT MembershipType FROM dbo.ClubMemberships WHERE ClubID=? AND UserID=? AND IsActive=1", self.club_a, self.a)
            self.assertEqual(c.fetchone()[0], "Member")
            c.execute("SELECT MembershipType FROM dbo.ClubMemberships WHERE ClubID=? AND UserID=? AND IsActive=1", self.club_a, self.b)
            self.assertEqual(c.fetchone()[0], "Representative")
            c.execute("SELECT COUNT(*) FROM dbo.ClubMemberships WHERE ClubID=? AND IsActive=1 AND MembershipType=N'Representative'", self.club_a)
            self.assertEqual(c.fetchone()[0], 1)
        print("PASS A09 two separately authenticated representatives; missing/outsider confirmation rejected; both-signature completion")

        for kind in ("documents", "decisions", "tasks", "handovers"):
            self._assert_api(outsider, "GET", f"/api/memory/{kind}?clubId={self.club_a}", 403)
            own = self._assert_api(outsider, "GET", f"/api/memory/{kind}?clubId={self.club_b}", 200)
            self.assertEqual(own["items"], [])
        self._assert_api(outsider, "PATCH", f"/api/memory/documents/{document_id}", 403, {"archive": True})
        code, denied_file, _ = outsider.request("GET", f"/api/memory/documents/{document_id}/download")
        self.assertEqual(code, 404)
        self.assertNotEqual(denied_file, raw)
        unknown_code, _, _ = a.request("GET", "/api/memory/documents/2147483647/download")
        self.assertEqual(unknown_code, 404)
        self._assert_api(outsider, "GET", f"/api/memory/handovers/{handover_id}", 404)
        traversal, _, _ = a.request("GET", f"/api/memory/documents/%2e%2e%2f{storage_key}/download")
        self.assertIn(traversal, {400, 404})
        anonymous = HttpSession(self.base)
        code, _, _ = anonymous.request("GET", f"/api/memory/documents/{document_id}/download")
        self.assertEqual(code, 401)
        print("PASS A09 cross-club list/mutation/download, anonymous, missing file, unknown reference and traversal rejection")

if __name__ == "__main__":
    unittest.main()

import hashlib
import hmac
import os
import tempfile
import unittest
import uuid
from datetime import datetime, timezone
from unittest.mock import Mock

from app import create_app
from app.audit import _FailureAuditLimiter, create_signed_context
from app.authorization import CLUB_REPRESENTATIVE, COORDINATOR


class AuditContextTests(unittest.TestCase):
    def test_context_signature_uses_server_secret_and_canonical_fields(self):
        correlation = str(uuid.UUID("019f4e65-134b-7654-9876-123456789abc"))
        nonce = str(uuid.UUID("019f4e65-134b-7654-9876-abcdefabcdef"))
        secret = "test-secret-that-is-at-least-32-bytes-long"
        result = create_signed_context(42, correlation, secret, nonce=nonce)
        key = hmac.new(secret.encode(), b"societas-audit-context-v1", hashlib.sha256).digest()
        message = f"USER|42|{correlation.upper()}|{nonce.upper()}".encode("utf-16le")
        self.assertEqual(result, ("USER", 42, correlation.upper(), nonce.upper(), hmac.new(key, message, hashlib.sha256).digest()))

    def test_actor_shape_is_validated_before_signing(self):
        with self.assertRaises(ValueError):
            create_signed_context(0, uuid.uuid4(), "test-secret-that-is-at-least-32-bytes-long")
        with self.assertRaises(ValueError):
            create_signed_context(42, uuid.uuid4(), "test-secret-that-is-at-least-32-bytes-long", actor_kind="ANONYMOUS")
        with self.assertRaises(ValueError):
            create_signed_context(42, uuid.uuid4(), "test-secret-that-is-at-least-32-bytes-long", actor_kind="DATABASE")

    def test_failure_limiter_bounds_repeated_auth_audit_writes(self):
        limiter = _FailureAuditLimiter(limit=2, window_seconds=60)
        now = datetime(2026, 11, 29, tzinfo=timezone.utc)
        self.assertTrue(limiter.allow("test-client", now))
        self.assertTrue(limiter.allow("test-client", now))
        self.assertFalse(limiter.allow("test-client", now))
        self.assertTrue(limiter.allow("other-client", now))
        self.assertTrue(limiter.allow("test-client", datetime(2026, 11, 29, 0, 2, tzinfo=timezone.utc)))


class AuditHttpHookTests(unittest.TestCase):
    def test_rejected_critical_request_is_logged_without_client_actor_or_payload(self):
        audit = Mock()
        app = create_app({"TESTING": True, "SECRET_KEY": "unit-test-secret-that-is-at-least-32-bytes-long", "AUDIT_REPOSITORY": audit})
        client = app.test_client()
        response = client.post("/api/finance/budgets", json={"actor_id": 999, "budgetAmount": "sensitive"})
        self.assertEqual(response.status_code, 401)
        audit.record.assert_called_once_with("FINANCE", "ACCESS_DENIED", "ClubBudgets", None, "DENIED", "HTTP_401")
        self.assertTrue(response.headers.get("X-Correlation-ID"))

    def test_authenticated_login_is_audited_before_session_is_issued(self):
        auth = Mock()
        auth.authenticate.return_value = 42
        audit = Mock()
        app = create_app({"TESTING": True, "SECRET_KEY": "unit-test-secret-that-is-at-least-32-bytes-long", "AUTH_REPOSITORY": auth,
                          "AUDIT_REPOSITORY": audit})
        client = app.test_client()
        page = client.get("/login")
        import re
        #csrf = re.search(rb'name="csrf_token"value="([^"]+)', page.data).group(1).decode()
        csrf = re.search(
            rb'name="csrf_token"\s+value="([^"]+)',
            page.data
        ).group(1).decode()
        response = client.post("/login", data={"email": "user@example.invalid", "password": "never-log-this",
                                                 "csrf_token": csrf, "actor_id": 999})
        self.assertEqual(response.status_code, 302)
        audit.record.assert_called_once_with("AUTH", "LOGIN_SUCCEEDED", "AUTHENTICATION", None, "SUCCESS", None)
        with client.session_transaction() as session:
            self.assertEqual(session["user_id"], 42)

    def test_failed_login_is_rate_limited_for_audit_only(self):
        auth = Mock()
        auth.authenticate.return_value = None
        audit = Mock()
        app = create_app({"TESTING": True, "SECRET_KEY": "unit-test-secret-that-is-at-least-32-bytes-long", "AUTH_REPOSITORY": auth,
                          "AUDIT_REPOSITORY": audit})
        client = app.test_client()
        for _ in range(11):
            page = client.get("/login")
            import re
            csrf = re.search(rb'name="csrf_token"\s+value="([^"]+)', page.data).group(1).decode()
            response = client.post("/login", data={"email": "user@example.invalid", "password": "bad",
                                                     "csrf_token": csrf})
            self.assertEqual(response.status_code, 401)
        self.assertEqual(audit.record.call_count, 10)

    def test_corporate_memory_download_audits_success_once(self):
        audit = Mock()
        memory_repo = Mock()
        key = str(uuid.uuid4())
        with tempfile.TemporaryDirectory() as storage:
            with open(os.path.join(storage, key), "wb") as handle:
                handle.write(b"%PDF-1.7\nok")
            memory_repo.download.return_value = {
                "StorageKey": key,
                "MediaType": "application/pdf",
                "OriginalFileName": "minutes.pdf",
            }
            app = create_app({
                "TESTING": True,
                "SECRET_KEY": "unit-test-secret-that-is-at-least-32-bytes-long",
                "AUDIT_REPOSITORY": audit,
                "CORPORATE_MEMORY_REPOSITORY": memory_repo,
                "DOCUMENT_STORAGE_PATH": storage,
                "AUTHORIZATION_ROLE_PROVIDER": lambda _actor: [CLUB_REPRESENTATIVE],
            })
            client = app.test_client()
            with client.session_transaction() as session:
                session["user_id"] = 17
                session["csrf_token"] = "csrf-test"
            response = client.get("/api/memory/documents/5/download")
            response.close()
        self.assertEqual(response.status_code, 200)
        audit.record.assert_called_once_with("A09", "ACCESS_GRANTED", "ClubDocuments", "5", "SUCCESS", None)

    def test_corporate_memory_role_denial_does_not_duplicate_audit(self):
        audit = Mock()
        memory_repo = Mock()
        app = create_app({
            "TESTING": True,
            "SECRET_KEY": "unit-test-secret-that-is-at-least-32-bytes-long",
            "AUDIT_REPOSITORY": audit,
            "CORPORATE_MEMORY_REPOSITORY": memory_repo,
            "AUTHORIZATION_ROLE_PROVIDER": lambda _actor: [COORDINATOR],
        })
        client = app.test_client()
        with client.session_transaction() as session:
            session["user_id"] = 17
            session["csrf_token"] = "csrf-test"
        response = client.post(
            "/api/memory/tasks",
            json={"clubId": 1, "title": "Denied"},
            headers={"X-CSRF-Token": "csrf-test"},
        )
        self.assertEqual(response.status_code, 403)
        memory_repo.create_task.assert_not_called()
        audit.record.assert_called_once_with("AUTHORIZATION", "ACCESS_DENIED", "AUTHORIZATION", None, "DENIED", "ROLE_REQUIRED")

    def test_corporate_memory_csrf_rejection_audits_a09_request_rejected_once(self):
        audit = Mock()
        memory_repo = Mock()
        app = create_app({
            "TESTING": True,
            "SECRET_KEY": "unit-test-secret-that-is-at-least-32-bytes-long",
            "AUDIT_REPOSITORY": audit,
            "CORPORATE_MEMORY_REPOSITORY": memory_repo,
            "AUTHORIZATION_ROLE_PROVIDER": lambda _actor: [CLUB_REPRESENTATIVE],
        })
        client = app.test_client()
        with client.session_transaction() as session:
            session["user_id"] = 17
            session["csrf_token"] = "csrf-test"
        response = client.post("/api/memory/tasks", json={"clubId": 1, "title": "NoCsrf"})
        self.assertEqual(response.status_code, 400)
        memory_repo.create_task.assert_not_called()
        audit.record.assert_called_once_with("A09", "REQUEST_REJECTED", "ClubTasks", None, "REJECTED", "HTTP_400")


if __name__ == "__main__":
    unittest.main()

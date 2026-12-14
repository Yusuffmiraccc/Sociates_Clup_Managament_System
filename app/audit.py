"""Central audit vocabulary, signed SQL session context and rejected-request logging."""

from collections import OrderedDict, deque
from datetime import datetime, timedelta, timezone
import hashlib
import hmac
import os
import threading
import uuid

from flask import current_app, g, has_request_context, request, session

from app.repositories.audit import AuditRepository


_DERIVATION_LABEL = b"societas-audit-context-v1"
_MODULES = {"AUTH", "AUTHORIZATION", "EVENTS", "RESOURCES", "PARTICIPANTS", "FINANCE", "A08", "A09"}
_ACTIONS = {
    "CREATED", "UPDATED", "STATUS_CHANGED", "DELETED", "ACCESS_GRANTED", "LOGIN_SUCCEEDED", "LOGIN_FAILED",
    "LOGOUT", "ACCESS_DENIED", "REQUEST_REJECTED", "REQUEST_ERROR",
}
_OUTCOMES = {"SUCCESS", "DENIED", "REJECTED", "ERROR"}

# Only mutation/security endpoints are mapped. Payload values and SQL exception text are
# intentionally excluded; route parameters are limited to the affected numeric identity.
_ENDPOINTS = {
    "auth.login_post": ("AUTH", "AUTHENTICATION", "AUTHENTICATION", "LOGIN_SUCCEEDED"),
    "auth.logout": ("AUTH", "LOGOUT", "AUTHENTICATION", "LOGOUT"),
    "participants.register_participant": ("PARTICIPANTS", "EventParticipants", "EventParticipants", None),
    "participants.update_my_status": ("PARTICIPANTS", "EventParticipants", "EventParticipants", None),
    "finance.save_budget": ("FINANCE", "ClubBudgets", "ClubBudgets", None),
    "finance.create_expense": ("FINANCE", "ExpenseRequests", "ExpenseRequests", None),
    "finance.submit_expense": ("FINANCE", "ExpenseRequests", "ExpenseRequests", None),
    "finance.approve_expense": ("FINANCE", "ExpenseRequests", "ExpenseRequests", None),
    "finance.reject_expense": ("FINANCE", "ExpenseRequests", "ExpenseRequests", None),
    "finance.create_payment": ("FINANCE", "Payments", "Payments", None),
    "collaborations.create_collaboration": ("A08", "Collaborations", "Collaborations", None),
    "collaborations.invite": ("A08", "CollaborationClubs", "CollaborationClubs", None),
    "collaborations.respond": ("A08", "CollaborationClubs", "CollaborationClubs", None),
    "collaborations.set_status": ("A08", "Collaborations", "Collaborations", None),
    "collaborations.create_task": ("A08", "CollaborationTasks", "CollaborationTasks", None),
    "collaborations.update_task": ("A08", "CollaborationTasks", "CollaborationTasks", None),
    "corporate_memory.create_document": ("A09", "ClubDocuments", "ClubDocuments", None),
    "corporate_memory.download_document": ("A09", "ClubDocuments", "ClubDocuments", "ACCESS_GRANTED"),
    "corporate_memory.update_document": ("A09", "ClubDocuments", "ClubDocuments", None),
    "corporate_memory.create_decision": ("A09", "ClubDecisions", "ClubDecisions", None),
    "corporate_memory.update_decision": ("A09", "ClubDecisions", "ClubDecisions", None),
    "corporate_memory.create_task": ("A09", "ClubTasks", "ClubTasks", None),
    "corporate_memory.update_task": ("A09", "ClubTasks", "ClubTasks", None),
    "corporate_memory.create_handover": ("A09", "ManagementHandovers", "ManagementHandovers", None),
    "corporate_memory.link_handover": ("A09", "ManagementHandovers", "ManagementHandovers", None),
    "corporate_memory.handover_action": ("A09", "ManagementHandovers", "ManagementHandovers", None),
}


def create_signed_context(actor_user_id, correlation_id, secret_key, *, actor_kind=None, nonce=None):
    """Return the immutable SQL context values authenticated by the Flask secret."""
    if actor_kind is None:
        actor_kind = "USER" if actor_user_id is not None else "ANONYMOUS"
    if actor_kind not in {"USER", "ANONYMOUS", "SYSTEM"}:
        raise ValueError("Unsupported audit actor kind")
    if actor_kind == "USER":
        if isinstance(actor_user_id, bool) or not isinstance(actor_user_id, int) or actor_user_id <= 0:
            raise ValueError("A user audit actor must be a positive integer")
    elif actor_user_id is not None:
        raise ValueError("Only USER audit actors can have a user ID")
    correlation_id = str(uuid.UUID(str(correlation_id))).upper()
    nonce = str(uuid.UUID(str(nonce or uuid.uuid4()))).upper()
    if not secret_key:
        raise RuntimeError("SOCIETAS_SECRET_KEY is required to sign database audit context")
    root_key = _secret_bytes(secret_key)
    if len(root_key) < 32:
        raise RuntimeError("SOCIETAS_SECRET_KEY must contain at least 32 bytes for audit assertions")
    derived_key = hmac.new(root_key, _DERIVATION_LABEL, hashlib.sha256).digest()
    canonical = f"{actor_kind}|{actor_user_id or ''}|{correlation_id}|{nonce}".encode("utf-16le")
    signature = hmac.new(derived_key, canonical, hashlib.sha256).digest()
    return actor_kind, actor_user_id, correlation_id, nonce, signature


def _secret_bytes(value):
    return value.encode("utf-8") if isinstance(value, str) else bytes(value)


def current_actor_context():
    if has_request_context():
        actor_id = session.get("user_id")
        if isinstance(actor_id, int) and not isinstance(actor_id, bool) and actor_id > 0:
            kind = "USER"
        else:
            actor_id, kind = None, "ANONYMOUS"
        correlation_id = str(getattr(g, "audit_correlation_id", uuid.uuid4()))
    else:
        actor_id, kind, correlation_id = None, "SYSTEM", str(uuid.uuid4())
    secret = current_app.secret_key if has_request_context() else os.environ.get("SOCIETAS_SECRET_KEY")
    return create_signed_context(actor_id, correlation_id, secret, actor_kind=kind)


def install_audit_hooks(app):
    """Set request IDs and audit mapped rejected requests without recording payloads."""
    app.extensions["audit_failure_limiter"] = _FailureAuditLimiter()

    @app.before_request
    def _set_audit_request_context():
        g.audit_correlation_id = str(uuid.uuid4())

    @app.after_request
    def _audit_response(response):
        correlation_id = getattr(g, "audit_correlation_id", None)
        if correlation_id:
            response.headers["X-Correlation-ID"] = correlation_id
        endpoint = request.endpoint
        spec = _ENDPOINTS.get(endpoint)
        if not spec or getattr(g, "skip_audit_response", False):
            return response
        module, entity_type, default_entity, success_action = spec
        is_success_download = endpoint == "corporate_memory.download_document" and response.status_code < 400
        if response.status_code < 400 and not is_success_download:
            return response
        if endpoint == "auth.login_post" and response.status_code == 401:
            limiter = current_app.extensions["audit_failure_limiter"]
            if not limiter.allow(request.remote_addr or "unknown"):
                return response
        if endpoint == "auth.login_post" and response.status_code == 401:
            action, outcome, error_code = "LOGIN_FAILED", "DENIED", "AUTH_INVALID"
        elif is_success_download:
            action, outcome, error_code = success_action, "SUCCESS", None
        elif response.status_code >= 500:
            action, outcome, error_code = "REQUEST_ERROR", "ERROR", f"HTTP_{response.status_code}"
        elif response.status_code in (401, 403):
            action, outcome, error_code = "ACCESS_DENIED", "DENIED", f"HTTP_{response.status_code}"
        else:
            action, outcome, error_code = "REQUEST_REJECTED", "REJECTED", f"HTTP_{response.status_code}"
        entity_id = _entity_id(default_entity)
        try:
            record_event(module, action, entity_type=entity_type, entity_id=entity_id,
                         outcome=outcome, error_code=error_code)
        except Exception:
            # Preserve the original denial/error response. Triggered successful writes fail closed
            # in SQL; this independent rejection record failure is always visible in server logs.
            current_app.logger.exception("Audit rejection record failed; original HTTP result preserved")
            if is_success_download:
                response.close()
                from flask import jsonify
                return jsonify(error="Denetim kaydı doğrulanamadığı için indirme tamamlanamadı."), 503
        return response


def _entity_id(entity_type):
    args = getattr(request, "view_args", None) or {}
    candidates = {
        "EventParticipants": ("event_id",), "ClubBudgets": (), "ExpenseRequests": ("expense_id",),
        "Payments": (), "Collaborations": ("collaboration_id",), "CollaborationClubs": ("collaboration_id", "club_id"),
        "CollaborationTasks": ("task_id",), "ClubDocuments": ("document_id",), "ClubDecisions": ("decision_id",),
        "ClubTasks": ("task_id",), "ManagementHandovers": ("handover_id",),
    }
    values = [str(args[name]) for name in candidates.get(entity_type, ()) if name in args]
    return "|".join(values)[:100] or None


def record_event(module, action, *, entity_type=None, entity_id=None, outcome="SUCCESS", error_code=None):
    if module not in _MODULES or action not in _ACTIONS or outcome not in _OUTCOMES:
        raise ValueError("Unregistered audit event")
    repository = current_app.config.get("AUDIT_REPOSITORY")
    if repository is None:
        if current_app.testing:
            return None
        repository = AuditRepository()
    return repository.record(module, action, entity_type, entity_id, outcome, error_code)


class _FailureAuditLimiter:
    """Bound repeated failed-login audit writes per process without persisting IP addresses."""
    def __init__(self, limit=10, window_seconds=300, max_clients=2048):
        self.limit = limit
        self.window = timedelta(seconds=window_seconds)
        self.max_clients = max_clients
        self.clients = OrderedDict()
        self.lock = threading.Lock()

    def allow(self, client_key, now=None):
        now = now or datetime.now(timezone.utc)
        with self.lock:
            attempts = self.clients.pop(client_key, deque())
            cutoff = now - self.window
            while attempts and attempts[0] <= cutoff:
                attempts.popleft()
            allowed = len(attempts) < self.limit
            if allowed:
                attempts.append(now)
            self.clients[client_key] = attempts
            while len(self.clients) > self.max_clients:
                self.clients.popitem(last=False)
            return allowed

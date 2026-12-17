"""Current-role authorization, backed by SQL Server's signed actor context."""

from flask import current_app, g, jsonify, redirect, request, session, url_for
import pyodbc

from app.repositories.auth import AuthRepository

COORDINATOR = "Student Affairs Coordinator"
CLUB_REPRESENTATIVE = "Club Representative"
FINANCIAL_OFFICER = "Financial Officer"
KNOWN_ROLES = frozenset({COORDINATOR, CLUB_REPRESENTATIVE, FINANCIAL_OFFICER})

_PROTECTED_PREFIXES = (
    "core.", "participants.", "finance.", "collaborations.",
    "corporate_memory.", "reporting.",
)
_PROTECTED_PAGES = {
    "reports_page", "my_club_page",
    "participant_page", "finance_page", "collaboration_page", "corporate_memory_page",
    "definitions_page", "events_page", "allocations_page",
}

# SQL procedures remain authoritative for record and club scope. These route rules
# prevent roles from reaching workflows outside their documented responsibilities.
_ROLE_POLICIES = {
    "reports_page": {COORDINATOR, FINANCIAL_OFFICER},
    "my_club_page": {CLUB_REPRESENTATIVE},
    "core.create_club": {COORDINATOR},
    "core.update_club": {COORDINATOR},
    "core.save_membership": {COORDINATOR},
    "core.create_event_type": {COORDINATOR},
    "core.update_event_type": {COORDINATOR},
    "core.review_event": {COORDINATOR},
    "core.save_hall": {COORDINATOR},
    "core.save_equipment": {COORDINATOR},
    "core.create_event": {CLUB_REPRESENTATIVE},
    "core.update_event": {CLUB_REPRESENTATIVE},
    "core.submit_event": {CLUB_REPRESENTATIVE},
    "core.cancel_event": {COORDINATOR, CLUB_REPRESENTATIVE},
    "core.delete_cancelled_event": {COORDINATOR, CLUB_REPRESENTATIVE},
    "core.allocate_hall": {COORDINATOR},
    "core.release_hall": {COORDINATOR},
    "core.allocate_equipment": {COORDINATOR},
    "core.release_equipment": {COORDINATOR},
    "core.list_clubs": {COORDINATOR, CLUB_REPRESENTATIVE},
    "core.list_members": {COORDINATOR, CLUB_REPRESENTATIVE},
    "core.list_event_types": {COORDINATOR, CLUB_REPRESENTATIVE},
    "core.list_events": {COORDINATOR, CLUB_REPRESENTATIVE},
    "core.list_dashboard_events": {CLUB_REPRESENTATIVE},
    "core.list_halls": {COORDINATOR},
    "core.list_equipment": {COORDINATOR},
    # Representatives may read only their club-scoped allocations on My Club;
    # allocation management remains coordinator-only.
    "core.list_allocations": {COORDINATOR, CLUB_REPRESENTATIVE},
    "core.list_equipment_allocations": {COORDINATOR, CLUB_REPRESENTATIVE},
    "finance.list_budget_clubs": {FINANCIAL_OFFICER},
    "finance.list_expense_events": {CLUB_REPRESENTATIVE},
    "finance.save_budget": {FINANCIAL_OFFICER},
    "finance.approve_expense": {FINANCIAL_OFFICER},
    "finance.reject_expense": {FINANCIAL_OFFICER},
    "finance.create_payment": {FINANCIAL_OFFICER},
    "finance.create_expense": {CLUB_REPRESENTATIVE},
    "finance.submit_expense": {CLUB_REPRESENTATIVE},
    "finance.list_budgets": {CLUB_REPRESENTATIVE, FINANCIAL_OFFICER},
    "finance.list_expenses": {CLUB_REPRESENTATIVE, FINANCIAL_OFFICER},
    "finance.list_payments": {FINANCIAL_OFFICER},
    "participants.list_participants": {COORDINATOR, CLUB_REPRESENTATIVE},
    "participants.register_participant": {COORDINATOR, CLUB_REPRESENTATIVE},
    "participants.update_my_status": {COORDINATOR, CLUB_REPRESENTATIVE},
    "reporting.get_report": {COORDINATOR, FINANCIAL_OFFICER},
    "collaborations.list_collaborations": {CLUB_REPRESENTATIVE},
    "collaborations.active_clubs": {CLUB_REPRESENTATIVE},
    "collaborations.invitations": {CLUB_REPRESENTATIVE},
    "collaborations.create_collaboration": {CLUB_REPRESENTATIVE},
    "collaborations.detail": {CLUB_REPRESENTATIVE},
    "collaborations.invite": {CLUB_REPRESENTATIVE},
    "collaborations.set_status": {CLUB_REPRESENTATIVE},
    "collaborations.respond": {CLUB_REPRESENTATIVE},
    "collaborations.create_task": {CLUB_REPRESENTATIVE},
    "collaborations.update_task": {CLUB_REPRESENTATIVE},
    "corporate_memory.listing": {CLUB_REPRESENTATIVE},
    "corporate_memory.create_document": {CLUB_REPRESENTATIVE},
    "corporate_memory.download_document": {CLUB_REPRESENTATIVE},
    "corporate_memory.update_document": {CLUB_REPRESENTATIVE},
    "corporate_memory.create_decision": {CLUB_REPRESENTATIVE},
    "corporate_memory.update_decision": {CLUB_REPRESENTATIVE},
    "corporate_memory.create_task": {CLUB_REPRESENTATIVE},
    "corporate_memory.update_task": {CLUB_REPRESENTATIVE},
    "corporate_memory.create_handover": {CLUB_REPRESENTATIVE},
    "corporate_memory.link_handover": {CLUB_REPRESENTATIVE},
    "corporate_memory.handover_action": {CLUB_REPRESENTATIVE},
    "corporate_memory.handover_detail": {CLUB_REPRESENTATIVE},
    "participant_page": {COORDINATOR, CLUB_REPRESENTATIVE},
    "finance_page": {CLUB_REPRESENTATIVE, FINANCIAL_OFFICER},
    "collaboration_page": {CLUB_REPRESENTATIVE},
    "corporate_memory_page": {CLUB_REPRESENTATIVE},
    "definitions_page": {COORDINATOR},
    "events_page": {COORDINATOR, CLUB_REPRESENTATIVE},
    "allocations_page": {COORDINATOR},
    "core.get_my_club": {CLUB_REPRESENTATIVE}

}


def _protected_endpoint(endpoint):
    return endpoint in _PROTECTED_PAGES or bool(endpoint and endpoint.startswith(_PROTECTED_PREFIXES))


def load_current_roles(*, force=False):
    """Return DB-current roles; the test provider never participates in production."""
    if not force and hasattr(g, "authorization_roles"):
        return g.authorization_roles

    if current_app.testing:
        provider = current_app.config.get("AUTHORIZATION_ROLE_PROVIDER")
        if provider is not None:
            values = provider(session.get("user_id"))
        else:
            # Existing isolated API tests predate RBAC. Dedicated authorization tests
            # supply a restrictive provider; this compatibility fallback is test-only.
            values = session.get("roles", tuple(KNOWN_ROLES))
    else:
        values = AuthRepository().current_roles()

    roles = sorted({role for role in values if isinstance(role, str) and role in KNOWN_ROLES})
    g.authorization_roles = roles
    return roles


def _failure(message, status):
    if request.path.startswith("/api/"):
        return jsonify(error=message), status
    if status == 401:
        return redirect(url_for("auth.login", next=request.full_path))
    return message, status


def _audit_denial():
    # This request already writes the authorization event directly; prevent the
    # generic rejection hook from duplicating it for mapped mutation endpoints.
    g.skip_audit_response = True
    try:
        from app.audit import record_event
        record_event("AUTHORIZATION", "ACCESS_DENIED", entity_type="AUTHORIZATION",
                     outcome="DENIED", error_code="ROLE_REQUIRED")
    except Exception:
        current_app.logger.exception("Authorization denial audit record failed")


def install_authorization(app):
    @app.before_request
    def authorize_route():
        endpoint = request.endpoint
        if not _protected_endpoint(endpoint):
            return None
        actor = session.get("user_id")
        if not isinstance(actor, int) or isinstance(actor, bool) or actor < 1:
            return _failure("Bu işlem için oturum açmalısınız.", 401)
        try:
            roles = load_current_roles()
        except Exception:
            current_app.logger.exception("Current role lookup failed")
            return _failure("Yetki bilgisi şu anda doğrulanamıyor.", 503)
        if not roles:
            _audit_denial()
            return _failure("Bu hesap için etkin bir uygulama rolü tanımlı değil.", 403)
        allowed = _ROLE_POLICIES.get(endpoint)
        if allowed is None or not allowed.intersection(roles):
            if allowed is None:
                current_app.logger.error("Protected endpoint has no role policy: %s", endpoint)
            _audit_denial()
            return _failure("Bu işlem için gerekli rolünüz yok.", 403)
        return None

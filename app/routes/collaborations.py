"""Authenticated HTTP API for inter-club collaborations (Stage 08)."""

from datetime import date
import re

from flask import Blueprint, current_app, jsonify, request, session
import pyodbc

from app.repositories.collaborations import CollaborationRepository

collaborations = Blueprint("collaborations", __name__, url_prefix="/api/collaborations")
_BUSINESS_ERROR = re.compile(r"\[SQL Server\](.*?)\((52\d{3})\)", re.IGNORECASE | re.DOTALL)
_TASK_STATES = {"Open", "InProgress", "Blocked", "Completed"}


def _repo():
    return current_app.config.get("COLLABORATION_REPOSITORY") or CollaborationRepository()


def _actor():
    value = session.get("user_id")
    return value if isinstance(value, int) and not isinstance(value, bool) and value > 0 else None


def _id(value):
    try:
        parsed = int(value)
        return parsed if parsed > 0 and str(parsed) == str(value).strip() else None
    except (TypeError, ValueError):
        return None


def _record(row):
    return {key: value.isoformat() if hasattr(value, "isoformat") else value for key, value in row.items()}


def _error(error):
    match = _BUSINESS_ERROR.search(" ".join(str(arg) for arg in error.args))
    if match:
        code = int(match.group(2))
        status = 403 if code in {52802, 52804, 52808, 52811, 52823} else 404 if code in {52803, 52805, 52813, 52822} else 409 if code in {52806, 52809, 52814, 52820, 52824, 52825, 52826} else 400
        return jsonify(error=match.group(1).strip()), status
    current_app.logger.exception("Collaboration database operation failed")
    return jsonify(error="İş birliği işlemi şu anda tamamlanamıyor."), 503


def _authenticated():
    actor = _actor()
    return (actor, None) if actor else (None, (jsonify(error="Bu işlem için oturum açmalısınız."), 401))


@collaborations.get("")
def list_collaborations():
    actor, failure = _authenticated()
    if failure:
        return failure
    try:
        return jsonify(collaborations=[_record(row) for row in _repo().list(actor)])
    except pyodbc.Error as error:
        return _error(error)


@collaborations.get("/clubs")
def active_clubs():
    actor, failure = _authenticated()
    if failure:
        return failure
    try:
        return jsonify(clubs=[_record(row) for row in _repo().active_clubs(actor)])
    except pyodbc.Error as error:
        return _error(error)


@collaborations.get("/invitations")
def invitations():
    actor, failure = _authenticated()
    if failure:
        return failure
    try:
        return jsonify(invitations=[_record(row) for row in _repo().invitations(actor)])
    except pyodbc.Error as error:
        return _error(error)


@collaborations.post("")
def create_collaboration():
    actor, failure = _authenticated()
    if failure:
        return failure
    body = request.get_json(silent=True)
    if not isinstance(body, dict):
        return jsonify(error="JSON istek gövdesi gerekli."), 400
    title, description = body.get("title"), body.get("description")
    club_id, event_id = _id(body.get("createdByClubId")), body.get("relatedEventId")
    event_id = _id(event_id) if event_id not in (None, "") else None
    if not isinstance(title, str) or not title.strip() or len(title.strip()) > 160:
        return jsonify(error="Başlık 1–160 karakter olmalıdır."), 400
    if description is not None and (not isinstance(description, str) or len(description) > 2000):
        return jsonify(error="Açıklama en fazla 2000 karakter olmalıdır."), 400
    if club_id is None or body.get("relatedEventId") not in (None, "") and event_id is None:
        return jsonify(error="Geçerli başlangıç kulübü ve isteğe bağlı etkinlik numarası gereklidir."), 400
    try:
        row = _repo().create(title.strip(), description, club_id, actor, event_id)
        return jsonify(collaboration=_record(row)), 201
    except pyodbc.Error as error:
        return _error(error)


@collaborations.get("/<collaboration_id>")
def detail(collaboration_id):
    actor, failure = _authenticated()
    if failure:
        return failure
    collaboration_id = _id(collaboration_id)
    if collaboration_id is None:
        return jsonify(error="Geçerli iş birliği numarası gereklidir."), 400
    try:
        row = _repo().detail(collaboration_id, actor)
        if not row:
            return jsonify(error="İş birliği bulunamadı veya erişim izniniz yok."), 404
        return jsonify(collaboration=_record(row), clubs=[_record(item) for item in _repo().clubs(collaboration_id, actor)], tasks=[_record(item) for item in _repo().tasks(collaboration_id, actor)])
    except pyodbc.Error as error:
        return _error(error)


@collaborations.post("/<collaboration_id>/invites")
def invite(collaboration_id):
    actor, failure = _authenticated()
    if failure:
        return failure
    collaboration_id = _id(collaboration_id)
    body = request.get_json(silent=True)
    club_id = _id(body.get("clubId")) if isinstance(body, dict) else None
    responsibility = body.get("responsibility") if isinstance(body, dict) else None
    if collaboration_id is None or club_id is None or responsibility is not None and (not isinstance(responsibility, str) or len(responsibility) > 500):
        return jsonify(error="Geçerli iş birliği, kulüp ve en fazla 500 karakterlik sorumluluk gereklidir."), 400
    try:
        return jsonify(invitation=_record(_repo().invite(collaboration_id, club_id, actor, responsibility))), 201
    except pyodbc.Error as error:
        return _error(error)


@collaborations.patch("/<collaboration_id>/status")
def set_status(collaboration_id):
    actor, failure = _authenticated()
    if failure:
        return failure
    collaboration_id = _id(collaboration_id)
    body = request.get_json(silent=True)
    status = body.get("status") if isinstance(body, dict) else None
    if collaboration_id is None or status not in {"Completed", "Cancelled"}:
        return jsonify(error="İş birliği yalnızca Completed veya Cancelled durumuna geçirilebilir."), 400
    try:
        return jsonify(collaboration=_record(_repo().set_status(collaboration_id, status, actor)))
    except pyodbc.Error as error:
        return _error(error)


@collaborations.post("/<collaboration_id>/invitations/<club_id>/respond")
def respond(collaboration_id, club_id):
    actor, failure = _authenticated()
    if failure:
        return failure
    collaboration_id, club_id = _id(collaboration_id), _id(club_id)
    body = request.get_json(silent=True)
    decision, note = (body.get("decision"), body.get("note")) if isinstance(body, dict) else (None, None)
    if collaboration_id is None or club_id is None or decision not in {"Accepted", "Rejected"} or note is not None and (not isinstance(note, str) or len(note) > 500):
        return jsonify(error="Geçerli kulüp, Accepted/Rejected kararı ve en fazla 500 karakterlik not gereklidir."), 400
    try:
        return jsonify(invitation=_record(_repo().respond(collaboration_id, club_id, actor, decision, note)))
    except pyodbc.Error as error:
        return _error(error)


@collaborations.post("/<collaboration_id>/tasks")
def create_task(collaboration_id):
    actor, failure = _authenticated()
    if failure:
        return failure
    collaboration_id = _id(collaboration_id)
    body = request.get_json(silent=True)
    if not isinstance(body, dict):
        return jsonify(error="JSON istek gövdesi gerekli."), 400
    club_id, title = _id(body.get("assignedClubId")), body.get("title")
    description, due_raw = body.get("description"), body.get("dueDate")
    try:
        due_date = date.fromisoformat(due_raw) if due_raw else None
        if due_raw and due_date.isoformat() != due_raw:
            raise ValueError
    except (TypeError, ValueError):
        due_date = "invalid"
    if collaboration_id is None or club_id is None or not isinstance(title, str) or not title.strip() or len(title.strip()) > 160 or description is not None and (not isinstance(description, str) or len(description) > 2000) or due_date == "invalid":
        return jsonify(error="Başlık, atanmış kulüp ve isteğe bağlı YYYY-MM-DD tarihi geçerli olmalıdır."), 400
    try:
        return jsonify(task=_record(_repo().create_task(collaboration_id, club_id, title.strip(), description, due_date, actor))), 201
    except pyodbc.Error as error:
        return _error(error)


@collaborations.patch("/tasks/<task_id>")
def update_task(task_id):
    actor, failure = _authenticated()
    if failure:
        return failure
    task_id = _id(task_id)
    body = request.get_json(silent=True)
    status = body.get("status") if isinstance(body, dict) else None
    if task_id is None or status not in _TASK_STATES:
        return jsonify(error="Geçerli görev numarası ve durum gereklidir."), 400
    try:
        return jsonify(task=_record(_repo().update_task(task_id, status, actor)))
    except pyodbc.Error as error:
        return _error(error)

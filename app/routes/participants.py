"""HTTP API for event registrations. Identity comes only from authenticated session."""

from datetime import date, datetime
import re

from flask import Blueprint, current_app, jsonify, request, session
import pyodbc

from app.repositories.participants import ParticipantRepository

participants = Blueprint("participants", __name__, url_prefix="/api/events")
VALID_STATUSES = {"Registered", "Cancelled", "Attended"}
_SQL_BUSINESS_ERROR = re.compile(r"\[SQL Server\](.*?)\((52\d{3})\)", re.IGNORECASE | re.DOTALL)


def _repo():
    return current_app.config.get("PARTICIPANT_REPOSITORY") or ParticipantRepository()


def _json_value(value):
    return value.isoformat() if isinstance(value, (datetime, date)) else value


def _serialize(item):
    return {key: _json_value(value) for key, value in item.items()}


def _event_id(raw):
    try:
        value = int(raw)
        return value if value > 0 else None
    except (TypeError, ValueError):
        return None


def _database_error(error):
    match = _SQL_BUSINESS_ERROR.search(" ".join(str(arg) for arg in error.args))
    if match:
        code = int(match.group(2))
        if code == 51002:
            return jsonify(error="Katılımcı listesine erişim yetkiniz yok."), 403
        status = 404 if code in {52802, 52805} else 409 if code >= 52700 else 400
        message = match.group(1).strip()
        if any(marker in message for marker in ("Ã", "Ä", "Å", "Â")):
            try:
                message = message.encode("cp1252").decode("utf-8")
            except (UnicodeEncodeError, UnicodeDecodeError):
                pass
        return jsonify(error=message), status
    current_app.logger.exception("Participant database operation failed")
    return jsonify(error="Katılımcı işlemi şu anda tamamlanamıyor."), 503


@participants.get("/<event_id>/participants")
def list_participants(event_id):
    event_id = _event_id(event_id)
    if event_id is None:
        return jsonify(error="Geçerli bir etkinlik numarası gerekli."), 400
    if not isinstance(session.get("user_id"), int) or session["user_id"] < 1:
        return jsonify(error="Katılımcı listesini görmek için oturum açmalısınız."), 401
    try:
        rows = _repo().list_for_event(event_id, session["user_id"])
        return jsonify(participants=[_serialize(row) for row in rows])
    except pyodbc.Error as error:
        return _database_error(error)


@participants.post("/<event_id>/participants")
def register_participant(event_id):
    event_id = _event_id(event_id)
    if event_id is None:
        return jsonify(error="Geçerli bir etkinlik numarası gerekli."), 400
    user_id = session.get("user_id")
    if not isinstance(user_id, int) or user_id < 1:
        return jsonify(error="Kayıt için oturum açmalısınız."), 401
    if request.get_json(silent=True) not in ({}, None):
        return jsonify(error="Kullanıcı kimliği veya kayıt durumu istemciden kabul edilmez."), 400
    try:
        item = _repo().register(event_id, user_id)
        return jsonify(participant=_serialize(item)), 201
    except pyodbc.IntegrityError:
        return jsonify(error="Etkinlik veya kullanıcı bulunamadı ya da kayıt zaten mevcut."), 409
    except pyodbc.Error as error:
        return _database_error(error)


@participants.patch("/<event_id>/participants/me")
def update_my_status(event_id):
    event_id = _event_id(event_id)
    if event_id is None:
        return jsonify(error="Geçerli bir etkinlik numarası gerekli."), 400
    user_id = session.get("user_id")
    if not isinstance(user_id, int) or user_id < 1:
        return jsonify(error="Bu işlem için oturum açmalısınız."), 401
    body = request.get_json(silent=True)
    status = body.get("status") if isinstance(body, dict) else None
    if status not in {"Cancelled", "Attended"}:
        return jsonify(error="Durum Cancelled veya Attended olmalıdır."), 400
    try:
        existing = _repo().get_for_user(event_id, user_id)
        if not existing:
            return jsonify(error="Katılımcı kaydı bulunamadı."), 404
        if existing["Status"] == "Cancelled" and status == "Attended":
            return jsonify(error="İptal edilmiş kayıt katıldı durumuna geçirilemez."), 409
        item = _repo().set_status(event_id, user_id, status)
        return jsonify(participant=_serialize(item))
    except pyodbc.Error as error:
        return _database_error(error)

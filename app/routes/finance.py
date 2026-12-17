"""HTTP interface for Stage 06 budget, expense and payment operations."""

from datetime import date, datetime
from decimal import Decimal, InvalidOperation
import re
import uuid

from flask import Blueprint, current_app, jsonify, request, session
import pyodbc

from app.repositories.finance import FinanceRepository

finance = Blueprint("finance", __name__, url_prefix="/api/finance")
_YEAR = re.compile(r"^(\d{4})-(\d{4})$")
_BUSINESS_ERROR = re.compile(r"\[SQL Server\](.*?)\((52\d{3})\)", re.IGNORECASE | re.DOTALL)


def _repo():
    return current_app.config.get("FINANCE_REPOSITORY") or FinanceRepository()


def _actor():
    value = session.get("user_id")
    return value if isinstance(value, int) and not isinstance(value, bool) and value > 0 else None


def _as_int(value, *, optional=False):
    if optional and value in (None, ""):
        return None
    try:
        parsed = int(value)
        return parsed if parsed > 0 and str(parsed) == str(value).strip() else None
    except (TypeError, ValueError):
        return None


def _as_year(value):
    if not isinstance(value, str):
        return None
    match = _YEAR.fullmatch(value)
    if not match or int(match.group(2)) != int(match.group(1)) + 1:
        return None
    return value


def _as_money(value, *, allow_zero=False):
    try:
        amount = Decimal(str(value))
        if not amount.is_finite() or amount < 0 or (amount == 0 and not allow_zero):
            return None
        if amount != amount.quantize(Decimal("0.01")) or amount >= Decimal("100000000000000000"):
            return None
        return amount
    except (InvalidOperation, TypeError, ValueError):
        return None


def _json_value(value):
    if isinstance(value, Decimal):
        return format(value, ".2f")
    if isinstance(value, (datetime, date)):
        return value.isoformat()
    if isinstance(value, uuid.UUID):
        return str(value)
    return value


def _json_record(record):
    return {key: _json_value(value) for key, value in record.items()}


def _error(error):
    message = "Finans işlemi şu anda tamamlanamıyor."
    status = 503
    match = _BUSINESS_ERROR.search(" ".join(str(arg) for arg in error.args))
    if match:
        message = match.group(1).strip()
        if any(marker in message for marker in ("Ã", "Ä", "Å", "Â")):
            try:
                message = message.encode("cp1252").decode("utf-8")
            except (UnicodeEncodeError, UnicodeDecodeError):
                pass
        code = int(match.group(2))
        status = (409 if 52700 <= code <= 52799 else
                  403 if code == 52001 else
                  404 if code in {52004, 52006, 52007, 52017} else 400)
    else:
        current_app.logger.exception("Finance database operation failed")
    return jsonify(error=message), status


def _require_actor():
    actor_id = _actor()
    if actor_id is None:
        return None, (jsonify(error="Bu işlem için oturum açmalısınız."), 401)
    return actor_id, None


@finance.get("/clubs")
def list_budget_clubs():
    actor, response = _require_actor()
    if response:
        return response
    try:
        rows = _repo().list_clubs_for_budget(actor)
        return jsonify(clubs=[_json_record(row) for row in rows])
    except pyodbc.Error as error:
        return _error(error)


@finance.get("/events")
def list_expense_events():
    actor, response = _require_actor()
    if response:
        return response
    try:
        rows = _repo().list_events_for_expense(actor)
        return jsonify(events=[_json_record(row) for row in rows])
    except pyodbc.Error as error:
        return _error(error)


@finance.get("/budgets")
def list_budgets():
    actor, response = _require_actor()
    if response:
        return response
    club_id = _as_int(request.args.get("clubId"), optional=True)
    year_raw = request.args.get("academicYear")
    year = _as_year(year_raw) if year_raw else None
    if request.args.get("clubId") and club_id is None:
        return jsonify(error="clubId pozitif bir tam sayı olmalıdır."), 400
    if year_raw and year is None:
        return jsonify(error="academicYear YYYY-YYYY biçiminde olmalıdır."), 400
    try:
        rows = _repo().list_budgets(actor, club_id, year)
        return jsonify(budgets=[_json_record(row) for row in rows])
    except pyodbc.Error as error:
        return _error(error)


@finance.post("/budgets")
def save_budget():
    actor, response = _require_actor()
    if response:
        return response
    body = request.get_json(silent=True)
    if not isinstance(body, dict):
        return jsonify(error="JSON istek gövdesi gerekli."), 400
    club_id = _as_int(body.get("clubId"))
    year = _as_year(body.get("academicYear"))
    amount = _as_money(body.get("budgetAmount"), allow_zero=True)
    if club_id is None or year is None or amount is None:
        return jsonify(error="Kulüp, ardışık YYYY-YYYY akademik yıl ve sıfır veya daha büyük iki ondalıklı bütçe gereklidir."), 400
    try:
        result = _repo().save_budget(club_id, year, amount, actor)
        return jsonify(budget=_json_record(result)), 201 if result.get("WasCreated") else 200
    except pyodbc.Error as error:
        return _error(error)


@finance.get("/expenses")
def list_expenses():
    actor, response = _require_actor()
    if response:
        return response
    values = {name: request.args.get(name) for name in ("clubId", "eventId", "academicYear", "status")}
    club_id = _as_int(values["clubId"], optional=True)
    event_id = _as_int(values["eventId"], optional=True)
    year = _as_year(values["academicYear"]) if values["academicYear"] else None
    status = values["status"]
    if values["clubId"] and club_id is None or values["eventId"] and event_id is None:
        return jsonify(error="clubId ve eventId pozitif tam sayılar olmalıdır."), 400
    if values["academicYear"] and year is None:
        return jsonify(error="academicYear YYYY-YYYY biçiminde olmalıdır."), 400
    if status and status not in {"Draft", "Pending", "Approved", "Rejected"}:
        return jsonify(error="status Draft, Pending, Approved veya Rejected olmalıdır."), 400
    try:
        rows = _repo().list_expenses(actor, club_id, event_id, year, status)
        return jsonify(expenses=[_json_record(row) for row in rows])
    except pyodbc.Error as error:
        return _error(error)


@finance.post("/expenses")
def create_expense():
    actor, response = _require_actor()
    if response:
        return response
    body = request.get_json(silent=True)
    if not isinstance(body, dict):
        return jsonify(error="JSON istek gövdesi gerekli."), 400
    event_id = _as_int(body.get("eventId"))
    year = _as_year(body.get("academicYear"))
    expense_type = body.get("expenseType")
    amount = _as_money(body.get("amount"))
    description = body.get("description")
    initial_status = body.get("initialStatus", "Pending")
    if event_id is None or year is None or not isinstance(expense_type, str) or not expense_type.strip() or amount is None:
        return jsonify(error="Etkinlik, akademik yıl, gider türü ve sıfırdan büyük tutar gereklidir."), 400
    if initial_status not in {"Draft", "Pending"}:
        return jsonify(error="Yeni gider talebi Draft veya Pending olabilir."), 400
    if description is not None and not isinstance(description, str):
        return jsonify(error="description metin olmalıdır."), 400
    try:
        result = _repo().create_expense(event_id, year, expense_type.strip(), amount, actor, description, initial_status)
        return jsonify(expense=_json_record(result)), 201
    except pyodbc.Error as error:
        return _error(error)


def _decide(expense_id, decision):
    actor, response = _require_actor()
    if response:
        return response
    expense_id = _as_int(expense_id)
    body = request.get_json(silent=True) or {}
    note = body.get("note") if isinstance(body, dict) else None
    if expense_id is None or note is not None and not isinstance(note, str):
        return jsonify(error="Geçerli talep numarası ve metin karar notu gereklidir."), 400
    try:
        result = _repo().decide_expense(expense_id, decision, actor, note)
        return jsonify(expense=_json_record(result))
    except pyodbc.Error as error:
        return _error(error)


@finance.post("/expenses/<expense_id>/approve")
def approve_expense(expense_id):
    return _decide(expense_id, "Approved")


@finance.post("/expenses/<expense_id>/reject")
def reject_expense(expense_id):
    return _decide(expense_id, "Rejected")


@finance.post("/expenses/<expense_id>/submit")
def submit_expense(expense_id):
    actor, response = _require_actor()
    if response:
        return response
    expense_id = _as_int(expense_id)
    if expense_id is None:
        return jsonify(error="Geçerli gider talebi numarası gerekli."), 400
    try:
        result = _repo().submit_expense(expense_id, actor)
        return jsonify(expense=_json_record(result))
    except pyodbc.Error as error:
        return _error(error)


@finance.get("/payments")
def list_payments():
    actor, response = _require_actor()
    if response:
        return response
    expense_id = _as_int(request.args.get("expenseRequestId"), optional=True)
    if request.args.get("expenseRequestId") and expense_id is None:
        return jsonify(error="expenseRequestId pozitif bir tam sayı olmalıdır."), 400
    try:
        rows = _repo().list_payments(actor, expense_id)
        return jsonify(payments=[_json_record(row) for row in rows])
    except pyodbc.Error as error:
        return _error(error)


@finance.post("/payments")
def create_payment():
    actor, response = _require_actor()
    if response:
        return response
    body = request.get_json(silent=True)
    if not isinstance(body, dict):
        return jsonify(error="JSON istek gövdesi gerekli."), 400
    expense_id = _as_int(body.get("expenseRequestId"))
    amount = _as_money(body.get("paymentAmount"))
    try:
        key = str(uuid.UUID(str(body.get("idempotencyKey"))))
    except (ValueError, TypeError, AttributeError):
        key = None
    paid_at = body.get("paidAt")
    notes = body.get("notes")
    if expense_id is None or amount is None or key is None:
        return jsonify(error="Gider talebi, pozitif ödeme tutarı ve geçerli idempotencyKey UUID gereklidir."), 400
    if paid_at is not None and not isinstance(paid_at, str) or notes is not None and not isinstance(notes, str):
        return jsonify(error="paidAt ve notes geçerli metin olmalıdır."), 400
    try:
        result = _repo().create_payment(expense_id, amount, key, actor, paid_at, notes)
        return jsonify(payment=_json_record(result)), 201
    except pyodbc.Error as error:
        return _error(error)

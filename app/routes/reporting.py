"""Authenticated read-only endpoints backed by Stage 11 report procedures."""

from datetime import datetime
import re

import pyodbc
from flask import Blueprint, current_app, jsonify, request, session

from app.repositories.reporting import ReportingRepository

reporting = Blueprint("reporting", __name__, url_prefix="/api/reports")
_YEAR = re.compile(r"^\d{4}-\d{4}$")
_ERROR = re.compile(r"\((52\d{3})\)")
_PROCEDURES = {
    "hall-usage": ("usp_Report_HallUsage", ("from", "to", "hallId", "eventStatus", "allocationStatus")),
    "club-events": ("usp_Report_ClubEvents", ("from", "to", "clubId", "eventTypeId", "eventStatus")),
    "budget-expenses": ("usp_Report_BudgetExpenses", ("clubId", "academicYear")),
    "equipment-usage": ("usp_Report_EquipmentUsage", ("from", "to", "equipmentId", "allocationStatus", "includeUnused")),
}


def _repository():
    return current_app.config.get("REPORTING_REPOSITORY") or ReportingRepository()


def _positive_int(name):
    raw = request.args.get(name)
    if raw is None or raw == "":
        return None, None
    try:
        value = int(raw)
        if value > 0 and str(value) == raw.strip():
            return value, None
    except ValueError:
        pass
    return None, f"{name} pozitif bir tam sayı olmalıdır."


def _date(name):
    raw = request.args.get(name)
    if raw is None or raw == "":
        return None, None
    try:
        value = datetime.fromisoformat(raw)
        if value.tzinfo is None and not value.microsecond and value.isoformat(timespec="seconds") == raw:
            return value, None
    except ValueError:
        pass
    return None, f"{name} ISO biçiminde yerel tarih/saat olmalıdır."


def _error(error):
    match = _ERROR.search(" ".join(str(arg) for arg in error.args))
    if match:
        code = int(match.group(1))
        message_match = re.search(r"\[SQL Server\](.*?)\(\d+\)", " ".join(str(arg) for arg in error.args), re.I | re.S)
        message = message_match.group(1).strip() if message_match else "İstek veritabanı iş kuralı nedeniyle reddedildi."
        return jsonify(error=message), 403 if code in {52105, 52104, 52123} else 409 if code in {52101, 52111, 52121, 52131} else 400
    current_app.logger.exception("Reporting database operation failed")
    return jsonify(error="Rapor şu anda alınamıyor."), 503


@reporting.get("/<report_name>")
def get_report(report_name):
    actor = session.get("user_id")
    if not isinstance(actor, int) or isinstance(actor, bool) or actor < 1:
        return jsonify(error="Raporları görüntülemek için oturum açmalısınız."), 401
    definition = _PROCEDURES.get(report_name)
    if not definition:
        return jsonify(error="Rapor türü bulunamadı."), 404
    procedure, fields = definition
    values = []
    for field in fields:
        if field in {"from", "to"}:
            value, error = _date(field)
        elif field == "academicYear":
            value = request.args.get(field) or None
            error = None if value is None or (_YEAR.fullmatch(value) and int(value[5:]) == int(value[:4]) + 1) else "academicYear YYYY-YYYY ardışık yılları içermelidir."
        elif field in {"eventStatus", "allocationStatus"}:
            value = request.args.get(field) or None
            allowed = {"Draft", "Submitted", "Approved", "Rejected", "Cancelled"} if field == "eventStatus" else {"Active", "Cancelled"}
            error = None if value is None or value in allowed else f"{field} değeri geçersiz."
        elif field == "includeUnused":
            raw = request.args.get(field, "1")
            value = {"1": True, "true": True, "0": False, "false": False}.get(raw.lower())
            error = None if value is not None else "includeUnused true veya false olmalıdır."
        else:
            value, error = _positive_int(field)
        if error:
            return jsonify(error=error), 400
        values.append(value)
    if "from" in fields and values[fields.index("from")] and values[fields.index("to")]:
        if values[fields.index("from")] >= values[fields.index("to")]:
            return jsonify(error="from, to değerinden önce olmalıdır."), 400
    try:
        rows = _repository().run(procedure, (actor, *values))
        return jsonify(report=report_name, rows=[
            {key: value.isoformat() if hasattr(value, "isoformat") else str(value) if hasattr(value, "as_tuple") else value
             for key, value in row.items()}
            for row in rows
        ])
    except pyodbc.Error as error:
        return _error(error)

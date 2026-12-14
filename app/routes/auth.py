"""Login and logout routes backed by existing password hashes."""

import secrets
from urllib.parse import urlsplit

from flask import Blueprint, current_app, g, jsonify, redirect, render_template, request, session, url_for
import pyodbc

from app.repositories.auth import AuthRepository

auth = Blueprint("auth", __name__)


def _repository():
    if current_app.testing and current_app.config.get("AUTH_REPOSITORY"):
        return current_app.config["AUTH_REPOSITORY"]
    return AuthRepository()


def _csrf():
    token = session.get("csrf_token")
    if not token:
        token = secrets.token_urlsafe(32)
        session["csrf_token"] = token
    return token


def _safe_next(value):
    if not isinstance(value, str) or not value:
        return url_for("finance_page")
    if "\\" in value or any(ord(ch) < 0x20 or ord(ch) == 0x7F for ch in value):
        return url_for("finance_page")
    parts = urlsplit(value)
    if parts.scheme or parts.netloc or not value.startswith("/") or value.startswith("//"):
        return url_for("finance_page")
    return value


@auth.get("/login")
def login():
    if session.get("user_id"):
        return redirect(_safe_next(request.args.get("next") or url_for("dashboard_page")))
    return render_template("login.html", csrf_token=_csrf(), next_url=_safe_next(request.args.get("next") or url_for("dashboard_page")), error=None)


@auth.post("/login")
def login_post():
    email = request.form.get("email", "").strip()
    password = request.form.get("password", "")
    try:
        user_id = _repository().authenticate(email, password) if email and password else None
    except pyodbc.Error:
        current_app.logger.exception("Authentication database query failed")
        return render_template("login.html", csrf_token=_csrf(), next_url=_safe_next(request.form.get("next") or url_for("dashboard_page")), error="Giriş şu anda doğrulanamıyor. Lütfen tekrar deneyin."), 503
    if user_id is None:
        return render_template("login.html", csrf_token=_csrf(), next_url=_safe_next(request.form.get("next") or url_for("dashboard_page")), error="E-posta veya parola hatalı."), 401
    next_url = _safe_next(request.form.get("next") or url_for("dashboard_page"))
    session.clear()
    session["user_id"] = user_id
    try:
        from app.authorization import load_current_roles
        roles = load_current_roles(force=True)
    except Exception:
        current_app.logger.exception("Authenticated account role lookup failed")
        session.clear()
        g.skip_audit_response = True
        return render_template("login.html", csrf_token=_csrf(), next_url=next_url,
                               error="Giriş şu anda doğrulanamıyor. Lütfen tekrar deneyin."), 503
    if not roles:
        session.clear()
        g.skip_audit_response = True
        return render_template("login.html", csrf_token=_csrf(), next_url=next_url,
                               error="Bu hesap için etkin bir uygulama rolü tanımlı değil."), 403
    session["roles"] = roles
    session["csrf_token"] = secrets.token_urlsafe(32)
    session.permanent = True
    try:
        from app.audit import record_event
        record_event("AUTH", "LOGIN_SUCCEEDED", entity_type="AUTHENTICATION", outcome="SUCCESS")
    except Exception:
        current_app.logger.exception("Successful login could not be audited; session was not issued")
        session.clear()
        g.skip_audit_response = True
        return render_template("login.html", csrf_token=_csrf(), next_url=next_url,
                               error="Giriş denetim kaydı oluşturulamadı. Lütfen tekrar deneyin."), 503
    return redirect(next_url)


@auth.post("/logout")
def logout():
    if session.get("user_id"):
        try:
            from app.audit import record_event
            record_event("AUTH", "LOGOUT", entity_type="AUTHENTICATION", outcome="SUCCESS")
        except Exception:
            current_app.logger.exception("Logout could not be audited")
            session.clear()
            g.skip_audit_response = True
            return jsonify(error="Oturum kapatıldı ancak denetim kaydı doğrulanamadı."), 503
    session.clear()
    return redirect(url_for("auth.login"))

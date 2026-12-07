"""Societas Flask application."""

import os
import hmac
import secrets
from datetime import timedelta

from flask import Flask, abort, redirect, render_template, request, session, url_for


def create_app(config=None):
    app = Flask(__name__)
    app.config.update(SECRET_KEY=os.environ.get("SOCIETAS_SECRET_KEY"),
                      SESSION_COOKIE_HTTPONLY=True, SESSION_COOKIE_SAMESITE="Lax",
                      SESSION_COOKIE_SECURE=os.environ.get("SOCIETAS_COOKIE_SECURE") == "1",
                      MAX_CONTENT_LENGTH=11 * 1024 * 1024,
                      PERMANENT_SESSION_LIFETIME=timedelta(hours=8))
    if config:
        app.config.update(config)
    if not app.config.get("SECRET_KEY"):
        raise RuntimeError("SOCIETAS_SECRET_KEY must be configured")

    from app.audit import install_audit_hooks
    install_audit_hooks(app)

    @app.before_request
    def protect_mutations():
        if session.get("user_id") is not None and not session.get("csrf_token"):
            session["csrf_token"] = secrets.token_urlsafe(32)
        if request.method not in {"POST", "PUT", "PATCH", "DELETE"}:
            return
        if request.endpoint == "auth.login" or session.get("user_id") is not None:
            expected = session.get("csrf_token")
            supplied = request.headers.get("X-CSRF-Token") or request.form.get("csrf_token")
            if not expected or not supplied or not hmac.compare_digest(expected, supplied):
                if request.path.startswith("/api/"):
                    from flask import jsonify
                    return jsonify(error="İstek doğrulanamadı. Sayfayı yenileyip tekrar deneyin."), 400
                abort(400)

    from app.routes.auth import auth
    app.register_blueprint(auth)
    from app.routes.participants import participants
    app.register_blueprint(participants)
    from app.routes.finance import finance
    app.register_blueprint(finance)
    from app.routes.collaborations import collaborations
    app.register_blueprint(collaborations)
    from app.routes.corporate_memory import memory
    app.register_blueprint(memory)
    from app.routes.core_management import core
    app.register_blueprint(core)

    @app.get("/participants")
    def participant_page():
        if not session.get("user_id"):
            return redirect(url_for("auth.login", next=request.full_path))
        return render_template("participants.html")

    @app.get("/finance")
    def finance_page():
        if not session.get("user_id"):
            return redirect(url_for("auth.login", next=request.full_path))
        return render_template("finance.html")

    @app.get("/collaborations")
    def collaboration_page():
        if not session.get("user_id"):
            return redirect(url_for("auth.login", next=request.full_path))
        return render_template("collaborations.html")

    @app.get("/club-memory")
    def corporate_memory_page():
        if not session.get("user_id"):
            return redirect(url_for("auth.login", next=request.full_path))
        return render_template("corporate_memory.html")

    @app.get("/definitions")
    def definitions_page():
        if not session.get("user_id"):
            return redirect(url_for("auth.login", next=request.full_path))
        return render_template("definitions.html")

    @app.get("/events")
    def events_page():
        if not session.get("user_id"):
            return redirect(url_for("auth.login", next=request.full_path))
        return render_template("events.html")

    @app.get("/allocations")
    def allocations_page():
        if not session.get("user_id"):
            return redirect(url_for("auth.login", next=request.full_path))
        return render_template("allocations.html")

    return app

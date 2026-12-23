"""Societas Flask application."""

import os
import hmac
import secrets
from datetime import timedelta

from flask import Flask, abort, g, redirect, render_template, request, session, url_for
from dotenv import load_dotenv


def create_app(config=None):
    load_dotenv()
    app = Flask(__name__)
    secure_cookie = os.environ.get("SOCIETAS_COOKIE_SECURE")
    if secure_cookie is None:
        secure_cookie = "1" if os.environ.get("SOCIETAS_ENV", "development").lower() == "production" else "0"
    app.config.update(SECRET_KEY=os.environ.get("SOCIETAS_SECRET_KEY"),
                      SESSION_COOKIE_HTTPONLY=True, SESSION_COOKIE_SAMESITE="Lax",
                      SESSION_COOKIE_SECURE=secure_cookie == "1",
                      SESSION_REFRESH_EACH_REQUEST=False,
                      MAX_CONTENT_LENGTH=11 * 1024 * 1024,
                      PERMANENT_SESSION_LIFETIME=timedelta(hours=8))
    if config:
        app.config.update(config)
    if not app.config.get("SECRET_KEY"):
        raise RuntimeError("SOCIETAS_SECRET_KEY must be configured")

    @app.get("/")
    def index():
        return redirect(url_for("auth.login"))

    @app.get("/health")
    def health():
        return {"status": "ok"}

    @app.get("/health/db")
    def database_health():
        from app.repositories.participants import connect
        try:
            db = connect()
            try:
                db.cursor().execute("SELECT 1")
            finally:
                db.close()
            return {"status": "ok", "database": "available"}
        except Exception:
            app.logger.exception("Database health check failed")
            return {"status": "error", "database": "unavailable"}, 503

    @app.errorhandler(500)
    def internal_error(_error):
        if request.path.startswith("/api/"):
            return {"error": "İşlem şu anda tamamlanamıyor."}, 500
        return "Sunucu hatası.", 500

    from app.audit import install_audit_hooks
    install_audit_hooks(app)

    @app.before_request
    def protect_mutations():
        if session.get("user_id") is not None and not session.get("csrf_token"):
            session["csrf_token"] = secrets.token_urlsafe(32)
        if request.method not in {"POST", "PUT", "PATCH", "DELETE"}:
            return
        if request.endpoint == "auth.login_post" or session.get("user_id") is not None:
            expected = session.get("csrf_token")
            supplied = request.headers.get("X-CSRF-Token") or request.form.get("csrf_token")
            if not expected or not supplied or not hmac.compare_digest(expected, supplied):
                if request.path.startswith("/api/"):
                    from flask import jsonify
                    return jsonify(error="İstek doğrulanamadı. Sayfayı yenileyip tekrar deneyin."), 400
                abort(400)

    from app.authorization import install_authorization
    install_authorization(app)

    @app.context_processor
    def inject_current_roles():
        return {"current_roles": getattr(g, "authorization_roles", [])}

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
    from app.routes.reporting import reporting
    app.register_blueprint(reporting)

    @app.get("/dashboard")
    def dashboard_page():
        if not session.get("user_id"):
            return redirect(url_for("auth.login", next=request.full_path))
        from app.authorization import load_current_roles, COORDINATOR, CLUB_REPRESENTATIVE, FINANCIAL_OFFICER
        roles = load_current_roles()
        if not set(roles).intersection({COORDINATOR, CLUB_REPRESENTATIVE, FINANCIAL_OFFICER}):
            abort(403)
        role_labels = {
            COORDINATOR: "Öğrenci İşleri Koordinatörü",
            CLUB_REPRESENTATIVE: "Kulüp Temsilcisi",
            FINANCIAL_OFFICER: "Mali İşler Sorumlusu",
        }
        return render_template(
            "dashboard.html",
            user_label=f"Kullanıcı #{session['user_id']}",
            role_labels=[role_labels[role] for role in roles if role in role_labels],
        )

    @app.get("/my-club")
    def my_club_page():
        if not session.get("user_id"):
            return redirect(url_for("auth.login", next=request.full_path))
        return render_template("my_club.html")

    @app.get("/reports")
    def reports_page():
        if not session.get("user_id"):
            return redirect(url_for("auth.login", next=request.full_path))
        return render_template("reports.html")

    @app.get("/participants")
    def participant_page():
        if not session.get("user_id"):
            return redirect(url_for("auth.login", next=request.full_path))
        #return redirect(url_for("events_page"))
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
        return redirect(url_for("my_club_page"))

    @app.get("/club-memory")
    def corporate_memory_page():
        if not session.get("user_id"):
            return redirect(url_for("auth.login", next=request.full_path))
        return redirect(url_for("my_club_page"))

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

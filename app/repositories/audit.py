"""Narrow append-only audit repository; actor identity comes from signed SQL context."""

from app.repositories.participants import connect


class AuditRepository:
    def __init__(self, connection_factory=connect):
        self.connection_factory = connection_factory

    def record(self, module, action, entity_type=None, entity_id=None, outcome="SUCCESS", error_code=None):
        db = self.connection_factory()
        try:
            cursor = db.cursor()
            cursor.execute(
                "EXEC dbo.usp_Audit_Record ?, ?, ?, ?, ?, ?",
                module, action, entity_type, entity_id, outcome, error_code,
            )
            row = cursor.fetchone()
            db.commit()
            return int(row[0]) if row else None
        except Exception:
            db.rollback()
            raise
        finally:
            db.close()

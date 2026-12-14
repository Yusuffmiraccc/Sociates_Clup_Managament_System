"""Read-only access to the Stage 11 reporting procedures."""

from app.repositories.participants import connect


class ReportingRepository:
    def __init__(self, connection_factory=connect):
        self.connection_factory = connection_factory

    def run(self, procedure, parameters):
        # Procedure names are selected from a fixed route allow-list; values stay bound.
        db = self.connection_factory()
        try:
            cursor = db.cursor()
            placeholders = ", ".join("?" for _ in parameters)
            cursor.execute(f"EXEC dbo.{procedure} {placeholders}", *parameters)
            columns = [column[0] for column in cursor.description]
            rows = [dict(zip(columns, row)) for row in cursor.fetchall()]
            db.commit()
            return rows
        except Exception:
            db.rollback()
            raise
        finally:
            db.close()

"""SQL Server access for Stage 09 corporate memory."""
from app.repositories.participants import connect


class CorporateMemoryRepository:
    def __init__(self, connection_factory=connect):
        self.connection_factory = connection_factory

    def _run(self, proc, values=(), *, one=True, multiple=False):
        db = self.connection_factory()
        try:
            cursor = db.cursor()
            cursor.execute(f"EXEC dbo.{proc} " + ", ".join("?" for _ in values), *values)
            result = []
            if multiple:
                while True:
                    if cursor.description:
                        names = [c[0] for c in cursor.description]
                        result.append([dict(zip(names, row)) for row in cursor.fetchall()])
                    if not cursor.nextset(): break
                db.commit()
                return result
            if cursor.description:
                names = [c[0] for c in cursor.description]
                result = [dict(zip(names, row)) for row in cursor.fetchall()]
            db.commit()
            return (result[0] if result else None) if one else result
        except Exception:
            db.rollback()
            raise
        finally:
            db.close()

    def list(self, kind, club_id, actor): return self._run("usp_A09_List", (kind, club_id, actor), one=False)
    def create_document(self, *args): return self._run("usp_A09_CreateDocument", args)
    def download(self, document_id, actor): return self._run("usp_A09_DocumentDownload", (document_id, actor))
    def update_document(self, *args): return self._run("usp_A09_DocumentUpdate", args)
    def create_decision(self, *args): return self._run("usp_A09_CreateDecision", args)
    def update_decision(self, *args): return self._run("usp_A09_DecisionUpdate", args)
    def create_task(self, *args): return self._run("usp_A09_CreateTask", args)
    def update_task(self, *args): return self._run("usp_A09_UpdateTask", args)
    def create_handover(self, *args): return self._run("usp_A09_CreateHandover", args)
    def link_handover(self, *args): return self._run("usp_A09_HandoverLink", args)
    def transition_handover(self, *args): return self._run("usp_A09_HandoverTransition", args)
    def confirm_handover(self, *args): return self._run("usp_A09_HandoverConfirm", args)
    def handover_detail(self, *args): return self._run("usp_A09_HandoverDetail", args, multiple=True)

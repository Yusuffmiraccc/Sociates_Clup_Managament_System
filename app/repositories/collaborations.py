"""SQL Server data access for Stage 08 inter-club collaboration workflows."""

from app.repositories.participants import connect


class CollaborationRepository:
    def __init__(self, connection_factory=connect):
        self.connection_factory = connection_factory

    def _execute(self, statement, parameters=(), *, many=False):
        db = self.connection_factory()
        try:
            cursor = db.cursor()
            cursor.execute(statement, *parameters)
            rows = []
            if cursor.description:
                columns = [column[0] for column in cursor.description]
                fetched = cursor.fetchall() if many else [cursor.fetchone()]
                rows = [dict(zip(columns, row)) for row in fetched if row is not None]
            db.commit()
            return rows if many else (rows[0] if rows else None)
        except Exception:
            db.rollback()
            raise
        finally:
            db.close()

    def _procedure(self, name, parameters=(), *, many=False):
        marks = ", ".join("?" for _ in parameters)
        return self._execute(f"EXEC dbo.{name} {marks}", parameters, many=many)

    def list(self, actor_id):
        return self._procedure("usp_Collaboration_List", (actor_id,), many=True)

    def invitations(self, actor_id):
        return self._procedure("usp_Collaboration_Invitations", (actor_id,), many=True)

    def detail(self, collaboration_id, actor_id):
        return self._procedure("usp_Collaboration_Detail", (collaboration_id, actor_id))

    def clubs(self, collaboration_id, actor_id):
        return self._procedure("usp_Collaboration_Clubs", (collaboration_id, actor_id), many=True)

    def tasks(self, collaboration_id, actor_id):
        return self._procedure("usp_Collaboration_Tasks", (collaboration_id, actor_id), many=True)

    def active_clubs(self, actor_id):
        return self._procedure("usp_Collaboration_ActiveClubs", (actor_id,), many=True)

    def create(self, title, description, club_id, actor_id, event_id):
        return self._procedure("usp_Collaboration_Create", (title, description, club_id, actor_id, event_id))

    def invite(self, collaboration_id, club_id, actor_id, responsibility):
        return self._procedure("usp_Collaboration_Invite", (collaboration_id, club_id, actor_id, responsibility))

    def respond(self, collaboration_id, club_id, actor_id, decision, note):
        return self._procedure("usp_Collaboration_Respond", (collaboration_id, club_id, actor_id, decision, note))

    def create_task(self, collaboration_id, club_id, title, description, due_date, actor_id):
        return self._procedure("usp_Collaboration_Task_Create", (collaboration_id, club_id, title, description, due_date, actor_id))

    def update_task(self, task_id, status, actor_id):
        return self._procedure("usp_Collaboration_Task_Update", (task_id, status, actor_id))

    def set_status(self, collaboration_id, status, actor_id):
        return self._procedure("usp_Collaboration_SetStatus", (collaboration_id, status, actor_id))

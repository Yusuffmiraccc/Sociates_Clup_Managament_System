"""SQL Server data access for the Stage 06 finance procedures."""

from app.repositories.participants import connect


class FinanceRepository:
    def __init__(self, connection_factory=connect):
        self.connection_factory = connection_factory

    def _execute(self, statement, parameters=(), *, many=False):
        db = self.connection_factory()
        try:
            cursor = db.cursor()
            cursor.execute(statement, *parameters)
            if cursor.description:
                columns = [column[0] for column in cursor.description]
                rows = [dict(zip(columns, row)) for row in cursor.fetchall()] if many else [
                    dict(zip(columns, cursor.fetchone()))
                ]
            else:
                rows = []
            db.commit()
            return rows if many else (rows[0] if rows else None)
        except Exception:
            db.rollback()
            raise
        finally:
            db.close()

    def list_clubs_for_budget(self, actor_id):
        return self._execute(
            "EXEC dbo.usp_ClubBudget_ClubList ?",
            (actor_id,), many=True,
        )

    def list_events_for_expense(self, actor_id):
        return self._execute(
            "EXEC dbo.usp_ExpenseRequest_EventList ?",
            (actor_id,), many=True,
        )

    def list_budgets(self, actor_id, club_id=None, academic_year=None):
        return self._execute(
            "EXEC dbo.usp_ClubBudget_List ?, ?, ?",
            (actor_id, club_id, academic_year), many=True,
        )

    def save_budget(self, club_id, academic_year, amount, actor_id):
        return self._execute(
            "EXEC dbo.usp_ClubBudget_Save ?, ?, ?, ?",
            (club_id, academic_year, amount, actor_id),
        )

    def list_expenses(self, actor_id, club_id=None, event_id=None, academic_year=None, status=None):
        return self._execute(
            "EXEC dbo.usp_ExpenseRequest_List ?, ?, ?, ?, ?",
            (actor_id, club_id, event_id, academic_year, status), many=True,
        )

    def create_expense(self, event_id, academic_year, expense_type, amount, actor_id, description=None, initial_status="Pending"):
        return self._execute(
            "EXEC dbo.usp_ExpenseRequest_Create ?, ?, ?, ?, ?, ?, ?",
            (event_id, academic_year, expense_type, amount, actor_id, description, initial_status),
        )

    def submit_expense(self, expense_id, actor_id):
        return self._execute(
            "EXEC dbo.usp_ExpenseRequest_Submit ?, ?",
            (expense_id, actor_id),
        )

    def decide_expense(self, expense_id, decision, actor_id, note=None):
        return self._execute(
            "EXEC dbo.usp_ExpenseRequest_Decide ?, ?, ?, ?",
            (expense_id, decision, actor_id, note),
        )

    def list_payments(self, actor_id, expense_id=None):
        return self._execute(
            "EXEC dbo.usp_Payment_List ?, ?",
            (actor_id, expense_id), many=True,
        )

    def create_payment(self, expense_id, amount, idempotency_key, actor_id, paid_at=None, notes=None):
        return self._execute(
            "EXEC dbo.usp_Payment_Create ?, ?, ?, ?, ?, ?",
            (expense_id, amount, idempotency_key, actor_id, paid_at, notes),
        )


"""SQL Server access for event participant records."""

import os

import pyodbc


# read_only SESSION_CONTEXT values must not survive into a different logical user.
# Disable ODBC pooling before the first connection is opened in this process.
pyodbc.pooling = False


def connect():
    connection_string = os.environ.get("SOCIETAS_DB_CONNECTION")
    if not connection_string:
        raise RuntimeError(
            "SOCIETAS_DB_CONNECTION must be configured with the application's database identity."
        )

    db = pyodbc.connect(connection_string, autocommit=False)

    # HallAllocations has a filtered unique index; SQL Server requires these
    # connection SET options for DML against filtered-indexed tables.
    cursor = db.cursor()
    cursor.execute(
        "SET ANSI_NULLS ON; SET ANSI_PADDING ON; SET ANSI_WARNINGS ON; "
        "SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; "
        "SET QUOTED_IDENTIFIER ON; SET NUMERIC_ROUNDABORT OFF;"
    )

    try:
        from app.audit import current_actor_context

        actor_kind, actor_id, correlation_id, nonce, signature = (
            current_actor_context()
        )

        for key, value in (
            ("societas_actor_kind", actor_kind),
            ("societas_actor_id", actor_id),
            ("societas_correlation_id", correlation_id),
            ("societas_audit_nonce", nonce),
            ("societas_audit_mac", signature.hex()),
        ):
            if value is None:
                continue

            cursor.execute(
                """
                EXEC sys.sp_set_session_context
                    @key = ?,
                    @value = ?,
                    @read_only = 1
                """,
                key,
                value,
            )

    except Exception:
        db.close()
        raise

    return db


class ParticipantRepository:
    def __init__(self, connection_factory=connect):
        self.connection_factory = connection_factory

    def list_for_event(self, event_id, actor_user_id=None):
        if actor_user_id is None:
            raise ValueError(
                "An authenticated actor is required to list event participants."
            )

        with self.connection_factory() as db:
            cursor = db.cursor()
            cursor.execute(
                "EXEC dbo.usp_EventParticipant_List ?, ?",
                event_id,
                actor_user_id,
            )

            columns = [column[0] for column in cursor.description]
            return [
                dict(zip(columns, row))
                for row in cursor.fetchall()
            ]

    def get_for_user(self, event_id, user_id):
        with self.connection_factory() as db:
            cursor = db.cursor()
            cursor.execute(
                """
                SELECT
                    EventParticipantID,
                    EventID,
                    UserID,
                    Status,
                    CreatedAt,
                    UpdatedAt
                FROM dbo.EventParticipants
                WHERE EventID = ? AND UserID = ?
                """,
                event_id,
                user_id,
            )

            row = cursor.fetchone()
            return self._as_dict(cursor, row)

    @staticmethod
    def _as_dict(cursor, row):
        if row is None:
            return None

        columns = [column[0] for column in cursor.description]
        return dict(zip(columns, row))

    def register(self, event_id, user_id):
        """Register through the SQL workflow, which takes A07 concurrency locks."""
        with self.connection_factory() as db:
            cursor = db.cursor()
            cursor.execute(
                "EXEC dbo.usp_EventParticipant_Register ?, ?",
                event_id,
                user_id,
            )

            result = self._as_dict(cursor, cursor.fetchone())
            db.commit()
            return result

    def register_for_representative(
        self,
        event_id,
        actor_user_id,
        full_name,
        email,
        password_hash,
    ):
        """Register a participant on behalf of a club representative."""
        with self.connection_factory() as db:
            cursor = db.cursor()

            cursor.execute(
                """
                EXEC dbo.usp_ClubRepresentative_RegisterParticipant
                    @ActorUserID = ?,
                    @EventID = ?,
                    @FullName = ?,
                    @Email = ?,
                    @PasswordHash = ?
                """,
                actor_user_id,
                event_id,
                full_name,
                email,
                password_hash,
            )

            result = None

            # The nested registration procedure may return its own result set.
            # Continue through all result sets and retain the participant row.
            while True:
                if cursor.description:
                    columns = [column[0] for column in cursor.description]

                    if "EventParticipantID" in columns:
                        row = cursor.fetchone()

                        if row is not None:
                            result = dict(zip(columns, row))

                if not cursor.nextset():
                    break

            if result is None:
                raise RuntimeError(
                    "The participant registration procedure did not return "
                    "the expected participant record."
                )

            db.commit()
            return result

    def set_status(self, event_id, user_id, status):
        with self.connection_factory() as db:
            cursor = db.cursor()
            cursor.execute(
                "EXEC dbo.usp_EventParticipant_SetStatus ?, ?, ?",
                event_id,
                user_id,
                status,
            )

            row = cursor.fetchone()
            result = self._as_dict(cursor, row)

            db.commit()
            return result


"""SQL Server repository for A01-A04 club, event and resource workflows."""

from app.repositories.participants import connect


class CoreManagementRepository:
    def __init__(self, connection_factory=connect):
        self.connection_factory = connection_factory

    def _call(self, name, params=(), *, write=False, many=False):
        db = self.connection_factory()

        try:
            cursor = db.cursor()
            placeholders = ", ".join("?" for _ in params)

            cursor.execute(
                f"EXEC dbo.{name} {placeholders}"
                if placeholders
                else f"EXEC dbo.{name}",
                *params,
            )

            rows = []

            if cursor.description:
                columns = [column[0] for column in cursor.description]
                rows = [
                    dict(zip(columns, row))
                    for row in cursor.fetchall()
                ]

            if write:
                db.commit()

            return rows if many else (rows[0] if rows else None)

        except Exception:
            db.rollback()
            raise

        finally:
            db.close()

    def clubs(self, actor):
        return self._call("usp_Club_List", (actor,), many=True)

    def representative_clubs(self, actor):
        return self._call(
            "usp_Club_RepresentativeCurrent",
            (actor,),
            many=True,
        )

    def save_club(
        self, actor, club_id, name, description, founded, advisor, active
    ):
        return self._call(
            "usp_Club_Save",
            (club_id, actor, name, description, founded, advisor, active),
            write=True,
        )

    def members(self, actor, club_id):
        return self._call("usp_Club_Users", (club_id, actor), many=True)

    def user_candidates(self, actor, club_id):
        return self._call(
            "usp_Club_UserCandidates", (club_id, actor), many=True
        )

    def save_membership(
        self, actor, club_id, user_id, membership_type, active
    ):
        return self._call(
            "usp_ClubMembership_Save",
            (club_id, user_id, membership_type, active, actor),
            write=True,
        )

    def event_types(self, actor):
        return self._call("usp_EventType_List", (actor,), many=True)

    def save_event_type(
        self, actor, event_type_id, name, description, active
    ):
        return self._call(
            "usp_EventType_Save",
            (event_type_id, actor, name, description, active),
            write=True,
        )

    def events(self, actor):
        return self._call("usp_Event_List", (actor,), many=True)

    def representative_dashboard_events(self, actor, club_id):
        return [
            event for event in self.events(actor)
            if event.get("ClubID") == club_id
        ]

    def save_event(
        self,
        actor,
        event_id,
        club_id,
        event_type_id,
        title,
        description,
        start,
        end,
        expected,
    ):
        return self._call(
            "usp_Event_SaveDraft",
            (
                event_id,
                club_id,
                event_type_id,
                actor,
                title,
                description,
                start,
                end,
                expected,
            ),
            write=True,
        )

    def submit_event(self, actor, event_id):
        return self._call(
            "usp_Event_Submit", (event_id, actor), write=True
        )

    def review_event(self, actor, event_id, decision, note):
        return self._call(
            "sp_ReviewEvent",
            (event_id, actor, decision, note),
            write=True,
        )

    def cancel_event(self, actor, event_id):
        return self._call(
            "usp_Event_Cancel", (event_id, actor), write=True
        )

    def delete_cancelled_event(self, actor, event_id):
        return self._call(
            "usp_Event_DeleteCancelled",
            (event_id, actor),
            write=True,
        )

    def halls(self, actor):
        return self._call("usp_Hall_List", (actor,), many=True)

    def save_hall(
        self, actor, hall_id, name, capacity, location, active
    ):
        return self._call(
            "usp_Hall_Save",
            (hall_id, actor, name, capacity, location, active),
            write=True,
        )

    def equipment(self, actor):
        return self._call("usp_Equipment_List", (actor,), many=True)

    def save_equipment(
        self,
        actor,
        equipment_id,
        name,
        quantity,
        out_of_service,
        description,
        active,
    ):
        return self._call(
            "usp_Equipment_Save",
            (
                equipment_id,
                actor,
                name,
                quantity,
                out_of_service,
                description,
                active,
            ),
            write=True,
        )

    def allocations(self, actor):
        return self._call(
            "usp_HallAllocation_List", (actor,), many=True
        )

    def equipment_allocations(self, actor):
        return self._call(
            "usp_EquipmentAllocation_List", (actor,), many=True
        )

    def allocate_hall(self, actor, event_id, hall_id):
        return self._call(
            "usp_Resource_AllocateHall",
            (event_id, hall_id, actor),
            write=True,
        )

    def release_hall(self, actor, event_id):
        return self._call(
            "usp_HallAllocation_Release",
            (event_id, actor),
            write=True,
        )

    def allocate_equipment(
        self, actor, event_id, equipment_id, quantity
    ):
        return self._call(
            "usp_EquipmentAllocation_Save",
            (event_id, equipment_id, quantity, actor),
            write=True,
        )

    def release_equipment(self, actor, allocation_id):
        return self._call(
            "usp_EquipmentAllocation_Release",
            (allocation_id, actor),
            write=True,
        )

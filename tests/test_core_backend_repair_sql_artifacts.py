from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
ALIGN = (ROOT / "database" / "migrations" / "20261208_legacy_core_column_alignment.sql").read_text(encoding="utf-8")
RESTORE_A07 = (ROOT / "database" / "migrations" / "20261208_restore_a07_core_procedures.sql").read_text(encoding="utf-8")
REPAIR = (ROOT / "database" / "migrations" / "20261208_core_backend_repair.sql").read_text(encoding="utf-8")
CORE_SCHEMA = (ROOT / "database" / "schema" / "03_core_management.sql").read_text(encoding="utf-8")
CORE_PERMISSIONS = (ROOT / "database" / "security" / "03_core_management_app_permissions.sql").read_text(encoding="utf-8")
MY_CLUB_MIGRATION = (ROOT / "database" / "migrations" / "20261213_my_club_equipment_allocations.sql").read_text(encoding="utf-8")
EVENT_SUBMIT_MIGRATION = (ROOT / "database" / "migrations" / "20261214_event_submit_diagnostics.sql").read_text(encoding="utf-8")
EVENT_SUBMIT_IMPORT_MIGRATION = (ROOT / "database" / "migrations" / "20261214_event_workflow_sociates_import.sql").read_text(encoding="utf-8")
EVENTS_JS = (ROOT / "app" / "static" / "js" / "events.js").read_text(encoding="utf-8")
EVENTS_HTML = (ROOT / "app" / "templates" / "events.html").read_text(encoding="utf-8")
CORE_ROUTES = (ROOT / "app" / "routes" / "core_management.py").read_text(encoding="utf-8")
CORE_REPOSITORY = (ROOT / "app" / "repositories" / "core_management.py").read_text(encoding="utf-8")
COMPOSE = (ROOT / "compose.yaml").read_text(encoding="utf-8")
ENV_EXAMPLE = (ROOT / ".env.example").read_text(encoding="utf-8")


class CoreBackendRepairSqlArtifactTests(unittest.TestCase):
    def test_legacy_columns_keep_read_aliases_and_rebuild_checks_trusted(self):
        self.assertIn("sp_rename N'dbo.EventTypes.TypeName',N'EventTypeName',N'COLUMN'", ALIGN)
        self.assertIn("ALTER TABLE dbo.EventTypes ADD TypeName AS EventTypeName", ALIGN)
        self.assertIn("sp_rename N'dbo.Equipment.TotalQuantity',N'Quantity',N'COLUMN'", ALIGN)
        self.assertIn("ALTER TABLE dbo.Equipment ADD TotalQuantity AS Quantity", ALIGN)
        self.assertIn("WITH CHECK ADD CONSTRAINT CK_Equipment_Quantity", ALIGN)
        self.assertNotRegex(ALIGN, r"(?im)^\s*(DROP\s+(TABLE|DATABASE)|TRUNCATE\s+TABLE)")

    def test_a07_definitions_are_restored_after_a03(self):
        self.assertIn("ALTER PROCEDURE dbo.sp_AllocateHall", RESTORE_A07)
        self.assertIn("ALTER PROCEDURE dbo.sp_ReviewEvent", RESTORE_A07)
        steps = [
            ":r $(MigrationRoot)/migrations/20261208_legacy_core_column_alignment.sql",
            ":r $(MigrationRoot)/schema/03_core_management.sql",
            ":r $(MigrationRoot)/migrations/20261208_restore_a07_core_procedures.sql",
            ":r $(MigrationRoot)/security/03_core_management_app_permissions.sql",
            ":r $(MigrationRoot)/schema/11_reporting.sql",
            ":r $(MigrationRoot)/security/11_reporting_app_permissions.sql",
        ]
        positions = [REPAIR.index(step) for step in steps]
        self.assertEqual(positions, sorted(positions))
        self.assertIn("BEGIN TRANSACTION", REPAIR)
        self.assertIn("COMMIT TRANSACTION", REPAIR)
        self.assertIn("usp_Audit_ResolveContext", REPAIR)

    def test_my_club_equipment_allocations_are_scoped_and_least_privilege(self):
        self.assertIn("ALTER PROCEDURE dbo.usp_EquipmentAllocation_List", CORE_SCHEMA)
        self.assertIn("m.ClubID=e.ClubID", CORE_SCHEMA)
        self.assertIn("GRANT EXECUTE ON dbo.usp_EquipmentAllocation_List TO SocietasAppRole", CORE_PERMISSIONS)
        self.assertIn("DB_NAME() <> N'Societas_Import'", MY_CLUB_MIGRATION)
        self.assertNotRegex(MY_CLUB_MIGRATION, r"(?im)^\s*(DROP\s+(TABLE|DATABASE)|TRUNCATE\s+TABLE)")

    def test_event_submission_keeps_server_authorization_and_reports_eligibility(self):
        self.assertIn("AS CanSubmit", CORE_SCHEMA)
        self.assertIn("e.CreatedByUserID=@ActorUserID", CORE_SCHEMA)
        self.assertIn("r.RoleName=N'Club Representative'", CORE_SCHEMA)
        self.assertIn("m.MembershipType=N'Representative'", CORE_SCHEMA)
        self.assertIn("e.Status=N'Draft'", CORE_SCHEMA)
        # Draft submission stays visible when older deployed list procedures
        # omit the advisory CanSubmit field. The submit API/SQL procedure owns
        # authorization and the seven-day business rule.
        self.assertIn('if (status === "Draft")', EVENTS_JS)
        self.assertIn('api(`/api/events/${event.EventID}/submit`, "POST", {})', EVENTS_JS)
        save_draft = CORE_SCHEMA.split("ALTER PROCEDURE dbo.usp_Event_SaveDraft", 1)[1].split("ALTER PROCEDURE dbo.usp_Event_Submit", 1)[0]
        submit = CORE_SCHEMA.split("ALTER PROCEDURE dbo.usp_Event_Submit", 1)[1].split("ALTER PROCEDURE dbo.usp_Event_Cancel", 1)[0]
        self.assertNotIn("DATEADD(DAY,7", save_draft)
        self.assertIn("IF @CreatedByUserID<>@ActorUserID", submit)
        self.assertIn("@Status<>N'Draft'", submit)
        self.assertIn("52383", submit)
        self.assertIn("DATEADD(DAY,7", submit)
        self.assertIn("52388", submit)
        self.assertIn('name="eventTypeId" id="event-type-id"', EVENTS_HTML)
        self.assertNotIn('name="clubId"', EVENTS_HTML)
        self.assertIn('api("/api/my-club")', EVENTS_JS)
        self.assertIn('api("/api/event-types")', EVENTS_JS)
        self.assertIn("EventTypeID,EventTypeName,Description,IsActive", CORE_SCHEMA)
        self.assertIn('"usp_Club_RepresentativeCurrent"', CORE_REPOSITORY)
        self.assertIn("_event_payload(club_id=club_id)", CORE_ROUTES)
        self.assertIn("USE Sociates_Import;", CORE_PERMISSIONS)
        self.assertIn("GRANT EXECUTE ON dbo.usp_Club_RepresentativeCurrent TO SocietasAppRole", CORE_PERMISSIONS)
        self.assertIn("DATABASE=${DB_NAME:-Sociates_Import}", COMPOSE)
        self.assertIn("DB_NAME=Sociates_Import", ENV_EXAMPLE)
        self.assertIn("DB_NAME()<>N'Societas'", EVENT_SUBMIT_MIGRATION)
        self.assertIn("BackupVerified", EVENT_SUBMIT_MIGRATION)
        self.assertNotRegex(EVENT_SUBMIT_MIGRATION, r"(?im)^\s*(DROP\s+(TABLE|DATABASE)|TRUNCATE\s+TABLE)")
        self.assertIn("USE Sociates_Import", EVENT_SUBMIT_IMPORT_MIGRATION)
        self.assertIn("DB_NAME()<>N'Sociates_Import'", EVENT_SUBMIT_IMPORT_MIGRATION)
        self.assertIn("DATEADD(DAY,7", EVENT_SUBMIT_IMPORT_MIGRATION)
        self.assertIn("BackupVerified", EVENT_SUBMIT_IMPORT_MIGRATION)
        self.assertNotRegex(EVENT_SUBMIT_IMPORT_MIGRATION, r"(?im)^\s*(DROP\s+(TABLE|DATABASE)|TRUNCATE\s+TABLE)")


if __name__ == "__main__":
    unittest.main()

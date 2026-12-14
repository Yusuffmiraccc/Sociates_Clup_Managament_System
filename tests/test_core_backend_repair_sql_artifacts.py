from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
ALIGN = (ROOT / "database" / "migrations" / "20261208_legacy_core_column_alignment.sql").read_text(encoding="utf-8")
RESTORE_A07 = (ROOT / "database" / "migrations" / "20261208_restore_a07_core_procedures.sql").read_text(encoding="utf-8")
REPAIR = (ROOT / "database" / "migrations" / "20261208_core_backend_repair.sql").read_text(encoding="utf-8")
CORE_SCHEMA = (ROOT / "database" / "schema" / "03_core_management.sql").read_text(encoding="utf-8")
CORE_PERMISSIONS = (ROOT / "database" / "security" / "03_core_management_app_permissions.sql").read_text(encoding="utf-8")
MY_CLUB_MIGRATION = (ROOT / "database" / "migrations" / "20261213_my_club_equipment_allocations.sql").read_text(encoding="utf-8")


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


if __name__ == "__main__":
    unittest.main()

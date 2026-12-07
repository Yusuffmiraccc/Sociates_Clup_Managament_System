"""Structural checks for A11 SQL assets; these do not replace SQL Server acceptance."""

from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
SCHEMA = (ROOT / "database" / "schema" / "11_reporting.sql").read_text(encoding="utf-8")
PERMISSIONS = (ROOT / "database" / "security" / "11_reporting_app_permissions.sql").read_text(encoding="utf-8")
SETUP = (ROOT / "scripts" / "setup_database.ps1").read_text(encoding="utf-8")
METADATA_TEST = (ROOT / "database" / "tests" / "11_verify_reporting_metadata.sql").read_text(encoding="utf-8")
LIVE_TEST = (ROOT / "tests" / "test_reporting_live_sqlserver.py").read_text(encoding="utf-8")


class ReportingSqlArtifactTests(unittest.TestCase):
    def test_four_views_and_filtered_procedures_are_defined(self):
        for name in (
            "vw_ReportHallUsage", "vw_ReportClubEvents", "vw_ReportBudgetExpenses", "vw_ReportEquipmentUsage",
            "usp_Report_HallUsage", "usp_Report_ClubEvents", "usp_Report_BudgetExpenses", "usp_Report_EquipmentUsage",
        ):
            with self.subTest(name=name):
                self.assertIn(name, SCHEMA)
                self.assertIn(name, PERMISSIONS)

    def test_budget_summary_uses_existing_budget_rule_and_separates_payments(self):
        self.assertIn("dbo.fn_ClubAvailableBudget", SCHEMA)
        self.assertIn("er.Status=N'Approved'", SCHEMA)
        self.assertIn("PaymentByExpense", SCHEMA)
        self.assertIn("ApprovedUnpaidAmount", SCHEMA)
        self.assertIn("PaidAmount", SCHEMA)
        self.assertIn("NOT EXISTS(SELECT 1 FROM dbo.ClubBudgets b WHERE b.ClubID=c.ClubID AND b.AcademicYear=@AcademicYear)", SCHEMA)

    def test_counts_and_cancelled_allocation_semantics_are_explicit(self):
        self.assertIn("COUNT(DISTINCT CASE WHEN Status IN(N'Registered',N'Attended') THEN UserID END)", SCHEMA)
        self.assertIn("Status=N'Attended'", SCHEMA)
        self.assertIn("AllocationStatus=N'Cancelled'", SCHEMA)
        self.assertIn("ScheduledUsageMinutes", SCHEMA)
        self.assertIn("ActiveAllocatedQuantity", SCHEMA)
        self.assertIn("CancelledAllocationQuantity", SCHEMA)

    def test_app_role_gets_procedure_execution_not_direct_view_select(self):
        self.assertNotIn("GRANT SELECT", PERMISSIONS.upper())
        self.assertEqual(PERMISSIONS.upper().count("GRANT EXECUTE"), 4)
        self.assertEqual(SCHEMA.count("EXEC dbo.usp_Report_AssertActor @ActorUserID;"), 4)

    def test_report_projection_avoids_wildcard_column_reads(self):
        self.assertNotIn("SELECT *", SCHEMA.upper())
        self.assertNotIn("SELECT V.*", SCHEMA.upper())

    def test_fresh_database_setup_runs_a11_after_its_sources(self):
        ordered = (
            "database/schema/06_budget_finance.sql",
            "database/schema/07_personal_rules_k5_k10.sql",
            "database/schema/10_audit_logs.sql",
            "database/schema/11_reporting.sql",
            "database/security/11_reporting_app_permissions.sql",
        )
        offsets = [SETUP.index(path) for path in ordered]
        self.assertEqual(offsets, sorted(offsets))

    def test_metadata_acceptance_script_is_locked_to_disposable_database(self):
        self.assertIn(":ON ERROR EXIT", METADATA_TEST)
        self.assertIn("IF DB_NAME() <> N'Societas_A11_Test'", METADATA_TEST)
        self.assertIn("THROW 52179", METADATA_TEST)
        self.assertNotIn("USE Societas;", METADATA_TEST)

    def test_live_acceptance_requires_and_rechecks_exact_test_database(self):
        self.assertIn("SOCIETAS_A11_TEST_CONNECTION", LIVE_TEST)
        self.assertIn('cursor.execute("SELECT DB_NAME()")', LIVE_TEST)
        self.assertIn('if active_database != "Societas_A11_Test":', LIVE_TEST)
        self.assertIn('self.assertEqual(cursor.fetchone()[0], "Societas_A11_Test")', LIVE_TEST)
        self.assertIn("self._assert_test_database(cursor)", LIVE_TEST)


if __name__ == "__main__":
    unittest.main()

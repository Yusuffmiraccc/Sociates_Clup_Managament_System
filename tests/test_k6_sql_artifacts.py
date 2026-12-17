import pathlib
import re
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
CORE_SQL = (ROOT / "database/schema/03_core_management.sql").read_text(encoding="utf-8")
K5_K10_SQL = (ROOT / "database/schema/07_personal_rules_k5_k10.sql").read_text(encoding="utf-8")


def procedure_body(sql, name):
    match = re.search(
        rf"(?:ALTER|CREATE OR ALTER) PROCEDURE dbo\.{re.escape(name)}\b(.*?)\nGO",
        sql,
        flags=re.IGNORECASE | re.DOTALL,
    )
    if not match:
        raise AssertionError(f"Procedure dbo.{name} not found")
    return match.group(1)


class K6SqlArtifactTests(unittest.TestCase):
    def test_passive_club_is_not_filtered_from_representative_clubs(self):
        body = procedure_body(CORE_SQL, "usp_Club_RepresentativeCurrent")
        self.assertIn("m.IsActive = 1", body)
        self.assertIn("m.MembershipType = N'Representative'", body)
        self.assertNotRegex(body, r"c\.IsActive\s*=\s*1")

    def test_passive_club_does_not_block_event_draft_creation(self):
        body = procedure_body(CORE_SQL, "usp_Event_SaveDraft")
        self.assertIn("m.IsActive=1", body)
        self.assertIn("r.RoleName=N'Club Representative'", body)
        self.assertNotRegex(body, r"c\.IsActive\s*=\s*1")

    def test_passive_club_does_not_block_submission_of_owned_draft(self):
        body = procedure_body(CORE_SQL, "usp_Event_Submit")
        self.assertIn("IsActive=1 AND MembershipType=N'Representative'", body)
        self.assertNotRegex(body, r"c\.IsActive\s*=\s*1")

    def test_approval_remains_guarded_by_database_trigger(self):
        self.assertRegex(K5_K10_SQL, r"i\.Status=N'Approved' AND c\.IsActive=0")
        self.assertRegex(K5_K10_SQL, r"i\.Status=N'Approved' AND i\.StartDateTime>=i\.EndDateTime")
        self.assertIn("ha.EventID=i.EventID AND ha.AllocationStatus=N'Active'", K5_K10_SQL)
        self.assertIn("h.HallID=ha.HallID AND h.IsActive=1", K5_K10_SQL)


if __name__ == "__main__":
    unittest.main()

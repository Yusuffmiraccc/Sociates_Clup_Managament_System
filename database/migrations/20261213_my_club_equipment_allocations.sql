/* Add the read-only equipment allocation listing used by the My Club screen.
   Apply only after verifying the active target is Societas_Import. */
IF DB_NAME() <> N'Societas_Import'
    THROW 52399, N'This migration is restricted to Societas_Import.', 1;
GO

IF OBJECT_ID(N'dbo.usp_EquipmentAllocation_List',N'P') IS NULL
    EXEC(N'CREATE PROCEDURE dbo.usp_EquipmentAllocation_List AS RETURN 0;');
GO

ALTER PROCEDURE dbo.usp_EquipmentAllocation_List @ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1)
  THROW 52372,N'Aktif kullanıcı bulunamadı.',1;
 SELECT ea.EquipmentAllocationID,ea.EventID,e.ClubID,c.ClubName,e.Title,e.StartDateTime,e.EndDateTime,
        ea.EquipmentID,eq.EquipmentName,ea.Quantity,ea.AllocationStatus
 FROM dbo.EquipmentAllocations ea
 JOIN dbo.Events e ON e.EventID=ea.EventID
 JOIN dbo.Clubs c ON c.ClubID=e.ClubID
 JOIN dbo.Equipment eq ON eq.EquipmentID=ea.EquipmentID
 WHERE EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID
              WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Student Affairs Coordinator')
    OR (EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID
               WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Club Representative')
        AND EXISTS(SELECT 1 FROM dbo.ClubMemberships m
                   WHERE m.UserID=@ActorUserID AND m.ClubID=e.ClubID AND m.IsActive=1
                     AND m.MembershipType=N'Representative'))
 ORDER BY e.StartDateTime DESC,ea.EquipmentAllocationID DESC;
END;
GO

GRANT EXECUTE ON dbo.usp_EquipmentAllocation_List TO SocietasAppRole;
GO

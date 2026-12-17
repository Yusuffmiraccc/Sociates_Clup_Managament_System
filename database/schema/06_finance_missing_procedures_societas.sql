USE [Societas];
GO

IF OBJECT_ID(N'dbo.usp_ClubBudget_ClubList', N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_ClubBudget_ClubList AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_ClubBudget_ClubList
    @ActorUserID INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS
    (
        SELECT 1 FROM dbo.Users u
        JOIN dbo.UserRoles ur ON ur.UserID=u.UserID
        JOIN dbo.Roles r ON r.RoleID=ur.RoleID
        WHERE u.UserID=@ActorUserID AND u.IsActive=1
          AND r.RoleName=N'Financial Officer'
    )
        THROW 52001, N'Kulüp bütçesi atamak için finans yöneticisi yetkisi gerekir.', 1;
    SELECT ClubID, ClubName FROM dbo.Clubs WHERE IsActive=1 ORDER BY ClubName;
END;
GO

IF OBJECT_ID(N'dbo.usp_ExpenseRequest_EventList', N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_ExpenseRequest_EventList AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_ExpenseRequest_EventList
    @ActorUserID INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS
    (
        SELECT 1 FROM dbo.Users u
        JOIN dbo.UserRoles ur ON ur.UserID=u.UserID
        JOIN dbo.Roles r ON r.RoleID=ur.RoleID
        WHERE u.UserID=@ActorUserID AND u.IsActive=1
          AND r.RoleName=N'Club Representative'
    )
        THROW 52001, N'Etkinlik gider talebi oluşturmak için kulüp temsilcisi yetkisi gerekir.', 1;
    IF NOT EXISTS
    (
        SELECT 1 FROM dbo.ClubMemberships cm
        WHERE cm.UserID=@ActorUserID AND cm.IsActive=1 AND cm.MembershipType=N'Representative'
    )
        THROW 52001, N'Aktif kulüp temsilciliği bulunamadı.', 1;
    SELECT e.EventID,e.ClubID,e.Title,e.StartDateTime,e.Status
    FROM dbo.Events e
    JOIN dbo.ClubMemberships cm ON cm.ClubID=e.ClubID
      AND cm.UserID=@ActorUserID AND cm.IsActive=1 AND cm.MembershipType=N'Representative'
    WHERE e.Status=N'Approved'
    ORDER BY e.StartDateTime DESC,e.EventID DESC;
END;
GO


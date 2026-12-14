/*
  Replaces the A03 event list/submit procedures with explicit submit eligibility
  and diagnostic SQL error codes. No data rows are inserted, updated or deleted
  by this migration.

  Apply only after the project owner/DBA confirms Societas as the canonical app
  database, a fresh backup is verified, and the migration is reviewed against
  the live procedure definitions. This script intentionally targets Societas;
  it must not be run against Societas_Import or any other database.
  Invoke with sqlcmd -b -v BackupVerified=1. Do not run from the application.
*/
:ON ERROR EXIT
USE Societas;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME()<>N'Societas'
    THROW 52860,N'Event submit migration stopped outside Societas.',1;
IF TRY_CONVERT(bit,'$(BackupVerified)') IS NULL OR TRY_CONVERT(bit,'$(BackupVerified)')<>1
    THROW 52861,N'Verified backup acknowledgement is required.',1;
IF OBJECT_ID(N'dbo.usp_Event_List',N'P') IS NULL
 OR OBJECT_ID(N'dbo.usp_Event_Submit',N'P') IS NULL
 OR OBJECT_ID(N'dbo.Events',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Users',N'U') IS NULL
 OR OBJECT_ID(N'dbo.ClubMemberships',N'U') IS NULL
 OR OBJECT_ID(N'dbo.UserRoles',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Roles',N'U') IS NULL
    THROW 52862,N'Event submit migration prerequisites are missing.',1;
BEGIN TRANSACTION;
GO
ALTER PROCEDURE dbo.usp_Event_List @ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1)
  THROW 52330,N'Aktif kullanıcı bulunamadı.',1;
 SELECT e.EventID,e.ClubID,c.ClubName,e.EventTypeID,t.EventTypeName,e.CreatedByUserID,e.Title,e.Description,e.StartDateTime,e.EndDateTime,e.ExpectedParticipants,e.Status,e.ReviewedByUserID,e.ReviewedAt,e.ReviewNote,
  CONVERT(bit,CASE WHEN e.Status=N'Draft' AND e.CreatedByUserID=@ActorUserID AND EXISTS(
   SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID
   JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
   WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=e.ClubID AND m.IsActive=1
    AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative')
   THEN 1 ELSE 0 END) AS CanSubmit
 FROM dbo.Events e JOIN dbo.Clubs c ON c.ClubID=e.ClubID JOIN dbo.EventTypes t ON t.EventTypeID=e.EventTypeID
 WHERE e.Status=N'Approved'
  OR EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Student Affairs Coordinator')
  OR EXISTS(SELECT 1 FROM dbo.ClubMemberships m WHERE m.ClubID=e.ClubID AND m.UserID=@ActorUserID AND m.IsActive=1)
 ORDER BY e.StartDateTime DESC,e.EventID DESC;
END;
GO
ALTER PROCEDURE dbo.usp_Event_Submit @EventID int,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 BEGIN TRANSACTION;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WITH(UPDLOCK,HOLDLOCK) WHERE UserID=@ActorUserID AND IsActive=1)
  THROW 52382,N'Oturum kullanıcısı bulunamadı veya etkin değil.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID
  WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Club Representative')
  THROW 52383,N'Başvuru göndermek için kulüp temsilcisi rolü gerekli.',1;
 DECLARE @ClubID int,@CreatedByUserID int,@Status nvarchar(20),@StartDateTime datetime2(0);
 SELECT @ClubID=ClubID,@CreatedByUserID=CreatedByUserID,@Status=Status,@StartDateTime=StartDateTime
  FROM dbo.Events WITH(UPDLOCK,HOLDLOCK) WHERE EventID=@EventID;
 IF @ClubID IS NULL THROW 52384,N'Etkinlik bulunamadı.',1;
 IF @CreatedByUserID<>@ActorUserID THROW 52385,N'Etkinlik taslağını yalnızca oluşturan kullanıcı gönderebilir.',1;
 IF @Status<>N'Draft' THROW 52386,N'Yalnızca taslak etkinlik başvuruya gönderilebilir.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.ClubMemberships WITH(UPDLOCK,HOLDLOCK)
  WHERE ClubID=@ClubID AND UserID=@ActorUserID AND IsActive=1 AND MembershipType=N'Representative')
  THROW 52383,N'Başvuru göndermek için kulüpte aktif temsilci üyeliği gerekli.',1;
 IF @StartDateTime<DATEADD(DAY,7,SYSDATETIME())
  THROW 52388,N'Etkinlik başvurusu, başlangıç tarihinden en az 7 gün önce gönderilmelidir.',1;
 UPDATE dbo.Events SET Status=N'Submitted'
  WHERE EventID=@EventID AND ClubID=@ClubID AND CreatedByUserID=@ActorUserID AND Status=N'Draft'
   AND StartDateTime>=DATEADD(DAY,7,SYSDATETIME());
 IF @@ROWCOUNT=0 THROW 52387,N'Etkinlik başvurusu eşzamanlı bir değişiklik nedeniyle gönderilemedi.',1;
 COMMIT TRANSACTION;
 SELECT EventID,Status FROM dbo.Events WHERE EventID=@EventID;
END;
GO
IF OBJECT_DEFINITION(OBJECT_ID(N'dbo.usp_Event_List',N'P')) NOT LIKE N'%AS CanSubmit%'
 OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.usp_Event_Submit',N'P')) NOT LIKE N'%DATEADD(DAY,7%'
 OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.usp_Event_Submit',N'P')) NOT LIKE N'%52388%'
BEGIN
 ROLLBACK TRANSACTION;
 THROW 52864,N'Event procedure definition validation failed; migration rolled back.',1;
END;
IF NOT EXISTS(SELECT 1 FROM sys.database_permissions p
 JOIN sys.objects o ON o.object_id=p.major_id
 WHERE p.grantee_principal_id=DATABASE_PRINCIPAL_ID(N'SocietasAppRole')
  AND p.permission_name=N'EXECUTE' AND p.state_desc=N'GRANT'
  AND o.object_id=OBJECT_ID(N'dbo.usp_Event_List'))
 OR NOT EXISTS(SELECT 1 FROM sys.database_permissions p
 JOIN sys.objects o ON o.object_id=p.major_id
 WHERE p.grantee_principal_id=DATABASE_PRINCIPAL_ID(N'SocietasAppRole')
  AND p.permission_name=N'EXECUTE' AND p.state_desc=N'GRANT'
  AND o.object_id=OBJECT_ID(N'dbo.usp_Event_Submit'))
BEGIN
 ROLLBACK TRANSACTION;
 THROW 52863,N'Existing application EXECUTE grants were not preserved; migration rolled back.',1;
END;
COMMIT TRANSACTION;
GO

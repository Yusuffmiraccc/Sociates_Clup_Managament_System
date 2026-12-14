/*
  Updates the event list/submit procedures in the explicitly requested
  Sociates_Import database. It performs no row-level data writes.

  Requires a verified backup and DBA confirmation that this is the intended
  application database. Invoke with sqlcmd -b -v BackupVerified=1. The
  transaction and target guard are intentional; do not run in another DB.
*/
:ON ERROR EXIT
USE Sociates_Import;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME()<>N'Sociates_Import'
    THROW 52870,N'Event workflow migration stopped outside Sociates_Import.',1;
IF TRY_CONVERT(bit,'$(BackupVerified)') IS NULL OR TRY_CONVERT(bit,'$(BackupVerified)')<>1
    THROW 52871,N'Verified backup acknowledgement is required.',1;
IF OBJECT_ID(N'dbo.usp_Event_List',N'P') IS NULL
 OR OBJECT_ID(N'dbo.usp_Event_Submit',N'P') IS NULL
 OR OBJECT_ID(N'dbo.usp_EventType_List',N'P') IS NULL
 OR OBJECT_ID(N'dbo.usp_Event_SaveDraft',N'P') IS NULL
 OR OBJECT_ID(N'dbo.Events',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Users',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Clubs',N'U') IS NULL
 OR OBJECT_ID(N'dbo.EventTypes',N'U') IS NULL
 OR OBJECT_ID(N'dbo.ClubMemberships',N'U') IS NULL
 OR OBJECT_ID(N'dbo.UserRoles',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Roles',N'U') IS NULL
 OR OBJECT_ID(N'dbo.usp_Club_RepresentativeCurrent',N'P') IS NULL
 OR DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL
    THROW 52872,N'Event workflow migration prerequisites are missing.',1;
IF COL_LENGTH(N'dbo.Events',N'StartDateTime') IS NULL
 OR COL_LENGTH(N'dbo.Events',N'CreatedByUserID') IS NULL
 OR COL_LENGTH(N'dbo.EventTypes',N'EventTypeID') IS NULL
 OR COL_LENGTH(N'dbo.EventTypes',N'EventTypeName') IS NULL
    THROW 52875,N'Event workflow migration found an incompatible database schema.',1;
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
 IF NOT EXISTS(SELECT 1 FROM dbo.UserRoles ur WITH(UPDLOCK,HOLDLOCK) JOIN dbo.Roles r ON r.RoleID=ur.RoleID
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
GRANT EXECUTE ON dbo.usp_Event_List TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Event_Submit TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Club_RepresentativeCurrent TO SocietasAppRole;
IF OBJECT_DEFINITION(OBJECT_ID(N'dbo.usp_Event_List',N'P')) NOT LIKE N'%AS CanSubmit%'
 OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.usp_Event_Submit',N'P')) NOT LIKE N'%DATEADD(DAY,7%'
 OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.usp_Event_Submit',N'P')) NOT LIKE N'%52388%'
BEGIN
 ROLLBACK TRANSACTION;
 THROW 52873,N'Event workflow procedure validation failed; migration rolled back.',1;
END;
IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL
 OR NOT EXISTS(SELECT 1 FROM sys.database_permissions p JOIN sys.objects o ON o.object_id=p.major_id
  WHERE p.grantee_principal_id=DATABASE_PRINCIPAL_ID(N'SocietasAppRole') AND p.permission_name=N'EXECUTE'
   AND p.state_desc=N'GRANT' AND o.object_id=OBJECT_ID(N'dbo.usp_Event_List'))
 OR NOT EXISTS(SELECT 1 FROM sys.database_permissions p JOIN sys.objects o ON o.object_id=p.major_id
  WHERE p.grantee_principal_id=DATABASE_PRINCIPAL_ID(N'SocietasAppRole') AND p.permission_name=N'EXECUTE'
   AND p.state_desc=N'GRANT' AND o.object_id=OBJECT_ID(N'dbo.usp_Event_Submit'))
 OR NOT EXISTS(SELECT 1 FROM sys.database_permissions p JOIN sys.objects o ON o.object_id=p.major_id
  WHERE p.grantee_principal_id=DATABASE_PRINCIPAL_ID(N'SocietasAppRole') AND p.permission_name=N'EXECUTE'
   AND p.state_desc=N'GRANT' AND o.object_id=OBJECT_ID(N'dbo.usp_Club_RepresentativeCurrent'))
BEGIN
 ROLLBACK TRANSACTION;
 THROW 52874,N'Existing application execute grants are missing; migration rolled back.',1;
END;
COMMIT TRANSACTION;
GO

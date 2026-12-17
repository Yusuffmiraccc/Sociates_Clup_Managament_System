/*
  K6 workflow adjustment for an existing Societas database.
  Run sqlcmd with -b -v BackupVerified=1 while explicitly connected to the
  intended database. This script alters two procedures only; it does not
  change data, permissions, tables, or the K6 approval trigger.
*/
:ON ERROR EXIT
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF TRY_CONVERT(bit,'$(BackupVerified)') IS NULL OR TRY_CONVERT(bit,'$(BackupVerified)')<>1
    THROW 52880,N'Verified backup acknowledgement is required for the K6 workflow migration.',1;
IF OBJECT_ID(N'dbo.Clubs',N'U') IS NULL
 OR OBJECT_ID(N'dbo.ClubMemberships',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Users',N'U') IS NULL
 OR OBJECT_ID(N'dbo.UserRoles',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Roles',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Events',N'U') IS NULL
 OR OBJECT_ID(N'dbo.usp_Club_RepresentativeCurrent',N'P') IS NULL
 OR OBJECT_ID(N'dbo.usp_Event_SaveDraft',N'P') IS NULL
 OR OBJECT_ID(N'dbo.trg_Events_Enforce_A07',N'TR') IS NULL
    THROW 52881,N'K6 migration prerequisites are missing in the selected database.',1;
IF OBJECTPROPERTY(OBJECT_ID(N'dbo.trg_Events_Enforce_A07'),N'ExecIsTriggerDisabled')<>0
    THROW 52882,N'K6 event enforcement trigger is disabled; migration stopped.',1;
IF OBJECT_DEFINITION(OBJECT_ID(N'dbo.trg_Events_Enforce_A07')) NOT LIKE N'%c.IsActive=0%'
 OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.trg_Events_Enforce_A07')) NOT LIKE N'%StartDateTime>=i.EndDateTime%'
 OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.trg_Events_Enforce_A07')) NOT LIKE N'%AllocationStatus=N''Active''%'
    THROW 52883,N'K6 approval enforcement is not present in the selected database.',1;
BEGIN TRANSACTION;
GO

ALTER PROCEDURE dbo.usp_Event_SaveDraft
    @EventID int=NULL,
    @ClubID int,
    @EventTypeID int,
    @ActorUserID int,
    @Title nvarchar(160),
    @Description nvarchar(2000)=NULL,
    @StartDateTime datetime2(0),
    @EndDateTime datetime2(0),
    @ExpectedParticipants int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @StartDateTime>=@EndDateTime OR @ExpectedParticipants<1
       OR NULLIF(LTRIM(RTRIM(@Title)),N'') IS NULL
        THROW 52331,N'Etkinlik bilgileri veya tarih aralığı geçersiz.',1;
    IF NOT EXISTS
    (
        SELECT 1
        FROM dbo.Users u
        JOIN dbo.ClubMemberships m ON m.UserID=u.UserID
        JOIN dbo.Clubs c ON c.ClubID=m.ClubID
        JOIN dbo.UserRoles ur ON ur.UserID=u.UserID
        JOIN dbo.Roles r ON r.RoleID=ur.RoleID
        WHERE u.UserID=@ActorUserID AND u.IsActive=1
          AND m.ClubID=@ClubID AND m.IsActive=1
          AND m.MembershipType=N'Representative'
          AND r.RoleName=N'Club Representative'
    )
        THROW 52332,N'Etkinlik yalnızca temsilcisi olduğunuz kulüp için düzenlenebilir.',1;
    IF NOT EXISTS(SELECT 1 FROM dbo.EventTypes WHERE EventTypeID=@EventTypeID AND IsActive=1)
        THROW 52333,N'Etkinlik türü bulunamadı veya pasif.',1;

    IF @EventID IS NULL
        INSERT dbo.Events(ClubID,EventTypeID,CreatedByUserID,Title,Description,StartDateTime,EndDateTime,ExpectedParticipants,Status)
        VALUES(@ClubID,@EventTypeID,@ActorUserID,LTRIM(RTRIM(@Title)),@Description,@StartDateTime,@EndDateTime,@ExpectedParticipants,N'Draft');
    ELSE
    BEGIN
        UPDATE dbo.Events
        SET EventTypeID=@EventTypeID,Title=LTRIM(RTRIM(@Title)),Description=@Description,
            StartDateTime=@StartDateTime,EndDateTime=@EndDateTime,ExpectedParticipants=@ExpectedParticipants
        WHERE EventID=@EventID AND ClubID=@ClubID AND CreatedByUserID=@ActorUserID AND Status=N'Draft';
        IF @@ROWCOUNT=0 THROW 52334,N'Yalnızca kendi taslak etkinliğinizi düzenleyebilirsiniz.',1;
    END;

    SELECT EventID,ClubID,EventTypeID,CreatedByUserID,Title,Description,StartDateTime,EndDateTime,ExpectedParticipants,Status
    FROM dbo.Events WHERE EventID=COALESCE(@EventID,CONVERT(int,SCOPE_IDENTITY()));
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Club_RepresentativeCurrent
    @ActorUserID int
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1)
        THROW 52380,N'Aktif kullanıcı bulunamadı.',1;
    IF NOT EXISTS
    (
        SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID
        WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Club Representative'
    )
        THROW 52381,N'Kulüp temsilcisi rolü gerekli.',1;

    SELECT c.ClubID,c.ClubName,c.IsActive
    FROM dbo.Clubs c
    JOIN dbo.ClubMemberships m ON m.ClubID=c.ClubID
    WHERE m.UserID=@ActorUserID AND m.IsActive=1
      AND m.MembershipType=N'Representative'
    ORDER BY c.ClubName;
END;
GO

IF OBJECT_DEFINITION(OBJECT_ID(N'dbo.usp_Event_SaveDraft')) LIKE N'%c.IsActive=1%'
 OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.usp_Club_RepresentativeCurrent')) LIKE N'%c.IsActive = 1%'
 OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.usp_Club_RepresentativeCurrent')) LIKE N'%c.IsActive=1%'
BEGIN
    ROLLBACK TRANSACTION;
    THROW 52884,N'K6 passive-club workflow validation failed; migration rolled back.',1;
END;
COMMIT TRANSACTION;
GO

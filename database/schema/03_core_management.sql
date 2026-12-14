/* A01-A04 core baseline. Run after schema/01 and seed/02, before A05-A09.
   Additive/idempotent for known schema; incompatible existing objects fail explicitly. */
USE Societas_Import;
GO
SET XACT_ABORT ON;
IF OBJECT_ID(N'dbo.Users',N'U') IS NULL OR OBJECT_ID(N'dbo.Roles',N'U') IS NULL
 OR OBJECT_ID(N'dbo.UserRoles',N'U') IS NULL OR OBJECT_ID(N'dbo.Clubs',N'U') IS NULL
 OR OBJECT_ID(N'dbo.ClubMemberships',N'U') IS NULL
 THROW 52300,N'Run user and club baseline scripts before 03_core_management.sql.',1;
GO

IF OBJECT_ID(N'dbo.EventTypes',N'U') IS NULL
BEGIN
 CREATE TABLE dbo.EventTypes(
  EventTypeID int IDENTITY(1,1) NOT NULL CONSTRAINT PK_EventTypes PRIMARY KEY,
  EventTypeName nvarchar(100) NOT NULL CONSTRAINT UQ_EventTypes_Name UNIQUE,
  Description nvarchar(500) NULL,
  IsActive bit NOT NULL CONSTRAINT DF_EventTypes_IsActive DEFAULT(1),
  CreatedAt datetime2(0) NOT NULL CONSTRAINT DF_EventTypes_CreatedAt DEFAULT(SYSDATETIME())
 );
END
ELSE IF COL_LENGTH(N'dbo.EventTypes',N'EventTypeID') IS NULL OR COL_LENGTH(N'dbo.EventTypes',N'EventTypeName') IS NULL OR COL_LENGTH(N'dbo.EventTypes',N'IsActive') IS NULL
 THROW 52301,N'Existing dbo.EventTypes schema is incompatible with the baseline.',1;
GO

IF OBJECT_ID(N'dbo.Events',N'U') IS NULL
BEGIN
 CREATE TABLE dbo.Events(
  EventID int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Events PRIMARY KEY,
  ClubID int NOT NULL, EventTypeID int NOT NULL, CreatedByUserID int NOT NULL,
  Title nvarchar(160) NOT NULL, Description nvarchar(2000) NULL,
  StartDateTime datetime2(0) NOT NULL, EndDateTime datetime2(0) NOT NULL,
  ExpectedParticipants int NOT NULL, Status nvarchar(20) NOT NULL CONSTRAINT DF_Events_Status DEFAULT(N'Draft'),
  CreatedAt datetime2(0) NOT NULL CONSTRAINT DF_Events_CreatedAt DEFAULT(SYSDATETIME()),
  ReviewedByUserID int NULL, ReviewedAt datetime2(0) NULL, ReviewNote nvarchar(1000) NULL,
  CONSTRAINT FK_Events_Club FOREIGN KEY(ClubID) REFERENCES dbo.Clubs(ClubID),
  CONSTRAINT FK_Events_Type FOREIGN KEY(EventTypeID) REFERENCES dbo.EventTypes(EventTypeID),
  CONSTRAINT FK_Events_CreatedBy FOREIGN KEY(CreatedByUserID) REFERENCES dbo.Users(UserID),
  CONSTRAINT FK_Events_ReviewedBy FOREIGN KEY(ReviewedByUserID) REFERENCES dbo.Users(UserID),
  CONSTRAINT UQ_Events_Event_Club UNIQUE(EventID,ClubID),
  CONSTRAINT CK_Events_DateRange CHECK(StartDateTime<EndDateTime),
  CONSTRAINT CK_Events_ExpectedParticipants CHECK(ExpectedParticipants>0),
  CONSTRAINT CK_Events_Status CHECK(Status IN(N'Draft',N'Submitted',N'Approved',N'Rejected',N'Cancelled'))
 );
END
ELSE IF COL_LENGTH(N'dbo.Events',N'EventID') IS NULL OR COL_LENGTH(N'dbo.Events',N'ClubID') IS NULL
 OR COL_LENGTH(N'dbo.Events',N'EventTypeID') IS NULL OR COL_LENGTH(N'dbo.Events',N'CreatedByUserID') IS NULL
 OR COL_LENGTH(N'dbo.Events',N'Title') IS NULL OR COL_LENGTH(N'dbo.Events',N'StartDateTime') IS NULL
 OR COL_LENGTH(N'dbo.Events',N'EndDateTime') IS NULL OR COL_LENGTH(N'dbo.Events',N'ExpectedParticipants') IS NULL
 OR COL_LENGTH(N'dbo.Events',N'Status') IS NULL OR COL_LENGTH(N'dbo.Events',N'ReviewedByUserID') IS NULL
 OR COL_LENGTH(N'dbo.Events',N'ReviewedAt') IS NULL OR COL_LENGTH(N'dbo.Events',N'ReviewNote') IS NULL
 THROW 52302,N'Existing dbo.Events schema is incompatible with the baseline.',1;
GO

IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Events') AND name=N'IX_Events_Club_Start_Status')
 CREATE INDEX IX_Events_Club_Start_Status ON dbo.Events(ClubID,StartDateTime,Status) INCLUDE(EndDateTime,Title,ExpectedParticipants);
GO

IF OBJECT_ID(N'dbo.Halls',N'U') IS NULL
BEGIN
 CREATE TABLE dbo.Halls(
  HallID int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Halls PRIMARY KEY,
  HallName nvarchar(150) NOT NULL CONSTRAINT UQ_Halls_Name UNIQUE,
  Capacity int NOT NULL, Location nvarchar(200) NULL,
  IsActive bit NOT NULL CONSTRAINT DF_Halls_IsActive DEFAULT(1),
  CONSTRAINT CK_Halls_Capacity CHECK(Capacity>0)
 );
END
ELSE IF COL_LENGTH(N'dbo.Halls',N'HallID') IS NULL OR COL_LENGTH(N'dbo.Halls',N'HallName') IS NULL OR COL_LENGTH(N'dbo.Halls',N'Capacity') IS NULL OR COL_LENGTH(N'dbo.Halls',N'IsActive') IS NULL
 THROW 52303,N'Existing dbo.Halls schema is incompatible with the baseline.',1;
GO

IF OBJECT_ID(N'dbo.Equipment',N'U') IS NULL
BEGIN
 CREATE TABLE dbo.Equipment(
  EquipmentID int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Equipment PRIMARY KEY,
  EquipmentName nvarchar(150) NOT NULL CONSTRAINT UQ_Equipment_Name UNIQUE,
  Quantity int NOT NULL, OutOfServiceQuantity int NOT NULL CONSTRAINT DF_Equipment_OutOfService DEFAULT(0),
  Description nvarchar(500) NULL, IsActive bit NOT NULL CONSTRAINT DF_Equipment_IsActive DEFAULT(1),
  CONSTRAINT CK_Equipment_Quantity CHECK(Quantity>=0 AND OutOfServiceQuantity>=0 AND OutOfServiceQuantity<=Quantity)
 );
END
ELSE IF COL_LENGTH(N'dbo.Equipment',N'EquipmentID') IS NULL OR COL_LENGTH(N'dbo.Equipment',N'EquipmentName') IS NULL OR COL_LENGTH(N'dbo.Equipment',N'Quantity') IS NULL OR COL_LENGTH(N'dbo.Equipment',N'IsActive') IS NULL
 THROW 52304,N'Existing dbo.Equipment schema is incompatible with the baseline.',1;
GO

IF COL_LENGTH(N'dbo.Equipment',N'OutOfServiceQuantity') IS NULL
 ALTER TABLE dbo.Equipment ADD OutOfServiceQuantity int NOT NULL CONSTRAINT DF_Equipment_OutOfService DEFAULT(0) WITH VALUES;
GO

IF OBJECT_ID(N'dbo.HallAllocations',N'U') IS NULL
BEGIN
 CREATE TABLE dbo.HallAllocations(
  HallAllocationID int IDENTITY(1,1) NOT NULL CONSTRAINT PK_HallAllocations PRIMARY KEY,
  EventID int NOT NULL, HallID int NOT NULL,
  AllocationStatus nvarchar(20) NOT NULL CONSTRAINT DF_HallAllocations_Status DEFAULT(N'Active'),
  AllocatedAt datetime2(0) NOT NULL CONSTRAINT DF_HallAllocations_At DEFAULT(SYSDATETIME()),
  CONSTRAINT FK_HallAllocations_Event FOREIGN KEY(EventID) REFERENCES dbo.Events(EventID),
  CONSTRAINT FK_HallAllocations_Hall FOREIGN KEY(HallID) REFERENCES dbo.Halls(HallID),
  CONSTRAINT CK_HallAllocations_Status CHECK(AllocationStatus IN(N'Active',N'Cancelled'))
 );
END
ELSE IF COL_LENGTH(N'dbo.HallAllocations',N'EventID') IS NULL OR COL_LENGTH(N'dbo.HallAllocations',N'HallID') IS NULL OR COL_LENGTH(N'dbo.HallAllocations',N'AllocationStatus') IS NULL
 THROW 52305,N'Existing dbo.HallAllocations schema is incompatible with the baseline.',1;
GO
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.HallAllocations') AND name=N'UX_HallAllocations_ActiveEvent')
 CREATE UNIQUE INDEX UX_HallAllocations_ActiveEvent ON dbo.HallAllocations(EventID) WHERE AllocationStatus=N'Active';
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.HallAllocations') AND name=N'IX_HallAllocations_Hall_Status')
 CREATE INDEX IX_HallAllocations_Hall_Status ON dbo.HallAllocations(HallID,AllocationStatus,EventID);
GO

IF OBJECT_ID(N'dbo.EquipmentAllocations',N'U') IS NULL
BEGIN
 CREATE TABLE dbo.EquipmentAllocations(
  EquipmentAllocationID int IDENTITY(1,1) NOT NULL CONSTRAINT PK_EquipmentAllocations PRIMARY KEY,
  EventID int NOT NULL, EquipmentID int NOT NULL, Quantity int NOT NULL,
  AllocationStatus nvarchar(20) NOT NULL CONSTRAINT DF_EquipmentAllocations_Status DEFAULT(N'Active'),
  AllocatedAt datetime2(0) NOT NULL CONSTRAINT DF_EquipmentAllocations_At DEFAULT(SYSDATETIME()),
  CONSTRAINT FK_EquipmentAllocations_Event FOREIGN KEY(EventID) REFERENCES dbo.Events(EventID),
  CONSTRAINT FK_EquipmentAllocations_Equipment FOREIGN KEY(EquipmentID) REFERENCES dbo.Equipment(EquipmentID),
  CONSTRAINT CK_EquipmentAllocations_Quantity CHECK(Quantity>0),
  CONSTRAINT CK_EquipmentAllocations_Status CHECK(AllocationStatus IN(N'Active',N'Cancelled'))
 );
END
ELSE IF COL_LENGTH(N'dbo.EquipmentAllocations',N'EventID') IS NULL OR COL_LENGTH(N'dbo.EquipmentAllocations',N'EquipmentID') IS NULL OR COL_LENGTH(N'dbo.EquipmentAllocations',N'Quantity') IS NULL OR COL_LENGTH(N'dbo.EquipmentAllocations',N'AllocationStatus') IS NULL
 THROW 52306,N'Existing dbo.EquipmentAllocations schema is incompatible with the baseline.',1;
GO
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.EquipmentAllocations') AND name=N'IX_EquipmentAllocations_Equipment_Status')
 CREATE INDEX IX_EquipmentAllocations_Equipment_Status ON dbo.EquipmentAllocations(EquipmentID,AllocationStatus,EventID) INCLUDE(Quantity);
GO

IF OBJECT_ID(N'dbo.usp_Club_List',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Club_List AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Club_List @ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1) THROW 52310,N'Aktif kullanıcı bulunamadı.',1;
 SELECT c.ClubID,c.ClubName,c.Description,c.FoundedDate,c.AdvisorName,c.IsActive,c.CreatedAt
 FROM dbo.Clubs c
 WHERE EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Student Affairs Coordinator')
    OR EXISTS(SELECT 1 FROM dbo.ClubMemberships m WHERE m.ClubID=c.ClubID AND m.UserID=@ActorUserID AND m.IsActive=1)
 ORDER BY c.ClubName;
END;
GO

IF OBJECT_ID(N'dbo.usp_Club_Save',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Club_Save AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Club_Save @ClubID int=NULL,@ActorUserID int,@ClubName nvarchar(150),@Description nvarchar(500)=NULL,@FoundedDate date=NULL,@AdvisorName nvarchar(150)=NULL,@IsActive bit=1 AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Student Affairs Coordinator') THROW 52311,N'Kulüp yönetimi için koordinatör yetkisi gereklidir.',1;
 IF NULLIF(LTRIM(RTRIM(@ClubName)),N'') IS NULL THROW 52312,N'Kulüp adı zorunludur.',1;
 IF @ClubID IS NULL INSERT dbo.Clubs(ClubName,Description,FoundedDate,AdvisorName,IsActive) VALUES(LTRIM(RTRIM(@ClubName)),@Description,@FoundedDate,@AdvisorName,@IsActive);
 ELSE BEGIN UPDATE dbo.Clubs SET ClubName=LTRIM(RTRIM(@ClubName)),Description=@Description,FoundedDate=@FoundedDate,AdvisorName=@AdvisorName,IsActive=@IsActive WHERE ClubID=@ClubID; IF @@ROWCOUNT=0 THROW 52313,N'Kulüp bulunamadı.',1; END;
 SELECT ClubID,ClubName,Description,FoundedDate,AdvisorName,IsActive,CreatedAt FROM dbo.Clubs WHERE ClubID=COALESCE(@ClubID,CONVERT(int,SCOPE_IDENTITY()));
END;
GO

IF OBJECT_ID(N'dbo.usp_Club_Users',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Club_Users AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Club_Users @ClubID int,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND (EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=u.UserID AND r.RoleName=N'Student Affairs Coordinator') OR EXISTS(SELECT 1 FROM dbo.ClubMemberships m JOIN dbo.UserRoles ur ON ur.UserID=m.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE m.ClubID=@ClubID AND m.UserID=u.UserID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative'))) THROW 52314,N'Kulüp üyelerini görüntüleme yetkiniz yok.',1;
 SELECT u.UserID,u.FullName,u.Email,m.MembershipType,m.IsActive,m.JoinedAt FROM dbo.ClubMemberships m JOIN dbo.Users u ON u.UserID=m.UserID WHERE m.ClubID=@ClubID ORDER BY u.FullName;
END;
GO
IF OBJECT_ID(N'dbo.usp_Club_UserCandidates',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Club_UserCandidates AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Club_UserCandidates @ClubID int,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Student Affairs Coordinator') THROW 52318,N'Üye dizinini yalnızca koordinatör görüntüleyebilir.',1;
 SELECT UserID,FullName,Email FROM dbo.Users WHERE IsActive=1 ORDER BY FullName;
END;
GO
IF OBJECT_ID(N'dbo.usp_ClubMembership_Save',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_ClubMembership_Save AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_ClubMembership_Save @ClubID int,@UserID int,@MembershipType nvarchar(30),@IsActive bit,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @MembershipType NOT IN(N'Member',N'Representative') THROW 52315,N'Üyelik türü geçersiz.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND (EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=u.UserID AND r.RoleName=N'Student Affairs Coordinator') OR EXISTS(SELECT 1 FROM dbo.ClubMemberships m JOIN dbo.UserRoles ur ON ur.UserID=m.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE m.ClubID=@ClubID AND m.UserID=u.UserID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative'))) THROW 52316,N'Üyelik yönetimi için kulüp yetkisi gereklidir.',1;
 IF @MembershipType=N'Representative' AND NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Student Affairs Coordinator') THROW 52368,N'Kulüp temsilcisi rolünü yalnızca koordinatör atayabilir.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Clubs WHERE ClubID=@ClubID AND IsActive=1) OR NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@UserID AND IsActive=1) THROW 52317,N'Aktif kulüp veya kullanıcı bulunamadı.',1;
 BEGIN TRY
  BEGIN TRANSACTION;
  IF EXISTS(SELECT 1 FROM dbo.ClubMemberships WITH(UPDLOCK,HOLDLOCK) WHERE ClubID=@ClubID AND UserID=@UserID)
   UPDATE dbo.ClubMemberships SET MembershipType=@MembershipType,IsActive=@IsActive WHERE ClubID=@ClubID AND UserID=@UserID;
  ELSE INSERT dbo.ClubMemberships(ClubID,UserID,MembershipType,IsActive) VALUES(@ClubID,@UserID,@MembershipType,@IsActive);
  IF @MembershipType=N'Representative' AND @IsActive=1 AND NOT EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@UserID AND r.RoleName=N'Club Representative')
   INSERT dbo.UserRoles(UserID,RoleID) SELECT @UserID,RoleID FROM dbo.Roles WHERE RoleName=N'Club Representative';
  IF NOT EXISTS(SELECT 1 FROM dbo.ClubMemberships WHERE UserID=@UserID AND MembershipType=N'Representative' AND IsActive=1)
   DELETE ur FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@UserID AND r.RoleName=N'Club Representative';
  COMMIT;
  SELECT ClubID,UserID,MembershipType,IsActive,JoinedAt FROM dbo.ClubMemberships WHERE ClubID=@ClubID AND UserID=@UserID;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;
GO

IF OBJECT_ID(N'dbo.usp_EventType_List',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_EventType_List AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_EventType_List @ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1) THROW 52320,N'Aktif kullanıcı bulunamadı.',1;
 SELECT EventTypeID,EventTypeName,Description,IsActive FROM dbo.EventTypes WHERE IsActive=1 OR EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Student Affairs Coordinator') ORDER BY EventTypeName;
END;
GO
IF OBJECT_ID(N'dbo.usp_EventType_Save',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_EventType_Save AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_EventType_Save @EventTypeID int=NULL,@ActorUserID int,@EventTypeName nvarchar(100),@Description nvarchar(500)=NULL,@IsActive bit=1 AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Student Affairs Coordinator') THROW 52321,N'Etkinlik türü yönetimi için koordinatör yetkisi gereklidir.',1;
 IF NULLIF(LTRIM(RTRIM(@EventTypeName)),N'') IS NULL THROW 52322,N'Etkinlik türü adı zorunludur.',1;
 IF @EventTypeID IS NULL INSERT dbo.EventTypes(EventTypeName,Description,IsActive) VALUES(LTRIM(RTRIM(@EventTypeName)),@Description,@IsActive);
 ELSE BEGIN UPDATE dbo.EventTypes SET EventTypeName=LTRIM(RTRIM(@EventTypeName)),Description=@Description,IsActive=@IsActive WHERE EventTypeID=@EventTypeID; IF @@ROWCOUNT=0 THROW 52323,N'Etkinlik türü bulunamadı.',1; END;
 SELECT EventTypeID,EventTypeName,Description,IsActive FROM dbo.EventTypes WHERE EventTypeID=COALESCE(@EventTypeID,CONVERT(int,SCOPE_IDENTITY()));
END;
GO

IF OBJECT_ID(N'dbo.usp_Event_List',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Event_List AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Event_List @ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1) THROW 52330,N'Aktif kullanıcı bulunamadı.',1;
 SELECT e.EventID,e.ClubID,c.ClubName,e.EventTypeID,t.EventTypeName,e.CreatedByUserID,e.Title,e.Description,e.StartDateTime,e.EndDateTime,e.ExpectedParticipants,e.Status,e.ReviewedByUserID,e.ReviewedAt,e.ReviewNote,
  CONVERT(bit,CASE WHEN e.Status=N'Draft' AND e.CreatedByUserID=@ActorUserID AND EXISTS(
   SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID
   JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
   WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=e.ClubID AND m.IsActive=1
    AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative')
   THEN 1 ELSE 0 END) AS CanSubmit
 FROM dbo.Events e JOIN dbo.Clubs c ON c.ClubID=e.ClubID JOIN dbo.EventTypes t ON t.EventTypeID=e.EventTypeID
 WHERE e.Status=N'Approved' OR EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Student Affairs Coordinator') OR EXISTS(SELECT 1 FROM dbo.ClubMemberships m WHERE m.ClubID=e.ClubID AND m.UserID=@ActorUserID AND m.IsActive=1)
 ORDER BY e.StartDateTime DESC,e.EventID DESC;
END;
GO
IF OBJECT_ID(N'dbo.usp_Event_SaveDraft',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Event_SaveDraft AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Event_SaveDraft @EventID int=NULL,@ClubID int,@EventTypeID int,@ActorUserID int,@Title nvarchar(160),@Description nvarchar(2000)=NULL,@StartDateTime datetime2(0),@EndDateTime datetime2(0),@ExpectedParticipants int AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @StartDateTime>=@EndDateTime OR @ExpectedParticipants<1 OR NULLIF(LTRIM(RTRIM(@Title)),N'') IS NULL THROW 52331,N'Etkinlik bilgileri veya tarih aralığı geçersiz.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.Clubs c ON c.ClubID=m.ClubID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative' AND c.IsActive=1) THROW 52332,N'Etkinlik yalnızca kendi aktif kulübünün temsilcisi tarafından düzenlenebilir.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.EventTypes WHERE EventTypeID=@EventTypeID AND IsActive=1) THROW 52333,N'Etkinlik türü bulunamadı veya pasif.',1;
 IF @EventID IS NULL INSERT dbo.Events(ClubID,EventTypeID,CreatedByUserID,Title,Description,StartDateTime,EndDateTime,ExpectedParticipants,Status) VALUES(@ClubID,@EventTypeID,@ActorUserID,LTRIM(RTRIM(@Title)),@Description,@StartDateTime,@EndDateTime,@ExpectedParticipants,N'Draft');
 ELSE BEGIN UPDATE dbo.Events SET EventTypeID=@EventTypeID,Title=LTRIM(RTRIM(@Title)),Description=@Description,StartDateTime=@StartDateTime,EndDateTime=@EndDateTime,ExpectedParticipants=@ExpectedParticipants WHERE EventID=@EventID AND ClubID=@ClubID AND CreatedByUserID=@ActorUserID AND Status=N'Draft'; IF @@ROWCOUNT=0 THROW 52334,N'Yalnızca kendi taslak etkinliğinizi düzenleyebilirsiniz.',1; END;
 SELECT EventID,ClubID,EventTypeID,CreatedByUserID,Title,Description,StartDateTime,EndDateTime,ExpectedParticipants,Status FROM dbo.Events WHERE EventID=COALESCE(@EventID,CONVERT(int,SCOPE_IDENTITY()));
END;
GO
IF OBJECT_ID(N'dbo.usp_Event_Submit',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Event_Submit AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Event_Submit @EventID int,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 BEGIN TRANSACTION;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WITH(UPDLOCK,HOLDLOCK) WHERE UserID=@ActorUserID AND IsActive=1)
  THROW 52382,N'Oturum kullanıcısı bulunamadı veya etkin değil.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.UserRoles ur WITH(UPDLOCK,HOLDLOCK) JOIN dbo.Roles r WITH(HOLDLOCK) ON r.RoleID=ur.RoleID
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
  WHERE EventID=@EventID AND ClubID=@ClubID AND CreatedByUserID=@ActorUserID AND Status=N'Draft';
 IF @@ROWCOUNT=0 THROW 52387,N'Etkinlik başvurusu eşzamanlı bir değişiklik nedeniyle gönderilemedi.',1;
 COMMIT TRANSACTION;
 SELECT EventID,Status FROM dbo.Events WHERE EventID=@EventID;
END;
GO
IF OBJECT_ID(N'dbo.usp_Event_Cancel',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Event_Cancel AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Event_Cancel @EventID int,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 BEGIN TRY
  BEGIN TRANSACTION;
  IF NOT EXISTS(SELECT 1 FROM dbo.Events e WITH(UPDLOCK,HOLDLOCK) JOIN dbo.Users u ON u.UserID=@ActorUserID AND u.IsActive=1 WHERE e.EventID=@EventID AND e.Status IN(N'Draft',N'Submitted',N'Approved') AND (e.CreatedByUserID=@ActorUserID OR EXISTS(SELECT 1 FROM dbo.ClubMemberships m JOIN dbo.UserRoles ur ON ur.UserID=m.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE m.ClubID=e.ClubID AND m.UserID=@ActorUserID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative') OR EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Student Affairs Coordinator'))) THROW 52358,N'Etkinlik iptal edilemiyor veya işlem yetkiniz yok.',1;
  UPDATE dbo.Events SET Status=N'Cancelled' WHERE EventID=@EventID;
  UPDATE dbo.HallAllocations SET AllocationStatus=N'Cancelled' WHERE EventID=@EventID AND AllocationStatus=N'Active';
  UPDATE dbo.EquipmentAllocations SET AllocationStatus=N'Cancelled' WHERE EventID=@EventID AND AllocationStatus=N'Active';
  COMMIT;
  SELECT EventID,Status FROM dbo.Events WHERE EventID=@EventID;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;
GO
IF OBJECT_ID(N'dbo.sp_ReviewEvent',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.sp_ReviewEvent AS RETURN 0;');
GO
ALTER PROCEDURE dbo.sp_ReviewEvent @EventID int,@ReviewedByUserID int,@Decision nvarchar(20),@ReviewNote nvarchar(1000)=NULL AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @Decision NOT IN(N'Approved',N'Rejected') THROW 52336,N'Karar Approved veya Rejected olmalıdır.',1;
 IF @Decision=N'Rejected' AND NULLIF(LTRIM(RTRIM(@ReviewNote)),N'') IS NULL THROW 52337,N'Ret nedeni zorunludur.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ReviewedByUserID AND u.IsActive=1 AND r.RoleName=N'Student Affairs Coordinator') THROW 52338,N'Başvuruyu yalnızca koordinatör inceleyebilir.',1;
 UPDATE dbo.Events SET Status=@Decision,ReviewedByUserID=@ReviewedByUserID,ReviewedAt=SYSDATETIME(),ReviewNote=@ReviewNote WHERE EventID=@EventID AND Status=N'Submitted';
 IF @@ROWCOUNT=0 THROW 52339,N'İncelenecek başvuru bulunamadı.',1;
 SELECT EventID,Title,Status,ReviewedByUserID,ReviewedAt,ReviewNote FROM dbo.Events WHERE EventID=@EventID;
END;
GO

IF OBJECT_ID(N'dbo.usp_Hall_List',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Hall_List AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Hall_List @ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1) THROW 52340,N'Aktif kullanıcı bulunamadı.',1;
 SELECT HallID,HallName,Capacity,Location,IsActive FROM dbo.Halls WHERE IsActive=1 OR EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Student Affairs Coordinator') ORDER BY HallName;
END;
GO
IF OBJECT_ID(N'dbo.usp_Hall_Save',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Hall_Save AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Hall_Save @HallID int=NULL,@ActorUserID int,@HallName nvarchar(150),@Capacity int,@Location nvarchar(200)=NULL,@IsActive bit=1 AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Student Affairs Coordinator') THROW 52359,N'Salon yönetimi için koordinatör yetkisi gereklidir.',1;
 IF NULLIF(LTRIM(RTRIM(@HallName)),N'') IS NULL OR @Capacity<1 THROW 52360,N'Salon adı ve pozitif kapasite gereklidir.',1;
 IF @HallID IS NOT NULL AND EXISTS(SELECT 1 FROM dbo.HallAllocations ha JOIN dbo.Events e ON e.EventID=ha.EventID WHERE ha.HallID=@HallID AND ha.AllocationStatus=N'Active' AND (@IsActive=0 OR @Capacity<e.ExpectedParticipants OR @Capacity<(SELECT COUNT(*) FROM dbo.EventParticipants ep WHERE ep.EventID=e.EventID AND ep.Status IN(N'Registered',N'Attended')))) THROW 52366,N'Aktif tahsis veya katılımcı kapasitesi salon değişikliğini engelliyor.',1;
 IF @HallID IS NULL INSERT dbo.Halls(HallName,Capacity,Location,IsActive) VALUES(LTRIM(RTRIM(@HallName)),@Capacity,@Location,@IsActive);
 ELSE BEGIN UPDATE dbo.Halls SET HallName=LTRIM(RTRIM(@HallName)),Capacity=@Capacity,Location=@Location,IsActive=@IsActive WHERE HallID=@HallID; IF @@ROWCOUNT=0 THROW 52361,N'Salon bulunamadı.',1; END;
 SELECT HallID,HallName,Capacity,Location,IsActive FROM dbo.Halls WHERE HallID=COALESCE(@HallID,CONVERT(int,SCOPE_IDENTITY()));
END;
GO
IF OBJECT_ID(N'dbo.usp_Equipment_List',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Equipment_List AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Equipment_List @ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1) THROW 52341,N'Aktif kullanıcı bulunamadı.',1;
 SELECT EquipmentID,EquipmentName,Quantity,OutOfServiceQuantity,Description,IsActive FROM dbo.Equipment WHERE IsActive=1 OR EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Student Affairs Coordinator') ORDER BY EquipmentName;
END;
GO
IF OBJECT_ID(N'dbo.usp_Equipment_Save',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Equipment_Save AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Equipment_Save @EquipmentID int=NULL,@ActorUserID int,@EquipmentName nvarchar(150),@Quantity int,@OutOfServiceQuantity int=0,@Description nvarchar(500)=NULL,@IsActive bit=1 AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Student Affairs Coordinator') THROW 52362,N'Ekipman yönetimi için koordinatör yetkisi gereklidir.',1;
 IF NULLIF(LTRIM(RTRIM(@EquipmentName)),N'') IS NULL OR @Quantity<0 OR @OutOfServiceQuantity<0 OR @OutOfServiceQuantity>@Quantity THROW 52363,N'Ekipman bilgileri geçersiz.',1;
 IF @EquipmentID IS NOT NULL AND EXISTS(SELECT 1 FROM dbo.EquipmentAllocations WHERE EquipmentID=@EquipmentID AND AllocationStatus=N'Active' GROUP BY EquipmentID HAVING SUM(Quantity)>@Quantity-@OutOfServiceQuantity OR @IsActive=0) THROW 52367,N'Aktif ekipman tahsisi stok azaltmayı veya pasifleştirmeyi engelliyor.',1;
 IF @EquipmentID IS NULL INSERT dbo.Equipment(EquipmentName,Quantity,OutOfServiceQuantity,Description,IsActive) VALUES(LTRIM(RTRIM(@EquipmentName)),@Quantity,@OutOfServiceQuantity,@Description,@IsActive);
 ELSE BEGIN UPDATE dbo.Equipment SET EquipmentName=LTRIM(RTRIM(@EquipmentName)),Quantity=@Quantity,OutOfServiceQuantity=@OutOfServiceQuantity,Description=@Description,IsActive=@IsActive WHERE EquipmentID=@EquipmentID; IF @@ROWCOUNT=0 THROW 52364,N'Ekipman bulunamadı.',1; END;
 SELECT EquipmentID,EquipmentName,Quantity,OutOfServiceQuantity,Description,IsActive FROM dbo.Equipment WHERE EquipmentID=COALESCE(@EquipmentID,CONVERT(int,SCOPE_IDENTITY()));
END;
GO
IF OBJECT_ID(N'dbo.sp_AllocateHall',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.sp_AllocateHall AS RETURN 0;');
GO
ALTER PROCEDURE dbo.sp_AllocateHall @EventID int,@HallID int AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 DECLARE @Capacity int,@Expected int,@Start datetime2(0),@End datetime2(0),@Status nvarchar(20),@ClubID int;
 BEGIN TRY
  BEGIN TRANSACTION;
  SELECT @Expected=ExpectedParticipants,@Start=StartDateTime,@End=EndDateTime,@Status=Status,@ClubID=ClubID FROM dbo.Events WITH(UPDLOCK,HOLDLOCK) WHERE EventID=@EventID;
  IF @Status IS NULL THROW 52342,N'Etkinlik bulunamadı.',1;
  IF @Status NOT IN(N'Submitted',N'Approved') OR @Start>=@End THROW 52343,N'Etkinlik tahsis için uygun durumda değil.',1;
  SELECT @Capacity=Capacity FROM dbo.Halls WITH(UPDLOCK,HOLDLOCK) WHERE HallID=@HallID AND IsActive=1;
  IF @Capacity IS NULL THROW 52344,N'Salon bulunamadı veya pasif.',1;
  IF @Capacity<@Expected THROW 52345,N'Salon kapasitesi etkinliğe yetmiyor.',1;
  IF EXISTS(SELECT 1 FROM dbo.HallAllocations WITH(UPDLOCK,HOLDLOCK) WHERE EventID=@EventID AND AllocationStatus=N'Active') THROW 52346,N'Etkinliğin zaten aktif salonu var.',1;
  IF EXISTS(SELECT 1 FROM dbo.HallAllocations ha WITH(UPDLOCK,HOLDLOCK) JOIN dbo.Events other ON other.EventID=ha.EventID WHERE ha.HallID=@HallID AND ha.AllocationStatus=N'Active' AND other.EventID<>@EventID AND @Start<other.EndDateTime AND other.StartDateTime<@End) THROW 52347,N'Salon bu zaman aralığında başka etkinliğe ayrılmış.',1;
  INSERT dbo.HallAllocations(EventID,HallID,AllocationStatus) VALUES(@EventID,@HallID,N'Active');
  COMMIT;
  SELECT EventID,HallID,AllocationStatus FROM dbo.HallAllocations WHERE EventID=@EventID AND AllocationStatus=N'Active';
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;
GO
IF OBJECT_ID(N'dbo.usp_Resource_AllocateHall',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Resource_AllocateHall AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Resource_AllocateHall @EventID int,@HallID int,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Student Affairs Coordinator') THROW 52365,N'Salon tahsisi için koordinatör yetkisi gereklidir.',1;
 EXEC dbo.sp_AllocateHall @EventID=@EventID,@HallID=@HallID;
END;
GO
IF OBJECT_ID(N'dbo.usp_HallAllocation_List',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_HallAllocation_List AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_HallAllocation_List @ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1) THROW 52369,N'Aktif kullanıcı bulunamadı.',1;
 SELECT ha.EventID,e.ClubID,c.ClubName,e.Title,e.StartDateTime,e.EndDateTime,ha.HallID,h.HallName,h.Capacity,ha.AllocationStatus
 FROM dbo.HallAllocations ha JOIN dbo.Events e ON e.EventID=ha.EventID JOIN dbo.Clubs c ON c.ClubID=e.ClubID JOIN dbo.Halls h ON h.HallID=ha.HallID
 WHERE EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Student Affairs Coordinator')
 OR EXISTS(SELECT 1 FROM dbo.ClubMemberships m WHERE m.UserID=@ActorUserID AND m.ClubID=e.ClubID AND m.IsActive=1)
 ORDER BY e.StartDateTime DESC;
END;
GO
IF OBJECT_ID(N'dbo.usp_EquipmentAllocation_List',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_EquipmentAllocation_List AS RETURN 0;');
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
IF OBJECT_ID(N'dbo.usp_HallAllocation_Release',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_HallAllocation_Release AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_HallAllocation_Release @EventID int,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Student Affairs Coordinator') THROW 52348,N'Tahsis yönetimi için koordinatör yetkisi gereklidir.',1;
 UPDATE dbo.HallAllocations SET AllocationStatus=N'Cancelled' WHERE EventID=@EventID AND AllocationStatus=N'Active';
 IF @@ROWCOUNT=0 THROW 52349,N'Aktif salon tahsisi bulunamadı.',1;
 SELECT EventID,HallID,AllocationStatus FROM dbo.HallAllocations WHERE EventID=@EventID ORDER BY HallAllocationID DESC;
END;
GO
IF OBJECT_ID(N'dbo.usp_EquipmentAllocation_Save',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_EquipmentAllocation_Save AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_EquipmentAllocation_Save @EventID int,@EquipmentID int,@Quantity int,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @Quantity<1 THROW 52350,N'Ekipman adedi pozitif olmalıdır.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Student Affairs Coordinator') THROW 52351,N'Ekipman tahsisi için koordinatör yetkisi gereklidir.',1;
 DECLARE @Start datetime2(0),@End datetime2(0),@Status nvarchar(20),@Available int;
 BEGIN TRY
  BEGIN TRANSACTION;
  SELECT @Start=StartDateTime,@End=EndDateTime,@Status=Status FROM dbo.Events WITH(UPDLOCK,HOLDLOCK) WHERE EventID=@EventID;
  IF @Status NOT IN(N'Submitted',N'Approved') THROW 52352,N'Etkinlik ekipman tahsisi için uygun durumda değil.',1;
  SELECT @Available=Quantity-OutOfServiceQuantity FROM dbo.Equipment WITH(UPDLOCK,HOLDLOCK) WHERE EquipmentID=@EquipmentID AND IsActive=1;
  IF @Available IS NULL THROW 52353,N'Ekipman bulunamadı veya pasif.',1;
  IF EXISTS(SELECT 1 FROM dbo.EquipmentAllocations WHERE EventID=@EventID AND EquipmentID=@EquipmentID AND AllocationStatus=N'Active') THROW 52354,N'Bu ekipman etkinliğe zaten tahsis edilmiş.',1;
  IF @Quantity+(SELECT COALESCE(SUM(ea.Quantity),0) FROM dbo.EquipmentAllocations ea WITH(UPDLOCK,HOLDLOCK) JOIN dbo.Events other ON other.EventID=ea.EventID WHERE ea.EquipmentID=@EquipmentID AND ea.AllocationStatus=N'Active' AND @Start<other.EndDateTime AND other.StartDateTime<@End)>@Available THROW 52355,N'İstenen ekipman miktarı uygun miktarı aşıyor.',1;
  INSERT dbo.EquipmentAllocations(EventID,EquipmentID,Quantity,AllocationStatus) VALUES(@EventID,@EquipmentID,@Quantity,N'Active');
  COMMIT;
  SELECT EquipmentAllocationID,EventID,EquipmentID,Quantity,AllocationStatus FROM dbo.EquipmentAllocations WHERE EquipmentAllocationID=CONVERT(int,SCOPE_IDENTITY());
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;
GO
IF OBJECT_ID(N'dbo.usp_EquipmentAllocation_Release',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_EquipmentAllocation_Release AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_EquipmentAllocation_Release @EquipmentAllocationID int,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Student Affairs Coordinator') THROW 52356,N'Ekipman tahsisi için koordinatör yetkisi gereklidir.',1;
 UPDATE dbo.EquipmentAllocations SET AllocationStatus=N'Cancelled' WHERE EquipmentAllocationID=@EquipmentAllocationID AND AllocationStatus=N'Active';
 IF @@ROWCOUNT=0 THROW 52357,N'Aktif ekipman tahsisi bulunamadı.',1;
 SELECT EquipmentAllocationID,EventID,EquipmentID,Quantity,AllocationStatus FROM dbo.EquipmentAllocations WHERE EquipmentAllocationID=@EquipmentAllocationID;
END;
GO
SELECT name,type_desc FROM sys.objects WHERE name LIKE N'usp_Club%' OR name LIKE N'usp_Event%' OR name LIKE N'usp_Hall%' OR name LIKE N'usp_Equipment%' OR name IN(N'sp_AllocateHall',N'sp_ReviewEvent') ORDER BY type_desc,name;
GO


USE Sociates_Import;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Club_RepresentativeCurrent
    @ActorUserID int
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (
        SELECT 1
        FROM dbo.Users
        WHERE UserID = @ActorUserID
          AND IsActive = 1
    )
        THROW 52380, N'Aktif kullanıcı bulunamadı.', 1;

    IF NOT EXISTS (
        SELECT 1
        FROM dbo.UserRoles ur
        INNER JOIN dbo.Roles r ON r.RoleID = ur.RoleID
        WHERE ur.UserID = @ActorUserID
          AND r.RoleName = N'Club Representative'
    )
        THROW 52381, N'Kulüp temsilcisi rolü gerekli.', 1;

    SELECT
        c.ClubID,
        c.ClubName,
        c.IsActive
    FROM dbo.Clubs c
    INNER JOIN dbo.ClubMemberships m
        ON m.ClubID = c.ClubID
    WHERE m.UserID = @ActorUserID
      AND m.IsActive = 1
      AND m.MembershipType = N'Representative'
      AND c.IsActive = 1
    ORDER BY c.ClubName;
END;
GO

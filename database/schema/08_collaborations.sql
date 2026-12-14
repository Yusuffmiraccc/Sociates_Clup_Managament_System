/* Stage 08 inter-club collaborations. Additive and safe to re-run; SQL Server 2016 compatible. */
USE Societas_Import;
GO
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF OBJECT_ID(N'dbo.Users',N'U') IS NULL OR COL_LENGTH(N'dbo.Users',N'UserID') IS NULL OR COL_LENGTH(N'dbo.Users',N'IsActive') IS NULL
 OR OBJECT_ID(N'dbo.Roles',N'U') IS NULL OR COL_LENGTH(N'dbo.Roles',N'RoleName') IS NULL OR OBJECT_ID(N'dbo.UserRoles',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Clubs',N'U') IS NULL OR COL_LENGTH(N'dbo.Clubs',N'ClubName') IS NULL OR COL_LENGTH(N'dbo.Clubs',N'IsActive') IS NULL
 OR OBJECT_ID(N'dbo.ClubMemberships',N'U') IS NULL OR COL_LENGTH(N'dbo.ClubMemberships',N'MembershipType') IS NULL OR COL_LENGTH(N'dbo.ClubMemberships',N'IsActive') IS NULL
 OR OBJECT_ID(N'dbo.Events',N'U') IS NULL OR COL_LENGTH(N'dbo.Events',N'ClubID') IS NULL OR COL_LENGTH(N'dbo.Events',N'Title') IS NULL
 THROW 52800,N'A08 için gerekli Users/Roles/UserRoles/Clubs/ClubMemberships/Events şeması eksik.',1;
GO
IF OBJECT_ID(N'dbo.Collaborations',N'U') IS NULL
BEGIN
 CREATE TABLE dbo.Collaborations(
  CollaborationID INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Collaborations PRIMARY KEY,
  Title NVARCHAR(160) NOT NULL,
  Description NVARCHAR(2000) NULL,
  CreatedByClubID INT NOT NULL,
  CreatedByUserID INT NOT NULL,
  RelatedEventID INT NULL,
  Status NVARCHAR(20) NOT NULL CONSTRAINT DF_Collaborations_Status DEFAULT(N'Open'),
  CreatedAt DATETIME2(7) NOT NULL CONSTRAINT DF_Collaborations_CreatedAt DEFAULT(SYSDATETIME()),
  UpdatedAt DATETIME2(7) NOT NULL CONSTRAINT DF_Collaborations_UpdatedAt DEFAULT(SYSDATETIME()),
  CONSTRAINT FK_Collaborations_Club FOREIGN KEY(CreatedByClubID) REFERENCES dbo.Clubs(ClubID),
  CONSTRAINT FK_Collaborations_User FOREIGN KEY(CreatedByUserID) REFERENCES dbo.Users(UserID),
  CONSTRAINT FK_Collaborations_Event FOREIGN KEY(RelatedEventID) REFERENCES dbo.Events(EventID),
  CONSTRAINT CK_Collaborations_Title CHECK(LEN(LTRIM(RTRIM(Title)))>0),
  CONSTRAINT CK_Collaborations_Status CHECK(Status IN(N'Open',N'Completed',N'Cancelled'))
 );
END;
GO
IF OBJECT_ID(N'dbo.CollaborationClubs',N'U') IS NULL
BEGIN
 CREATE TABLE dbo.CollaborationClubs(
  CollaborationID INT NOT NULL,
  ClubID INT NOT NULL,
  InvitationStatus NVARCHAR(20) NOT NULL,
  Responsibility NVARCHAR(500) NULL,
  InvitedByUserID INT NOT NULL,
  InvitedAt DATETIME2(7) NOT NULL CONSTRAINT DF_CollaborationClubs_InvitedAt DEFAULT(SYSDATETIME()),
  RespondedAt DATETIME2(7) NULL,
  ResponseNote NVARCHAR(500) NULL,
  CONSTRAINT PK_CollaborationClubs PRIMARY KEY(CollaborationID,ClubID),
  CONSTRAINT FK_CollaborationClubs_Collaboration FOREIGN KEY(CollaborationID) REFERENCES dbo.Collaborations(CollaborationID),
  CONSTRAINT FK_CollaborationClubs_Club FOREIGN KEY(ClubID) REFERENCES dbo.Clubs(ClubID),
  CONSTRAINT FK_CollaborationClubs_InvitedBy FOREIGN KEY(InvitedByUserID) REFERENCES dbo.Users(UserID),
  CONSTRAINT CK_CollaborationClubs_Status CHECK(InvitationStatus IN(N'Pending',N'Accepted',N'Rejected')),
  CONSTRAINT CK_CollaborationClubs_Response CHECK((InvitationStatus=N'Pending' AND RespondedAt IS NULL) OR (InvitationStatus<>N'Pending' AND RespondedAt IS NOT NULL))
 );
END;
GO
IF OBJECT_ID(N'dbo.CollaborationTasks',N'U') IS NULL
BEGIN
 CREATE TABLE dbo.CollaborationTasks(
  CollaborationTaskID INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_CollaborationTasks PRIMARY KEY,
  CollaborationID INT NOT NULL,
  AssignedClubID INT NOT NULL,
  Title NVARCHAR(160) NOT NULL,
  Description NVARCHAR(2000) NULL,
  Status NVARCHAR(20) NOT NULL CONSTRAINT DF_CollaborationTasks_Status DEFAULT(N'Open'),
  DueDate DATE NULL,
  CreatedByUserID INT NOT NULL,
  CreatedAt DATETIME2(7) NOT NULL CONSTRAINT DF_CollaborationTasks_CreatedAt DEFAULT(SYSDATETIME()),
  UpdatedAt DATETIME2(7) NOT NULL CONSTRAINT DF_CollaborationTasks_UpdatedAt DEFAULT(SYSDATETIME()),
  CONSTRAINT FK_CollaborationTasks_CollabClub FOREIGN KEY(CollaborationID,AssignedClubID) REFERENCES dbo.CollaborationClubs(CollaborationID,ClubID),
  CONSTRAINT FK_CollaborationTasks_CreatedBy FOREIGN KEY(CreatedByUserID) REFERENCES dbo.Users(UserID),
  CONSTRAINT CK_CollaborationTasks_Title CHECK(LEN(LTRIM(RTRIM(Title)))>0),
  CONSTRAINT CK_CollaborationTasks_Status CHECK(Status IN(N'Open',N'InProgress',N'Blocked',N'Completed'))
 );
END;
GO
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.CollaborationClubs') AND name=N'IX_CollaborationClubs_Club_Status')
 CREATE INDEX IX_CollaborationClubs_Club_Status ON dbo.CollaborationClubs(ClubID,InvitationStatus,CollaborationID);
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.CollaborationTasks') AND name=N'IX_CollaborationTasks_Collab_Status')
 CREATE INDEX IX_CollaborationTasks_Collab_Status ON dbo.CollaborationTasks(CollaborationID,Status,DueDate);
GO
/* DB-level accepted-membership enforcement for all task inserts/assignment changes. */
IF OBJECT_ID(N'dbo.trg_CollaborationTasks_RequireAcceptedClub',N'TR') IS NULL
 EXEC(N'CREATE TRIGGER dbo.trg_CollaborationTasks_RequireAcceptedClub ON dbo.CollaborationTasks AFTER INSERT,UPDATE AS BEGIN SET NOCOUNT ON; END;');
GO
ALTER TRIGGER dbo.trg_CollaborationTasks_RequireAcceptedClub ON dbo.CollaborationTasks AFTER INSERT,UPDATE AS
BEGIN
 SET NOCOUNT ON;
 IF EXISTS(SELECT 1 FROM inserted i LEFT JOIN dbo.CollaborationClubs cc WITH(UPDLOCK,HOLDLOCK)
   ON cc.CollaborationID=i.CollaborationID AND cc.ClubID=i.AssignedClubID AND cc.InvitationStatus=N'Accepted'
   WHERE cc.CollaborationID IS NULL)
  THROW 52820,N'Görev yalnızca katılımı kabul edilmiş kulübe atanabilir.',1;
END;
GO
IF OBJECT_ID(N'dbo.usp_Collaboration_Create',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Collaboration_Create AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Collaboration_Create @Title NVARCHAR(160),@Description NVARCHAR(2000),@CreatedByClubID INT,@CreatedByUserID INT,@RelatedEventID INT=NULL AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @Title IS NULL OR LEN(LTRIM(RTRIM(@Title)))=0 THROW 52801,N'İş birliği başlığı zorunludur.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
  JOIN dbo.Clubs c ON c.ClubID=m.ClubID WHERE u.UserID=@CreatedByUserID AND u.IsActive=1 AND m.ClubID=@CreatedByClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative' AND c.IsActive=1)
  THROW 52802,N'Yalnızca kendi aktif kulübünün yetkili temsilcisi iş birliği oluşturabilir.',1;
 IF @RelatedEventID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM dbo.Events WHERE EventID=@RelatedEventID AND ClubID=@CreatedByClubID)
  THROW 52803,N'Etkinlik bulunamadı veya başlatan kulübe ait değil.',1;
 BEGIN TRY
  BEGIN TRANSACTION;
  INSERT dbo.Collaborations(Title,Description,CreatedByClubID,CreatedByUserID,RelatedEventID,Status)
   VALUES(LTRIM(RTRIM(@Title)),@Description,@CreatedByClubID,@CreatedByUserID,@RelatedEventID,N'Open');
  DECLARE @ID INT=CONVERT(INT,SCOPE_IDENTITY());
  INSERT dbo.CollaborationClubs(CollaborationID,ClubID,InvitationStatus,InvitedByUserID,RespondedAt,Responsibility)
   VALUES(@ID,@CreatedByClubID,N'Accepted',@CreatedByUserID,SYSDATETIME(),N'İş birliğini başlatan kulüp');
  COMMIT;
  SELECT CollaborationID,Title,Description,CreatedByClubID,CreatedByUserID,RelatedEventID,Status,CreatedAt,UpdatedAt FROM dbo.Collaborations WHERE CollaborationID=@ID;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH
END;
GO
IF OBJECT_ID(N'dbo.usp_Collaboration_Invite',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Collaboration_Invite AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Collaboration_Invite @CollaborationID INT,@ClubID INT,@ActorUserID INT,@Responsibility NVARCHAR(500)=NULL AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID JOIN dbo.Collaborations c ON c.CreatedByClubID=m.ClubID
  WHERE c.CollaborationID=@CollaborationID AND c.Status=N'Open' AND u.UserID=@ActorUserID AND u.IsActive=1 AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative')
  THROW 52804,N'Yalnızca iş birliğini başlatan kulübün temsilcisi davet gönderebilir.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Collaborations WHERE CollaborationID=@CollaborationID AND Status=N'Open') THROW 52825,N'Kapalı iş birliğine davet gönderilemez.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Clubs WHERE ClubID=@ClubID AND IsActive=1) THROW 52805,N'Kulüp bulunamadı veya aktif değil.',1;
 IF EXISTS(SELECT 1 FROM dbo.CollaborationClubs WHERE CollaborationID=@CollaborationID AND ClubID=@ClubID) THROW 52806,N'Kulüp bu iş birliğine zaten eklenmiş.',1;
 INSERT dbo.CollaborationClubs(CollaborationID,ClubID,InvitationStatus,InvitedByUserID,Responsibility)
  VALUES(@CollaborationID,@ClubID,N'Pending',@ActorUserID,@Responsibility);
 SELECT CollaborationID,ClubID,InvitationStatus,Responsibility,InvitedByUserID,InvitedAt,RespondedAt FROM dbo.CollaborationClubs WHERE CollaborationID=@CollaborationID AND ClubID=@ClubID;
END;
GO
IF OBJECT_ID(N'dbo.usp_Collaboration_Respond',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Collaboration_Respond AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Collaboration_Respond @CollaborationID INT,@ClubID INT,@ActorUserID INT,@Decision NVARCHAR(20),@ResponseNote NVARCHAR(500)=NULL AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @Decision IS NULL OR @Decision NOT IN(N'Accepted',N'Rejected') THROW 52807,N'Davet yanıtı Accepted veya Rejected olmalıdır.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID JOIN dbo.Collaborations c ON c.CollaborationID=@CollaborationID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative' AND c.Status=N'Open')
  THROW 52808,N'Yalnızca davet edilen kulübün yetkili temsilcisi yanıt verebilir.',1;
 BEGIN TRY
  BEGIN TRANSACTION;
  UPDATE dbo.CollaborationClubs WITH(UPDLOCK,HOLDLOCK) SET InvitationStatus=@Decision,RespondedAt=SYSDATETIME(),ResponseNote=@ResponseNote
   WHERE CollaborationID=@CollaborationID AND ClubID=@ClubID AND InvitationStatus=N'Pending';
  IF @@ROWCOUNT<>1 THROW 52809,N'Bekleyen davet bulunamadı veya daha önce yanıtlandı.',1;
  COMMIT;
  SELECT CollaborationID,ClubID,InvitationStatus,Responsibility,InvitedAt,RespondedAt,ResponseNote FROM dbo.CollaborationClubs WHERE CollaborationID=@CollaborationID AND ClubID=@ClubID;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH
END;
GO
IF OBJECT_ID(N'dbo.usp_Collaboration_Task_Create',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Collaboration_Task_Create AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Collaboration_Task_Create @CollaborationID INT,@AssignedClubID INT,@Title NVARCHAR(160),@Description NVARCHAR(2000),@DueDate DATE=NULL,@ActorUserID INT AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @Title IS NULL OR LEN(LTRIM(RTRIM(@Title)))=0 THROW 52810,N'Görev başlığı zorunludur.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
  JOIN dbo.CollaborationClubs cc ON cc.ClubID=m.ClubID AND cc.CollaborationID=@CollaborationID AND cc.InvitationStatus=N'Accepted'
  JOIN dbo.Collaborations c ON c.CollaborationID=cc.CollaborationID
  WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative' AND c.Status=N'Open'
   AND (m.ClubID=@AssignedClubID OR m.ClubID=c.CreatedByClubID)) THROW 52811,N'Görev oluşturma yetkisi yok.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.CollaborationClubs WHERE CollaborationID=@CollaborationID AND ClubID=@AssignedClubID AND InvitationStatus=N'Accepted') THROW 52820,N'Görev yalnızca katılımı kabul edilmiş kulübe atanabilir.',1;
 INSERT dbo.CollaborationTasks(CollaborationID,AssignedClubID,Title,Description,DueDate,CreatedByUserID)
  VALUES(@CollaborationID,@AssignedClubID,LTRIM(RTRIM(@Title)),@Description,@DueDate,@ActorUserID);
 SELECT CollaborationTaskID,CollaborationID,AssignedClubID,Title,Description,Status,DueDate,CreatedByUserID,CreatedAt,UpdatedAt FROM dbo.CollaborationTasks WHERE CollaborationTaskID=SCOPE_IDENTITY();
END;
GO
/* Read procedures enforce club visibility in SQL; the app role gets no direct table DML. */
IF OBJECT_ID(N'dbo.usp_Collaboration_List',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Collaboration_List AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Collaboration_List @ActorUserID INT AS
BEGIN
 SET NOCOUNT ON;
 SELECT DISTINCT c.CollaborationID,c.Title,c.Description,c.CreatedByClubID,c.CreatedByUserID,c.RelatedEventID,c.Status,c.CreatedAt,c.UpdatedAt
 FROM dbo.Collaborations c JOIN dbo.CollaborationClubs cc ON cc.CollaborationID=c.CollaborationID
 JOIN dbo.ClubMemberships m ON m.ClubID=cc.ClubID AND m.UserID=@ActorUserID AND m.IsActive=1
 JOIN dbo.Users u ON u.UserID=m.UserID AND u.IsActive=1
 ORDER BY c.UpdatedAt DESC,c.CollaborationID DESC;
END;
GO
IF OBJECT_ID(N'dbo.usp_Collaboration_Invitations',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Collaboration_Invitations AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Collaboration_Invitations @ActorUserID INT AS
BEGIN
 SET NOCOUNT ON;
 SELECT cc.CollaborationID,cc.ClubID,cc.InvitationStatus,cc.Responsibility,cc.InvitedByUserID,cc.InvitedAt,cc.RespondedAt,cc.ResponseNote,c.Title,c.Description,c.CreatedByClubID
 FROM dbo.CollaborationClubs cc JOIN dbo.Collaborations c ON c.CollaborationID=cc.CollaborationID
 JOIN dbo.ClubMemberships m ON m.ClubID=cc.ClubID AND m.UserID=@ActorUserID AND m.IsActive=1 AND m.MembershipType=N'Representative'
 JOIN dbo.Users u ON u.UserID=m.UserID AND u.IsActive=1
 WHERE cc.InvitationStatus=N'Pending' AND EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Club Representative')
 ORDER BY cc.InvitedAt,cc.CollaborationID;
END;
GO
IF OBJECT_ID(N'dbo.usp_Collaboration_Detail',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Collaboration_Detail AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Collaboration_Detail @CollaborationID INT,@ActorUserID INT AS
BEGIN
 SET NOCOUNT ON;
 SELECT c.CollaborationID,c.Title,c.Description,c.CreatedByClubID,c.CreatedByUserID,c.RelatedEventID,e.Title AS RelatedEventTitle,c.Status,c.CreatedAt,c.UpdatedAt
 FROM dbo.Collaborations c LEFT JOIN dbo.Events e ON e.EventID=c.RelatedEventID WHERE c.CollaborationID=@CollaborationID AND EXISTS(
  SELECT 1 FROM dbo.CollaborationClubs cc JOIN dbo.ClubMemberships m ON m.ClubID=cc.ClubID JOIN dbo.Users u ON u.UserID=m.UserID
  WHERE cc.CollaborationID=c.CollaborationID AND m.UserID=@ActorUserID AND m.IsActive=1 AND u.IsActive=1);
END;
GO
IF OBJECT_ID(N'dbo.usp_Collaboration_SetStatus',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Collaboration_SetStatus AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Collaboration_SetStatus @CollaborationID INT,@Status NVARCHAR(20),@ActorUserID INT AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @Status NOT IN(N'Completed',N'Cancelled') THROW 52821,N'İş birliği yalnızca Completed veya Cancelled durumuna geçirilebilir.',1;
 BEGIN TRY
  BEGIN TRANSACTION;
  DECLARE @Current NVARCHAR(20),@OwnerClubID INT;
  SELECT @Current=c.Status,@OwnerClubID=c.CreatedByClubID FROM dbo.Collaborations c WITH(UPDLOCK,HOLDLOCK) WHERE c.CollaborationID=@CollaborationID;
  IF @Current IS NULL THROW 52822,N'İş birliği bulunamadı.',1;
  IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
    WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=@OwnerClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative')
   THROW 52823,N'Yalnızca başlatan kulübün yetkili temsilcisi iş birliğini kapatabilir.',1;
  IF @Current<>N'Open' THROW 52824,N'İş birliği yalnızca Open durumundan kapatılabilir.',1;
  UPDATE dbo.Collaborations SET Status=@Status,UpdatedAt=SYSDATETIME() WHERE CollaborationID=@CollaborationID;
  COMMIT;
  SELECT CollaborationID,Title,Description,CreatedByClubID,CreatedByUserID,RelatedEventID,Status,CreatedAt,UpdatedAt FROM dbo.Collaborations WHERE CollaborationID=@CollaborationID;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH
END;
GO
IF OBJECT_ID(N'dbo.usp_Collaboration_Clubs',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Collaboration_Clubs AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Collaboration_Clubs @CollaborationID INT,@ActorUserID INT AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.CollaborationClubs cc JOIN dbo.ClubMemberships m ON m.ClubID=cc.ClubID JOIN dbo.Users u ON u.UserID=m.UserID WHERE cc.CollaborationID=@CollaborationID AND m.UserID=@ActorUserID AND m.IsActive=1 AND u.IsActive=1) RETURN;
 SELECT cc.CollaborationID,cc.ClubID,c.ClubName,cc.InvitationStatus,cc.Responsibility,cc.InvitedAt,cc.RespondedAt,cc.ResponseNote
 FROM dbo.CollaborationClubs cc JOIN dbo.Clubs c ON c.ClubID=cc.ClubID WHERE cc.CollaborationID=@CollaborationID ORDER BY cc.InvitedAt,cc.ClubID;
END;
GO
IF OBJECT_ID(N'dbo.usp_Collaboration_Tasks',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Collaboration_Tasks AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Collaboration_Tasks @CollaborationID INT,@ActorUserID INT AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.CollaborationClubs cc JOIN dbo.ClubMemberships m ON m.ClubID=cc.ClubID JOIN dbo.Users u ON u.UserID=m.UserID WHERE cc.CollaborationID=@CollaborationID AND cc.InvitationStatus=N'Accepted' AND m.UserID=@ActorUserID AND m.IsActive=1 AND u.IsActive=1) RETURN;
 SELECT t.CollaborationTaskID,t.CollaborationID,t.AssignedClubID,c.ClubName AS AssignedClubName,t.Title,t.Description,t.Status,t.DueDate,t.CreatedByUserID,t.CreatedAt,t.UpdatedAt
 FROM dbo.CollaborationTasks t JOIN dbo.Clubs c ON c.ClubID=t.AssignedClubID WHERE t.CollaborationID=@CollaborationID ORDER BY t.DueDate,t.CollaborationTaskID;
END;
GO
IF OBJECT_ID(N'dbo.usp_Collaboration_ActiveClubs',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Collaboration_ActiveClubs AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Collaboration_ActiveClubs @ActorUserID INT AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1) RETURN;
 SELECT c.ClubID,c.ClubName FROM dbo.Clubs c WHERE c.IsActive=1
 ORDER BY c.ClubName;
END;
GO
IF OBJECT_ID(N'dbo.usp_Collaboration_Task_Update',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Collaboration_Task_Update AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Collaboration_Task_Update @CollaborationTaskID INT,@Status NVARCHAR(20),@ActorUserID INT AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @Status IS NULL OR @Status NOT IN(N'Open',N'InProgress',N'Blocked',N'Completed') THROW 52812,N'Geçersiz görev durumu.',1;
 BEGIN TRY
  BEGIN TRANSACTION;
  DECLARE @Current NVARCHAR(20),@CollaborationID INT,@AssignedClubID INT,@OwnerClubID INT,@CollaborationStatus NVARCHAR(20);
  SELECT @Current=t.Status,@CollaborationID=t.CollaborationID,@AssignedClubID=t.AssignedClubID,@OwnerClubID=c.CreatedByClubID,@CollaborationStatus=c.Status
  FROM dbo.CollaborationTasks t WITH(UPDLOCK,HOLDLOCK) JOIN dbo.Collaborations c WITH(UPDLOCK,HOLDLOCK) ON c.CollaborationID=t.CollaborationID WHERE t.CollaborationTaskID=@CollaborationTaskID;
  IF @Current IS NULL THROW 52813,N'Görev bulunamadı.',1;
  IF @CollaborationStatus<>N'Open' THROW 52826,N'Kapalı iş birliğinin görevleri güncellenemez.',1;
  IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID JOIN dbo.CollaborationClubs cc ON cc.CollaborationID=@CollaborationID AND cc.ClubID=m.ClubID AND cc.InvitationStatus=N'Accepted'
   WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative' AND m.ClubID IN(@AssignedClubID,@OwnerClubID)) THROW 52811,N'Görev güncelleme yetkisi yok.',1;
  IF @Current=N'Completed' OR (@Current=N'Open' AND @Status NOT IN(N'InProgress',N'Blocked')) OR (@Current=N'InProgress' AND @Status NOT IN(N'Blocked',N'Completed')) OR (@Current=N'Blocked' AND @Status NOT IN(N'InProgress',N'Completed'))
   THROW 52814,N'Geçersiz görev durum geçişi.',1;
  UPDATE dbo.CollaborationTasks SET Status=@Status,UpdatedAt=SYSDATETIME() WHERE CollaborationTaskID=@CollaborationTaskID;
  COMMIT;
  SELECT CollaborationTaskID,CollaborationID,AssignedClubID,Title,Description,Status,DueDate,CreatedByUserID,CreatedAt,UpdatedAt FROM dbo.CollaborationTasks WHERE CollaborationTaskID=@CollaborationTaskID;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH
END;
GO

/* A09 corporate memory. Additive/idempotent SQL Server 2016+ migration. */
USE Societas_Import;
GO
SET XACT_ABORT ON;
IF OBJECT_ID(N'dbo.Users',N'U') IS NULL OR OBJECT_ID(N'dbo.Clubs',N'U') IS NULL OR OBJECT_ID(N'dbo.ClubMemberships',N'U') IS NULL OR OBJECT_ID(N'dbo.UserRoles',N'U') IS NULL OR OBJECT_ID(N'dbo.Roles',N'U') IS NULL
 THROW 52900,N'A09 temel Users/Clubs/ClubMemberships/roles şeması bulunamadı.',1;
GO
BEGIN TRANSACTION;
IF OBJECT_ID(N'dbo.ClubDocuments',N'U') IS NULL CREATE TABLE dbo.ClubDocuments(
 DocumentID int IDENTITY(1,1) NOT NULL CONSTRAINT PK_ClubDocuments PRIMARY KEY, ClubID int NOT NULL, UploadedByUserID int NOT NULL,
 Title nvarchar(160) NOT NULL, Description nvarchar(1000) NULL, Category nvarchar(40) NOT NULL,
 StorageKey uniqueidentifier NOT NULL CONSTRAINT DF_ClubDocuments_StorageKey DEFAULT NEWID(), OriginalFileName nvarchar(255) NOT NULL,
 MediaType nvarchar(100) NOT NULL, FileSize int NOT NULL, CreatedAt datetime2(0) NOT NULL CONSTRAINT DF_ClubDocuments_CreatedAt DEFAULT SYSDATETIME(),
 UpdatedAt datetime2(0) NOT NULL CONSTRAINT DF_ClubDocuments_UpdatedAt DEFAULT SYSDATETIME(), IsArchived bit NOT NULL CONSTRAINT DF_ClubDocuments_Archived DEFAULT 0,
 CONSTRAINT UQ_ClubDocuments_StorageKey UNIQUE(StorageKey), CONSTRAINT FK_ClubDocuments_Club FOREIGN KEY(ClubID) REFERENCES dbo.Clubs(ClubID),
 CONSTRAINT FK_ClubDocuments_Uploader FOREIGN KEY(UploadedByUserID) REFERENCES dbo.Users(UserID), CONSTRAINT CK_ClubDocuments_Size CHECK(FileSize BETWEEN 1 AND 10485760),
 CONSTRAINT CK_ClubDocuments_Category CHECK(Category IN(N'General',N'Minutes',N'Finance',N'Policy',N'Handover')));
IF OBJECT_ID(N'dbo.ClubDecisions',N'U') IS NULL CREATE TABLE dbo.ClubDecisions(
 DecisionID int IDENTITY(1,1) NOT NULL CONSTRAINT PK_ClubDecisions PRIMARY KEY, ClubID int NOT NULL, RecordedByUserID int NOT NULL,
 Title nvarchar(160) NOT NULL, Detail nvarchar(4000) NOT NULL, DecisionDate date NOT NULL, DecisionNumber nvarchar(60) NULL,
 MeetingReference nvarchar(160) NULL, RelatedDocumentID int NULL, CreatedAt datetime2(0) NOT NULL CONSTRAINT DF_ClubDecisions_CreatedAt DEFAULT SYSDATETIME(), IsArchived bit NOT NULL CONSTRAINT DF_ClubDecisions_Archived DEFAULT 0,
 CONSTRAINT FK_ClubDecisions_Club FOREIGN KEY(ClubID) REFERENCES dbo.Clubs(ClubID), CONSTRAINT FK_ClubDecisions_User FOREIGN KEY(RecordedByUserID) REFERENCES dbo.Users(UserID),
 CONSTRAINT FK_ClubDecisions_Document FOREIGN KEY(RelatedDocumentID) REFERENCES dbo.ClubDocuments(DocumentID));
IF OBJECT_ID(N'dbo.ClubTasks',N'U') IS NULL CREATE TABLE dbo.ClubTasks(
 TaskID int IDENTITY(1,1) NOT NULL CONSTRAINT PK_ClubTasks PRIMARY KEY, ClubID int NOT NULL, Title nvarchar(160) NOT NULL, Description nvarchar(2000) NULL,
 AssignedToUserID int NULL, CreatedByUserID int NOT NULL, DueDate date NULL, Status nvarchar(20) NOT NULL CONSTRAINT DF_ClubTasks_Status DEFAULT N'Open',
 Priority nvarchar(10) NOT NULL CONSTRAINT DF_ClubTasks_Priority DEFAULT N'Normal', RelatedDecisionID int NULL, RelatedDocumentID int NULL,
 CreatedAt datetime2(0) NOT NULL CONSTRAINT DF_ClubTasks_CreatedAt DEFAULT SYSDATETIME(), UpdatedAt datetime2(0) NOT NULL CONSTRAINT DF_ClubTasks_UpdatedAt DEFAULT SYSDATETIME(), CompletedAt datetime2(0) NULL,
 CONSTRAINT FK_ClubTasks_Club FOREIGN KEY(ClubID) REFERENCES dbo.Clubs(ClubID), CONSTRAINT FK_ClubTasks_Assignee FOREIGN KEY(AssignedToUserID) REFERENCES dbo.Users(UserID),
 CONSTRAINT FK_ClubTasks_Creator FOREIGN KEY(CreatedByUserID) REFERENCES dbo.Users(UserID), CONSTRAINT FK_ClubTasks_Decision FOREIGN KEY(RelatedDecisionID) REFERENCES dbo.ClubDecisions(DecisionID),
 CONSTRAINT FK_ClubTasks_Document FOREIGN KEY(RelatedDocumentID) REFERENCES dbo.ClubDocuments(DocumentID), CONSTRAINT CK_ClubTasks_Status CHECK(Status IN(N'Open',N'InProgress',N'Completed',N'Cancelled')),
 CONSTRAINT CK_ClubTasks_Priority CHECK(Priority IN(N'Low',N'Normal',N'High')));
IF OBJECT_ID(N'dbo.ManagementHandovers',N'U') IS NULL CREATE TABLE dbo.ManagementHandovers(
 HandoverID int IDENTITY(1,1) NOT NULL CONSTRAINT PK_ManagementHandovers PRIMARY KEY, ClubID int NOT NULL, CreatedByUserID int NOT NULL,
 OutgoingUserID int NOT NULL, IncomingUserID int NOT NULL, Title nvarchar(160) NOT NULL, Notes nvarchar(4000) NULL, StartDate date NULL,
 HandoverDate date NULL, Status nvarchar(20) NOT NULL CONSTRAINT DF_ManagementHandovers_Status DEFAULT N'Draft',
 OutgoingConfirmedAt datetime2(0) NULL, IncomingConfirmedAt datetime2(0) NULL, CreatedAt datetime2(0) NOT NULL CONSTRAINT DF_ManagementHandovers_CreatedAt DEFAULT SYSDATETIME(), UpdatedAt datetime2(0) NOT NULL CONSTRAINT DF_ManagementHandovers_UpdatedAt DEFAULT SYSDATETIME(),
 CONSTRAINT FK_ManagementHandovers_Club FOREIGN KEY(ClubID) REFERENCES dbo.Clubs(ClubID), CONSTRAINT FK_ManagementHandovers_Creator FOREIGN KEY(CreatedByUserID) REFERENCES dbo.Users(UserID),
 CONSTRAINT FK_ManagementHandovers_Outgoing FOREIGN KEY(OutgoingUserID) REFERENCES dbo.Users(UserID), CONSTRAINT FK_ManagementHandovers_Incoming FOREIGN KEY(IncomingUserID) REFERENCES dbo.Users(UserID),
 CONSTRAINT CK_ManagementHandovers_Status CHECK(Status IN(N'Draft',N'InProgress',N'Completed',N'Cancelled')), CONSTRAINT CK_ManagementHandovers_Parties CHECK(OutgoingUserID<>IncomingUserID));
IF OBJECT_ID(N'dbo.HandoverDocuments',N'U') IS NULL CREATE TABLE dbo.HandoverDocuments(HandoverID int NOT NULL, DocumentID int NOT NULL, CONSTRAINT PK_HandoverDocuments PRIMARY KEY(HandoverID,DocumentID), CONSTRAINT FK_HandoverDocuments_H FOREIGN KEY(HandoverID) REFERENCES dbo.ManagementHandovers(HandoverID), CONSTRAINT FK_HandoverDocuments_D FOREIGN KEY(DocumentID) REFERENCES dbo.ClubDocuments(DocumentID));
IF OBJECT_ID(N'dbo.HandoverDecisions',N'U') IS NULL CREATE TABLE dbo.HandoverDecisions(HandoverID int NOT NULL, DecisionID int NOT NULL, CONSTRAINT PK_HandoverDecisions PRIMARY KEY(HandoverID,DecisionID), CONSTRAINT FK_HandoverDecisions_H FOREIGN KEY(HandoverID) REFERENCES dbo.ManagementHandovers(HandoverID), CONSTRAINT FK_HandoverDecisions_D FOREIGN KEY(DecisionID) REFERENCES dbo.ClubDecisions(DecisionID));
IF OBJECT_ID(N'dbo.HandoverTasks',N'U') IS NULL CREATE TABLE dbo.HandoverTasks(HandoverID int NOT NULL, TaskID int NOT NULL, CONSTRAINT PK_HandoverTasks PRIMARY KEY(HandoverID,TaskID), CONSTRAINT FK_HandoverTasks_H FOREIGN KEY(HandoverID) REFERENCES dbo.ManagementHandovers(HandoverID), CONSTRAINT FK_HandoverTasks_T FOREIGN KEY(TaskID) REFERENCES dbo.ClubTasks(TaskID));
COMMIT;
GO
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ClubDocuments') AND name=N'IX_ClubDocuments_Club_Created') CREATE INDEX IX_ClubDocuments_Club_Created ON dbo.ClubDocuments(ClubID,CreatedAt DESC) INCLUDE(Title,Category,IsArchived);
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ClubDecisions') AND name=N'IX_ClubDecisions_Club_Date') CREATE INDEX IX_ClubDecisions_Club_Date ON dbo.ClubDecisions(ClubID,DecisionDate DESC) INCLUDE(Title,IsArchived);
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ClubTasks') AND name=N'IX_ClubTasks_Club_Status_Due') CREATE INDEX IX_ClubTasks_Club_Status_Due ON dbo.ClubTasks(ClubID,Status,DueDate);
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ManagementHandovers') AND name=N'IX_ManagementHandovers_Club_Created') CREATE INDEX IX_ManagementHandovers_Club_Created ON dbo.ManagementHandovers(ClubID,CreatedAt DESC) INCLUDE(Status,Title);
GO
/* Persist required DML options in every stored procedure module. A handover
   completion updates ClubMemberships, which has a filtered unique index. */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE dbo.usp_A09_List @Kind nvarchar(20),@ClubID int,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1) THROW 52901,N'Aktif kulüp üyeliği bulunamadı.',1;
 IF @Kind=N'Documents' SELECT DocumentID,ClubID,UploadedByUserID,Title,Description,Category,OriginalFileName,MediaType,FileSize,CreatedAt,UpdatedAt FROM dbo.ClubDocuments WHERE ClubID=@ClubID AND IsArchived=0 ORDER BY CreatedAt DESC;
 ELSE IF @Kind=N'Decisions' SELECT DecisionID,ClubID,RecordedByUserID,Title,Detail,DecisionDate,DecisionNumber,MeetingReference,RelatedDocumentID,CreatedAt FROM dbo.ClubDecisions WHERE ClubID=@ClubID AND IsArchived=0 ORDER BY DecisionDate DESC,DecisionID DESC;
 ELSE IF @Kind=N'Tasks' SELECT TaskID,ClubID,Title,Description,AssignedToUserID,CreatedByUserID,DueDate,Status,Priority,RelatedDecisionID,RelatedDocumentID,CreatedAt,UpdatedAt FROM dbo.ClubTasks WHERE ClubID=@ClubID ORDER BY CASE WHEN Status IN(N'Completed',N'Cancelled') THEN 1 ELSE 0 END,DueDate,TaskID;
 ELSE IF @Kind=N'Handovers' SELECT HandoverID,ClubID,CreatedByUserID,OutgoingUserID,IncomingUserID,Title,Notes,StartDate,HandoverDate,Status,OutgoingConfirmedAt,IncomingConfirmedAt,CreatedAt,UpdatedAt FROM dbo.ManagementHandovers WHERE ClubID=@ClubID ORDER BY CreatedAt DESC;
 ELSE THROW 52902,N'Bilinmeyen kayıt türü.',1;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_A09_CreateDocument @ClubID int,@ActorUserID int,@Title nvarchar(160),@Description nvarchar(1000),@Category nvarchar(40),@StorageKey uniqueidentifier,@OriginalFileName nvarchar(255),@MediaType nvarchar(100),@FileSize int AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative') THROW 52903,N'Belge eklemek için kulüp temsilcisi olmalısınız.',1;
 INSERT dbo.ClubDocuments(ClubID,UploadedByUserID,Title,Description,Category,StorageKey,OriginalFileName,MediaType,FileSize) VALUES(@ClubID,@ActorUserID,@Title,@Description,@Category,@StorageKey,@OriginalFileName,@MediaType,@FileSize);
 SELECT CAST(SCOPE_IDENTITY() AS int) DocumentID,@StorageKey StorageKey;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_A09_DocumentDownload @DocumentID int,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON;
 SELECT d.StorageKey,d.OriginalFileName,d.MediaType,d.FileSize FROM dbo.ClubDocuments d JOIN dbo.ClubMemberships m ON m.ClubID=d.ClubID AND m.UserID=@ActorUserID AND m.IsActive=1 JOIN dbo.Users u ON u.UserID=m.UserID AND u.IsActive=1 WHERE d.DocumentID=@DocumentID AND d.IsArchived=0;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_A09_DocumentUpdate @DocumentID int,@ActorUserID int,@Title nvarchar(160),@Description nvarchar(1000),@Category nvarchar(40),@Archive bit AS
BEGIN
 SET NOCOUNT ON; DECLARE @ClubID int=(SELECT ClubID FROM dbo.ClubDocuments WHERE DocumentID=@DocumentID AND IsArchived=0);
 IF @ClubID IS NULL THROW 52904,N'Belge bulunamadı.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative') THROW 52903,N'Belgeyi güncellemek için kulüp temsilcisi olmalısınız.',1;
 UPDATE dbo.ClubDocuments SET Title=COALESCE(@Title,Title),Description=CASE WHEN @Archive=1 THEN Description ELSE @Description END,Category=COALESCE(@Category,Category),IsArchived=COALESCE(@Archive,IsArchived),UpdatedAt=SYSDATETIME() WHERE DocumentID=@DocumentID;
 SELECT DocumentID,ClubID,Title,Description,Category,OriginalFileName,FileSize,IsArchived,UpdatedAt FROM dbo.ClubDocuments WHERE DocumentID=@DocumentID;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_A09_CreateDecision @ClubID int,@ActorUserID int,@Title nvarchar(160),@Detail nvarchar(4000),@DecisionDate date,@DecisionNumber nvarchar(60),@MeetingReference nvarchar(160),@RelatedDocumentID int AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative') THROW 52903,N'Karar kaydetmek için kulüp temsilcisi olmalısınız.',1;
 IF @RelatedDocumentID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM dbo.ClubDocuments WHERE DocumentID=@RelatedDocumentID AND ClubID=@ClubID AND IsArchived=0) THROW 52904,N'İlişkili belge bulunamadı.',1;
 INSERT dbo.ClubDecisions(ClubID,RecordedByUserID,Title,Detail,DecisionDate,DecisionNumber,MeetingReference,RelatedDocumentID) VALUES(@ClubID,@ActorUserID,@Title,@Detail,@DecisionDate,@DecisionNumber,@MeetingReference,@RelatedDocumentID);
 SELECT CAST(SCOPE_IDENTITY() AS int) DecisionID;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_A09_DecisionUpdate @DecisionID int,@ActorUserID int,@Title nvarchar(160),@Detail nvarchar(4000),@DecisionDate date,@Archive bit AS
BEGIN
 SET NOCOUNT ON; DECLARE @ClubID int=(SELECT ClubID FROM dbo.ClubDecisions WHERE DecisionID=@DecisionID AND IsArchived=0);
 IF @ClubID IS NULL THROW 52904,N'Karar bulunamadı.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative') THROW 52903,N'Kararı güncellemek için kulüp temsilcisi olmalısınız.',1;
 UPDATE dbo.ClubDecisions SET Title=COALESCE(@Title,Title),Detail=COALESCE(@Detail,Detail),DecisionDate=COALESCE(@DecisionDate,DecisionDate),IsArchived=COALESCE(@Archive,IsArchived) WHERE DecisionID=@DecisionID;
 SELECT * FROM dbo.ClubDecisions WHERE DecisionID=@DecisionID;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_A09_CreateTask @ClubID int,@ActorUserID int,@Title nvarchar(160),@Description nvarchar(2000),@AssignedToUserID int,@DueDate date,@Priority nvarchar(10),@RelatedDecisionID int,@RelatedDocumentID int AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative') THROW 52903,N'Görev oluşturmak için kulüp temsilcisi olmalısınız.',1;
 IF @AssignedToUserID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM dbo.ClubMemberships WHERE ClubID=@ClubID AND UserID=@AssignedToUserID AND IsActive=1) THROW 52905,N'Atanan kullanıcı aktif kulüp üyesi değil.',1;
 IF @RelatedDecisionID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM dbo.ClubDecisions WHERE DecisionID=@RelatedDecisionID AND ClubID=@ClubID) THROW 52904,N'İlişkili karar bulunamadı.',1;
 IF @RelatedDocumentID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM dbo.ClubDocuments WHERE DocumentID=@RelatedDocumentID AND ClubID=@ClubID AND IsArchived=0) THROW 52904,N'İlişkili belge bulunamadı.',1;
 INSERT dbo.ClubTasks(ClubID,Title,Description,AssignedToUserID,CreatedByUserID,DueDate,Priority,RelatedDecisionID,RelatedDocumentID) VALUES(@ClubID,@Title,@Description,@AssignedToUserID,@ActorUserID,@DueDate,@Priority,@RelatedDecisionID,@RelatedDocumentID);
 SELECT CAST(SCOPE_IDENTITY() AS int) TaskID;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_A09_UpdateTask @TaskID int,@ActorUserID int,@Status nvarchar(20),@Title nvarchar(160),@Description nvarchar(2000),@AssignedToUserID int,@SetAssignee bit,@DueDate date,@SetDueDate bit,@Priority nvarchar(10) AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 DECLARE @ClubID int,@Old nvarchar(20); SELECT @ClubID=ClubID,@Old=Status FROM dbo.ClubTasks WITH(UPDLOCK,HOLDLOCK) WHERE TaskID=@TaskID;
 IF @ClubID IS NULL THROW 52906,N'Görev bulunamadı.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative') THROW 52903,N'Görevi güncellemek için kulüp temsilcisi olmalısınız.',1;
 IF @Status<>@Old AND NOT((@Old=N'Open' AND @Status IN(N'InProgress',N'Cancelled')) OR (@Old=N'InProgress' AND @Status IN(N'Completed',N'Cancelled'))) THROW 52907,N'Geçersiz görev durum geçişi.',1;
 IF @SetAssignee=1 AND @AssignedToUserID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM dbo.ClubMemberships WHERE ClubID=@ClubID AND UserID=@AssignedToUserID AND IsActive=1) THROW 52905,N'Atanan kullanıcı aktif kulüp üyesi değil.',1;
 UPDATE dbo.ClubTasks SET Status=@Status,Title=COALESCE(@Title,Title),Description=COALESCE(@Description,Description),AssignedToUserID=CASE WHEN @SetAssignee=1 THEN @AssignedToUserID ELSE AssignedToUserID END,DueDate=CASE WHEN @SetDueDate=1 THEN @DueDate ELSE DueDate END,Priority=COALESCE(@Priority,Priority),UpdatedAt=SYSDATETIME(),CompletedAt=CASE WHEN @Status=N'Completed' THEN SYSDATETIME() WHEN @Status<>N'Completed' THEN NULL ELSE CompletedAt END WHERE TaskID=@TaskID;
 SELECT * FROM dbo.ClubTasks WHERE TaskID=@TaskID;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_A09_CreateHandover @ClubID int,@ActorUserID int,@OutgoingUserID int,@IncomingUserID int,@Title nvarchar(160),@Notes nvarchar(4000),@StartDate date AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @OutgoingUserID=@IncomingUserID THROW 52908,N'Devreden ve devralan farklı kullanıcılar olmalıdır.',1;
 IF @ActorUserID<>@OutgoingUserID THROW 52903,N'Devir taslağını mevcut temsilci devreden adına oluşturmalıdır.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@OutgoingUserID AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative') THROW 52903,N'Devir taslağı için devreden aktif kulüp temsilcisi olmalıdır.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@IncomingUserID AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Member' AND r.RoleName=N'Club Representative') THROW 52909,N'Devralan, aynı kulübün aktif üyesi ve temsilci rolüne sahip olmalıdır.',1;
 INSERT dbo.ManagementHandovers(ClubID,CreatedByUserID,OutgoingUserID,IncomingUserID,Title,Notes,StartDate) VALUES(@ClubID,@ActorUserID,@OutgoingUserID,@IncomingUserID,@Title,@Notes,@StartDate);
 SELECT CAST(SCOPE_IDENTITY() AS int) HandoverID;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_A09_HandoverLink @HandoverID int,@ActorUserID int,@Kind nvarchar(20),@RecordID int AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 DECLARE @ClubID int,@Status nvarchar(20); SELECT @ClubID=ClubID,@Status=Status FROM dbo.ManagementHandovers WHERE HandoverID=@HandoverID;
 IF @ClubID IS NULL THROW 52910,N'Devir kaydı bulunamadı.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative') THROW 52903,N'Devir kaydı için yetkili temsilci olmalısınız.',1;
 IF @Status NOT IN(N'Draft',N'InProgress') THROW 52911,N'Tamamlanmış veya iptal edilmiş devre kayıt eklenemez.',1;
 IF @Kind=N'Document' AND EXISTS(SELECT 1 FROM dbo.ClubDocuments WHERE DocumentID=@RecordID AND ClubID=@ClubID AND IsArchived=0) INSERT dbo.HandoverDocuments VALUES(@HandoverID,@RecordID);
 ELSE IF @Kind=N'Decision' AND EXISTS(SELECT 1 FROM dbo.ClubDecisions WHERE DecisionID=@RecordID AND ClubID=@ClubID AND IsArchived=0) INSERT dbo.HandoverDecisions VALUES(@HandoverID,@RecordID);
 ELSE IF @Kind=N'Task' AND EXISTS(SELECT 1 FROM dbo.ClubTasks WHERE TaskID=@RecordID AND ClubID=@ClubID AND Status IN(N'Open',N'InProgress')) INSERT dbo.HandoverTasks VALUES(@HandoverID,@RecordID);
 ELSE THROW 52912,N'Kayıt bu kulübe ait değil, bulunamadı veya açık görev değil.',1;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_A09_HandoverTransition @HandoverID int,@ActorUserID int,@Status nvarchar(20),@HandoverDate date AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 DECLARE @ClubID int,@Old nvarchar(20),@Out int,@In int,@OC datetime2,@IC datetime2;
 SELECT @ClubID=ClubID,@Old=Status,@Out=OutgoingUserID,@In=IncomingUserID,@OC=OutgoingConfirmedAt,@IC=IncomingConfirmedAt FROM dbo.ManagementHandovers WITH(UPDLOCK,HOLDLOCK) WHERE HandoverID=@HandoverID;
 IF @ClubID IS NULL THROW 52910,N'Devir kaydı bulunamadı.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative') THROW 52903,N'Devir kaydı için yetkili temsilci olmalısınız.',1;
 IF @Status=N'InProgress' AND @Old=N'Draft' UPDATE dbo.ManagementHandovers SET Status=N'InProgress',StartDate=COALESCE(StartDate,CONVERT(date,SYSDATETIME())),UpdatedAt=SYSDATETIME() WHERE HandoverID=@HandoverID;
 ELSE IF @Status=N'Cancelled' AND @Old IN(N'Draft',N'InProgress') UPDATE dbo.ManagementHandovers SET Status=N'Cancelled',UpdatedAt=SYSDATETIME() WHERE HandoverID=@HandoverID;
 ELSE IF @Status=N'Completed' AND @Old=N'InProgress' AND @ActorUserID=@Out AND @OC IS NOT NULL AND @IC IS NOT NULL AND @HandoverDate IS NOT NULL
 BEGIN
  IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@In AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Member' AND r.RoleName=N'Club Representative') THROW 52913,N'Devralan hâlâ kulübün aktif üyesi değil; devir tamamlanamaz.',1;
  BEGIN TRANSACTION;
  UPDATE dbo.ClubMemberships SET MembershipType=N'Member' WHERE ClubID=@ClubID AND UserID=@Out AND IsActive=1 AND MembershipType=N'Representative';
  IF @@ROWCOUNT<>1 THROW 52913,N'Devredenin aktif temsilci üyeliği değişti; devir tamamlanamadı.',1;
  UPDATE dbo.ClubMemberships SET MembershipType=N'Representative' WHERE ClubID=@ClubID AND UserID=@In AND IsActive=1 AND MembershipType=N'Member';
  IF @@ROWCOUNT<>1 THROW 52913,N'Devralanın aktif üyeliği değişti; devir tamamlanamadı.',1;
  UPDATE dbo.ManagementHandovers SET Status=N'Completed',HandoverDate=@HandoverDate,UpdatedAt=SYSDATETIME() WHERE HandoverID=@HandoverID;
  COMMIT;
 END
 ELSE THROW 52913,N'Geçersiz devir geçişi veya gerekli taraf onayları eksik.',1;
 SELECT * FROM dbo.ManagementHandovers WHERE HandoverID=@HandoverID;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_A09_HandoverConfirm @HandoverID int,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 BEGIN TRANSACTION;
 DECLARE @Status nvarchar(20),@Out int,@In int; SELECT @Status=Status,@Out=OutgoingUserID,@In=IncomingUserID FROM dbo.ManagementHandovers WITH(UPDLOCK,HOLDLOCK) WHERE HandoverID=@HandoverID;
 IF @Status IS NULL THROW 52910,N'Devir kaydı bulunamadı.',1;
 IF @Status<>N'InProgress' THROW 52913,N'Yalnızca devam eden devir onaylanabilir.',1;
 IF @ActorUserID NOT IN(@Out,@In) THROW 52903,N'Yalnızca devreden veya devralan kullanıcı onay verebilir.',1;
 DECLARE @ClubID int=(SELECT ClubID FROM dbo.ManagementHandovers WHERE HandoverID=@HandoverID);
 IF @ActorUserID=@Out AND NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@Out AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative') THROW 52903,N'Devreden artık bu kulübün aktif temsilcisi değil.',1;
 IF @ActorUserID=@In AND NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships m ON m.UserID=u.UserID JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE u.UserID=@In AND u.IsActive=1 AND m.ClubID=@ClubID AND m.IsActive=1 AND m.MembershipType=N'Member' AND r.RoleName=N'Club Representative') THROW 52903,N'Devralan aktif kulüp üyesi değil veya temsilci adayı rolü yok.',1;
 IF @ActorUserID=@Out UPDATE dbo.ManagementHandovers SET OutgoingConfirmedAt=COALESCE(OutgoingConfirmedAt,SYSDATETIME()),UpdatedAt=SYSDATETIME() WHERE HandoverID=@HandoverID;
 ELSE UPDATE dbo.ManagementHandovers SET IncomingConfirmedAt=COALESCE(IncomingConfirmedAt,SYSDATETIME()),UpdatedAt=SYSDATETIME() WHERE HandoverID=@HandoverID;
 COMMIT;
 SELECT * FROM dbo.ManagementHandovers WHERE HandoverID=@HandoverID;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_A09_HandoverDetail @HandoverID int,@ActorUserID int AS
BEGIN
 SET NOCOUNT ON; DECLARE @ClubID int=(SELECT ClubID FROM dbo.ManagementHandovers WHERE HandoverID=@HandoverID);
 IF @ClubID IS NULL OR NOT EXISTS(SELECT 1 FROM dbo.ClubMemberships m JOIN dbo.Users u ON u.UserID=m.UserID WHERE m.ClubID=@ClubID AND m.UserID=@ActorUserID AND m.IsActive=1 AND u.IsActive=1) THROW 52910,N'Devir kaydı bulunamadı veya erişim izniniz yok.',1;
 SELECT * FROM dbo.ManagementHandovers WHERE HandoverID=@HandoverID;
 SELECT d.DocumentID,d.Title,d.OriginalFileName FROM dbo.HandoverDocuments x JOIN dbo.ClubDocuments d ON d.DocumentID=x.DocumentID WHERE x.HandoverID=@HandoverID;
 SELECT d.DecisionID,d.Title,d.DecisionDate FROM dbo.HandoverDecisions x JOIN dbo.ClubDecisions d ON d.DecisionID=x.DecisionID WHERE x.HandoverID=@HandoverID;
 SELECT t.TaskID,t.Title,t.Status,t.DueDate FROM dbo.HandoverTasks x JOIN dbo.ClubTasks t ON t.TaskID=x.TaskID WHERE x.HandoverID=@HandoverID;
END;
GO

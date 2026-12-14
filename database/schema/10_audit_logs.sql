/* A10 append-only audit trail. Requires the existing Users/roles/application role.
   Apply only after a verified Societas backup. SQL Server 2016+ compatible. */
USE Societas_Import;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF OBJECT_ID(N'dbo.Users',N'U') IS NULL
 OR DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL
 THROW 55000,N'A10 requires dbo.Users and SocietasAppRole; no audit objects were installed.',1;
IF EXISTS(SELECT 1 FROM (VALUES
 (N'UserRoles'),(N'Roles'),(N'Clubs'),(N'ClubMemberships'),(N'Events'),(N'HallAllocations'),
 (N'EventParticipants'),(N'ClubBudgets'),(N'ExpenseRequests'),(N'Payments'),
 (N'Collaborations'),(N'CollaborationClubs'),(N'CollaborationTasks'),
 (N'ClubDocuments'),(N'ClubDecisions'),(N'ClubTasks'),(N'ManagementHandovers'),
 (N'HandoverDocuments'),(N'HandoverDecisions'),(N'HandoverTasks')) Required(TableName)
 WHERE OBJECT_ID(N'dbo.'+Required.TableName,N'U') IS NULL)
 THROW 55001,N'A10 migration requires the actual A05-A09 business tables; no audit objects were installed.',1;
GO
BEGIN TRANSACTION;
IF OBJECT_ID(N'dbo.AuditSigningKeys',N'U') IS NULL
 CREATE TABLE dbo.AuditSigningKeys(
   KeyID tinyint NOT NULL CONSTRAINT PK_AuditSigningKeys PRIMARY KEY,
   SigningKey varbinary(32) NOT NULL,
   CreatedAtUtc datetime2(3) NOT NULL CONSTRAINT DF_AuditSigningKeys_CreatedAt DEFAULT SYSUTCDATETIME(),
   CONSTRAINT CK_AuditSigningKeys_Singleton CHECK(KeyID=1),
   CONSTRAINT CK_AuditSigningKeys_KeyLength CHECK(DATALENGTH(SigningKey)=32));
IF OBJECT_ID(N'dbo.AuditLogs',N'U') IS NULL
 CREATE TABLE dbo.AuditLogs(
   AuditLogID bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_AuditLogs PRIMARY KEY,
   ActorKind varchar(12) NOT NULL,
   ActorUserID int NULL,
   ActorPrincipal sysname NULL,
   OccurredAtUtc datetime2(3) NOT NULL CONSTRAINT DF_AuditLogs_OccurredAt DEFAULT SYSUTCDATETIME(),
   Module varchar(24) NOT NULL,
   ActionName varchar(32) NOT NULL,
   EntityType sysname NULL,
   EntityID nvarchar(100) NULL,
   Outcome varchar(12) NOT NULL,
   ErrorCode varchar(32) NULL,
   CorrelationID uniqueidentifier NOT NULL,
   CONSTRAINT CK_AuditLogs_ActorKind CHECK(ActorKind IN('USER','ANONYMOUS','SYSTEM','DATABASE')),
   CONSTRAINT CK_AuditLogs_ActorShape CHECK((ActorKind='USER' AND ActorUserID IS NOT NULL) OR (ActorKind<>'USER' AND ActorUserID IS NULL)),
   CONSTRAINT CK_AuditLogs_Module CHECK(Module IN('AUTH','AUTHORIZATION','EVENTS','RESOURCES','PARTICIPANTS','FINANCE','A08','A09')),
   CONSTRAINT CK_AuditLogs_Action CHECK(ActionName IN('CREATED','UPDATED','STATUS_CHANGED','DELETED','ACCESS_GRANTED','LOGIN_SUCCEEDED','LOGIN_FAILED','LOGOUT','ACCESS_DENIED','REQUEST_REJECTED','REQUEST_ERROR')),
   CONSTRAINT CK_AuditLogs_Outcome CHECK(Outcome IN('SUCCESS','DENIED','REJECTED','ERROR')),
   CONSTRAINT CK_AuditLogs_ErrorCode CHECK(ErrorCode IS NULL OR ErrorCode NOT LIKE '%[^A-Z0-9_-]%'));
COMMIT;
GO
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.AuditLogs') AND name=N'IX_AuditLogs_OccurredAt')
 CREATE INDEX IX_AuditLogs_OccurredAt ON dbo.AuditLogs(OccurredAtUtc DESC,AuditLogID DESC) INCLUDE(Module,ActionName,Outcome,ActorUserID,EntityType,EntityID);
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.AuditLogs') AND name=N'IX_AuditLogs_Actor')
 CREATE INDEX IX_AuditLogs_Actor ON dbo.AuditLogs(ActorUserID,OccurredAtUtc DESC,AuditLogID DESC) INCLUDE(Module,ActionName,Outcome,EntityType,EntityID);
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.AuditLogs') AND name=N'IX_AuditLogs_Entity')
 CREATE INDEX IX_AuditLogs_Entity ON dbo.AuditLogs(EntityType,EntityID,OccurredAtUtc DESC,AuditLogID DESC) INCLUDE(Module,ActionName,Outcome,ActorUserID);
GO
CREATE OR ALTER FUNCTION dbo.fn_AuditHmacSha256(@Message varbinary(8000),@SigningKey varbinary(64))
RETURNS varbinary(32)
AS
BEGIN
 IF @Message IS NULL OR @SigningKey IS NULL RETURN NULL;
 IF DATALENGTH(@SigningKey)>64 SET @SigningKey=HASHBYTES('SHA2_256',@SigningKey);
 DECLARE @I int=1,@Byte tinyint,@InnerPad varbinary(64)=0x,@OuterPad varbinary(64)=0x,@InnerHash varbinary(32);
 WHILE @I<=64
 BEGIN
   SET @Byte=CASE WHEN @I<=DATALENGTH(@SigningKey) THEN CONVERT(tinyint,SUBSTRING(@SigningKey,@I,1)) ELSE 0 END;
   SET @InnerPad=@InnerPad+CONVERT(binary(1),@Byte ^ 54);
   SET @OuterPad=@OuterPad+CONVERT(binary(1),@Byte ^ 92);
   SET @I+=1;
 END;
 SET @InnerHash=HASHBYTES('SHA2_256',@InnerPad+@Message);
 RETURN HASHBYTES('SHA2_256',@OuterPad+@InnerHash);
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_Audit_ResolveContext
 @ActorKind varchar(12) OUTPUT,@ActorUserID int OUTPUT,@ActorPrincipal sysname OUTPUT,@CorrelationID uniqueidentifier OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @Kind varchar(12)=TRY_CONVERT(varchar(12),SESSION_CONTEXT(N'societas_actor_kind')),
   @UserID int=TRY_CONVERT(int,SESSION_CONTEXT(N'societas_actor_id')),
   @Request uniqueidentifier=TRY_CONVERT(uniqueidentifier,SESSION_CONTEXT(N'societas_correlation_id')),
   @Nonce uniqueidentifier=TRY_CONVERT(uniqueidentifier,SESSION_CONTEXT(N'societas_audit_nonce')),
   @SignatureHex varchar(64)=TRY_CONVERT(varchar(64),SESSION_CONTEXT(N'societas_audit_mac')),
   @Signature varbinary(32),
   @Key varbinary(32),@Message nvarchar(300),@Expected varbinary(32);
 IF @Kind IS NULL AND @UserID IS NULL AND @Request IS NULL AND @Nonce IS NULL AND @SignatureHex IS NULL
 BEGIN
   IF IS_SRVROLEMEMBER(N'sysadmin',ORIGINAL_LOGIN())<>1
     THROW 55010,N'Audit context is missing for an application database session.',1;
   SELECT @ActorKind='DATABASE',@ActorUserID=NULL,@ActorPrincipal=ORIGINAL_LOGIN(),@CorrelationID=NEWID();
   RETURN;
 END;
 SET @Signature=TRY_CONVERT(varbinary(32),@SignatureHex,2);
 IF @Kind NOT IN('USER','ANONYMOUS','SYSTEM') OR @Request IS NULL OR @Nonce IS NULL OR @Signature IS NULL OR LEN(@SignatureHex)<>64
   THROW 55011,N'Audit context is incomplete or invalid.',1;
 IF (@Kind='USER' AND (@UserID IS NULL OR @UserID<=0)) OR (@Kind<>'USER' AND @UserID IS NOT NULL)
   THROW 55012,N'Audit actor shape is invalid.',1;
 SELECT @Key=SigningKey FROM dbo.AuditSigningKeys WHERE KeyID=1;
 IF @Key IS NULL THROW 55013,N'Audit signing key is not provisioned.',1;
 SET @Message=CONCAT(@Kind,N'|',COALESCE(CONVERT(nvarchar(20),@UserID),N''),N'|',CONVERT(nvarchar(36),@Request),N'|',CONVERT(nvarchar(36),@Nonce));
 SET @Expected=dbo.fn_AuditHmacSha256(CONVERT(varbinary(8000),@Message),@Key);
 IF @Expected IS NULL OR @Expected<>@Signature THROW 55014,N'Audit actor assertion is invalid.',1;
 SELECT @ActorKind=@Kind,@ActorUserID=@UserID,@ActorPrincipal=NULL,@CorrelationID=@Request;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_Audit_Record
 @Module varchar(24),@ActionName varchar(32),@EntityType sysname=NULL,@EntityID nvarchar(100)=NULL,
 @Outcome varchar(12)='SUCCESS',@ErrorCode varchar(32)=NULL
WITH EXECUTE AS OWNER
AS
BEGIN
 SET NOCOUNT ON;
 IF @Module NOT IN('AUTH','AUTHORIZATION','EVENTS','RESOURCES','PARTICIPANTS','FINANCE','A08','A09')
   THROW 55020,N'Unsupported audit module.',1;
 IF @ActionName NOT IN('CREATED','UPDATED','STATUS_CHANGED','DELETED','ACCESS_GRANTED','LOGIN_SUCCEEDED','LOGIN_FAILED','LOGOUT','ACCESS_DENIED','REQUEST_REJECTED','REQUEST_ERROR')
   THROW 55021,N'Unsupported audit action.',1;
 IF @Outcome NOT IN('SUCCESS','DENIED','REJECTED','ERROR') THROW 55022,N'Unsupported audit outcome.',1;
 IF @ErrorCode IS NOT NULL AND (@ErrorCode LIKE '%[^A-Z0-9_-]%' OR LEN(@ErrorCode)>32) THROW 55023,N'Invalid audit error classification.',1;
 DECLARE @ActorKind varchar(12),@ActorUserID int,@ActorPrincipal sysname,@CorrelationID uniqueidentifier;
 EXEC dbo.usp_Audit_ResolveContext @ActorKind OUTPUT,@ActorUserID OUTPUT,@ActorPrincipal OUTPUT,@CorrelationID OUTPUT;
 INSERT dbo.AuditLogs(ActorKind,ActorUserID,ActorPrincipal,Module,ActionName,EntityType,EntityID,Outcome,ErrorCode,CorrelationID)
 VALUES(@ActorKind,@ActorUserID,@ActorPrincipal,@Module,@ActionName,@EntityType,@EntityID,@Outcome,@ErrorCode,@CorrelationID);
 SELECT CONVERT(bigint,SCOPE_IDENTITY()) AS AuditLogID;
END;
GO
IF DATABASE_PRINCIPAL_ID(N'SocietasAuditReader') IS NULL CREATE ROLE SocietasAuditReader AUTHORIZATION dbo;
GO
CREATE OR ALTER PROCEDURE dbo.usp_Audit_List
 @FromUtc datetime2(3)=NULL,@ToUtc datetime2(3)=NULL,@ActorUserID int=NULL,@Module varchar(24)=NULL,
 @ActionName varchar(32)=NULL,@Outcome varchar(12)=NULL,@EntityType sysname=NULL,@EntityID nvarchar(100)=NULL,
 @Page int=1,@PageSize int=50
AS
BEGIN
 SET NOCOUNT ON;
 IF IS_ROLEMEMBER(N'SocietasAuditReader')<>1 THROW 55030,N'Audit history reader role is required.',1;
 IF @Page<1 OR @PageSize<1 OR @PageSize>200 THROW 55031,N'Invalid audit paging values.',1;
 SELECT AuditLogID,ActorKind,ActorUserID,ActorPrincipal,OccurredAtUtc,Module,ActionName,EntityType,EntityID,Outcome,ErrorCode,CorrelationID
 FROM dbo.AuditLogs
 WHERE (@FromUtc IS NULL OR OccurredAtUtc>=@FromUtc) AND (@ToUtc IS NULL OR OccurredAtUtc<@ToUtc)
   AND (@ActorUserID IS NULL OR ActorUserID=@ActorUserID) AND (@Module IS NULL OR Module=@Module)
   AND (@ActionName IS NULL OR ActionName=@ActionName) AND (@Outcome IS NULL OR Outcome=@Outcome)
   AND (@EntityType IS NULL OR EntityType=@EntityType) AND (@EntityID IS NULL OR EntityID=@EntityID)
 ORDER BY OccurredAtUtc DESC,AuditLogID DESC OFFSET (@Page-1)*@PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
END;
GO
/* Trigger-based success records participate in the business transaction. The key
   columns are read from each real table PK, so composite keys remain unambiguous. */
DECLARE @Map table(TableName sysname NOT NULL,Module varchar(24) NOT NULL,StatusColumn sysname NULL);
INSERT @Map(TableName,Module,StatusColumn) VALUES
 (N'Users','AUTHORIZATION',N'IsActive'),(N'UserRoles','AUTHORIZATION',NULL),(N'Roles','AUTHORIZATION',NULL),
 (N'Clubs','AUTHORIZATION',N'IsActive'),(N'ClubMemberships','AUTHORIZATION',N'MembershipType'),
 (N'Events','EVENTS',N'Status'),(N'HallAllocations','RESOURCES',N'AllocationStatus'),(N'Halls','RESOURCES',N'IsActive'),
 (N'EquipmentAllocations','RESOURCES',N'AllocationStatus'),(N'Equipment','RESOURCES',N'IsActive'),(N'Equipments','RESOURCES',N'IsActive'),
 (N'EventParticipants','PARTICIPANTS',N'Status'),(N'ClubBudgets','FINANCE',NULL),(N'ExpenseRequests','FINANCE',N'Status'),(N'Payments','FINANCE',NULL),
 (N'Collaborations','A08',N'Status'),(N'CollaborationClubs','A08',N'InvitationStatus'),(N'CollaborationTasks','A08',N'Status'),
 (N'ClubDocuments','A09',N'IsArchived'),(N'ClubDecisions','A09',N'IsArchived'),(N'ClubTasks','A09',N'Status'),(N'ManagementHandovers','A09',N'Status'),
 (N'HandoverDocuments','A09',NULL),(N'HandoverDecisions','A09',NULL),(N'HandoverTasks','A09',NULL);
DECLARE @Table sysname,@Module varchar(24),@StatusColumn sysname,@Join nvarchar(max),@EntityExpr nvarchar(max),@FirstKey sysname,
 @Trigger sysname,@ActionExpr nvarchar(max),@DDL nvarchar(max),@Key sysname;
DECLARE audit_tables CURSOR LOCAL FAST_FORWARD FOR SELECT TableName,Module,StatusColumn FROM @Map;
OPEN audit_tables; FETCH NEXT FROM audit_tables INTO @Table,@Module,@StatusColumn;
WHILE @@FETCH_STATUS=0
BEGIN
 IF OBJECT_ID(N'dbo.'+@Table,N'U') IS NOT NULL
 BEGIN
   SET @Join=N''; SET @EntityExpr=N'CONCAT('; SET @FirstKey=NULL;
   DECLARE audit_keys CURSOR LOCAL FAST_FORWARD FOR
     SELECT c.name FROM sys.indexes i JOIN sys.index_columns ic ON ic.object_id=i.object_id AND ic.index_id=i.index_id
     JOIN sys.columns c ON c.object_id=ic.object_id AND c.column_id=ic.column_id
     WHERE i.object_id=OBJECT_ID(N'dbo.'+@Table) AND i.is_primary_key=1 ORDER BY ic.key_ordinal;
   OPEN audit_keys; FETCH NEXT FROM audit_keys INTO @Key;
   WHILE @@FETCH_STATUS=0
   BEGIN
     IF @FirstKey IS NULL SET @FirstKey=@Key;
     IF LEN(@Join)>0 SET @Join+=N' AND ';
     SET @Join+=N'i.'+QUOTENAME(@Key)+N'=d.'+QUOTENAME(@Key);
     IF LEN(@EntityExpr)>LEN(N'CONCAT(') SET @EntityExpr+=N',''|'' ,';
     SET @EntityExpr+=N'N'''+REPLACE(@Key,N'''',N'''''')+N'='',CONVERT(nvarchar(80),COALESCE(i.'+QUOTENAME(@Key)+N',d.'+QUOTENAME(@Key)+N'))';
     FETCH NEXT FROM audit_keys INTO @Key;
   END;
   CLOSE audit_keys; DEALLOCATE audit_keys; SET @EntityExpr+=N')';
   IF @FirstKey IS NULL THROW 55040,N'Audited table has no primary key.',1;
   IF @StatusColumn IS NOT NULL AND COL_LENGTH(N'dbo.'+@Table,@StatusColumn) IS NOT NULL
     SET @ActionExpr=N'CASE WHEN i.'+QUOTENAME(@FirstKey)+N' IS NULL THEN ''DELETED'' WHEN d.'+QUOTENAME(@FirstKey)+N' IS NULL THEN ''CREATED'' WHEN ISNULL(CONVERT(nvarchar(200),i.'+QUOTENAME(@StatusColumn)+N'),N''~NULL~'')<>ISNULL(CONVERT(nvarchar(200),d.'+QUOTENAME(@StatusColumn)+N'),N''~NULL~'') THEN ''STATUS_CHANGED'' ELSE ''UPDATED'' END';
   ELSE SET @ActionExpr=N'CASE WHEN i.'+QUOTENAME(@FirstKey)+N' IS NULL THEN ''DELETED'' WHEN d.'+QUOTENAME(@FirstKey)+N' IS NULL THEN ''CREATED'' ELSE ''UPDATED'' END';
   SET @Trigger=N'trg_Audit_'+@Table;
   SET @DDL=N'CREATE OR ALTER TRIGGER dbo.'+QUOTENAME(@Trigger)+N' ON dbo.'+QUOTENAME(@Table)+N' WITH EXECUTE AS OWNER AFTER INSERT,UPDATE,DELETE AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @ActorKind varchar(12),@ActorUserID int,@ActorPrincipal sysname,@CorrelationID uniqueidentifier;
 EXEC dbo.usp_Audit_ResolveContext @ActorKind OUTPUT,@ActorUserID OUTPUT,@ActorPrincipal OUTPUT,@CorrelationID OUTPUT;
 DECLARE @Changes table(ActionName varchar(32) NOT NULL,EntityID nvarchar(100) NOT NULL);
 INSERT @Changes(ActionName,EntityID)
 SELECT '+@ActionExpr+N','+@EntityExpr+N' FROM inserted i FULL OUTER JOIN deleted d ON '+@Join+N';
 INSERT dbo.AuditLogs(ActorKind,ActorUserID,ActorPrincipal,Module,ActionName,EntityType,EntityID,Outcome,CorrelationID)
 SELECT @ActorKind,@ActorUserID,@ActorPrincipal,'''+@Module+N''',ActionName,N'''+@Table+N''',EntityID,''SUCCESS'',@CorrelationID FROM @Changes;
END;';
   EXEC sys.sp_executesql @DDL;
 END;
 FETCH NEXT FROM audit_tables INTO @Table,@Module,@StatusColumn;
END;
CLOSE audit_tables; DEALLOCATE audit_tables;
GO

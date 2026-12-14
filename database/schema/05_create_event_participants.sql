/*
  Societas stage 05. Idempotent additive migration; preserves all existing data.
  Prerequisite verified in Societas: dbo.Users(UserID), dbo.Events(EventID).
  Duplicate registration is prevented by UNIQUE(EventID, UserID). Cancelled
  registrations retain the same row and can be reactivated by updating Status.
*/
USE Societas_Import;
GO
IF OBJECT_ID(N'dbo.Users', N'U') IS NULL OR COL_LENGTH(N'dbo.Users', N'UserID') IS NULL
    THROW 51000, 'Stage 05 requires dbo.Users(UserID); no changes applied.', 1;
IF OBJECT_ID(N'dbo.Events', N'U') IS NULL OR COL_LENGTH(N'dbo.Events', N'EventID') IS NULL
    THROW 51001, 'Stage 05 requires dbo.Events(EventID); no changes applied.', 1;
GO
IF OBJECT_ID(N'dbo.EventParticipants', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.EventParticipants
    (
        EventParticipantID INT IDENTITY(1,1) NOT NULL
            CONSTRAINT PK_EventParticipants PRIMARY KEY,
        EventID INT NOT NULL,
        UserID INT NOT NULL,
        Status NVARCHAR(20) NOT NULL
            CONSTRAINT DF_EventParticipants_Status DEFAULT (N'Registered'),
        CreatedAt DATETIME2(7) NOT NULL
            CONSTRAINT DF_EventParticipants_CreatedAt DEFAULT (SYSDATETIME()),
        UpdatedAt DATETIME2(7) NOT NULL
            CONSTRAINT DF_EventParticipants_UpdatedAt DEFAULT (SYSDATETIME()),
        CONSTRAINT FK_EventParticipants_Events FOREIGN KEY (EventID) REFERENCES dbo.Events(EventID),
        CONSTRAINT FK_EventParticipants_Users FOREIGN KEY (UserID) REFERENCES dbo.Users(UserID),
        CONSTRAINT UQ_EventParticipants_Event_User UNIQUE (EventID, UserID),
        CONSTRAINT CK_EventParticipants_Status CHECK (Status IN (N'Registered', N'Cancelled', N'Attended'))
    );
END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.EventParticipants') AND name=N'IX_EventParticipants_Event_Status')
    CREATE INDEX IX_EventParticipants_Event_Status ON dbo.EventParticipants(EventID, Status) INCLUDE(UserID, CreatedAt);
GO
SELECT t.name AS TableName, c.name AS ColumnName, ty.name AS TypeName,
       c.is_nullable, dc.definition AS DefaultDefinition
FROM sys.tables t JOIN sys.columns c ON c.object_id=t.object_id
JOIN sys.types ty ON c.user_type_id=ty.user_type_id
LEFT JOIN sys.default_constraints dc ON c.default_object_id=dc.object_id
WHERE t.object_id=OBJECT_ID(N'dbo.EventParticipants') ORDER BY c.column_id;
SELECT name, type_desc FROM sys.objects WHERE parent_object_id=OBJECT_ID(N'dbo.EventParticipants') ORDER BY type_desc,name;
GO

IF OBJECT_ID(N'dbo.usp_EventParticipant_List',N'P') IS NULL
    EXEC(N'CREATE PROCEDURE dbo.usp_EventParticipant_List AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_EventParticipant_List @EventID int,@ActorUserID int AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS(
        SELECT 1 FROM dbo.Users u JOIN dbo.Events e ON e.EventID=@EventID
        WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND (
          EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=u.UserID AND r.RoleName=N'Student Affairs Coordinator')
          OR EXISTS(SELECT 1 FROM dbo.ClubMemberships m WHERE m.ClubID=e.ClubID AND m.UserID=u.UserID AND m.IsActive=1)))
        THROW 51002,N'Katılımcı listesini görmek için etkinlik kulübünün üyesi olmalısınız.',1;
    SELECT ep.EventParticipantID,ep.EventID,ep.UserID,u.FullName,ep.Status,ep.CreatedAt,ep.UpdatedAt
    FROM dbo.EventParticipants ep JOIN dbo.Users u ON u.UserID=ep.UserID
    WHERE ep.EventID=@EventID ORDER BY ep.CreatedAt,ep.EventParticipantID;
END;
GO

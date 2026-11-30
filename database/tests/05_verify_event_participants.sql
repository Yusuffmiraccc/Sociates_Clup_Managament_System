/* Stage 05 live SQL Server integration checks. All inserted rows are rolled back. */
USE Societas;
GO
SET NOCOUNT ON;
DECLARE @EventID INT = (SELECT MIN(EventID) FROM dbo.Events);
DECLARE @User1 INT = (SELECT MIN(UserID) FROM dbo.Users);
DECLARE @User2 INT = (SELECT MAX(UserID) FROM dbo.Users);
DECLARE @Rejected BIT;
DECLARE @SavedStatus NVARCHAR(20);

IF @EventID IS NULL OR @User1 IS NULL OR @User2 IS NULL OR @User1 = @User2
    THROW 51100, 'Test requires at least one existing event and two existing users.', 1;

BEGIN TRY
    BEGIN TRANSACTION;

    -- A valid registration is inserted and receives the default status.
    INSERT dbo.EventParticipants(EventID, UserID) VALUES (@EventID, @User1);
    SELECT @SavedStatus = Status FROM dbo.EventParticipants WHERE EventID=@EventID AND UserID=@User1;
    IF @SavedStatus <> N'Registered'
        THROW 51101, 'Default participant status was not Registered.', 1;

    -- The CHECK constraint rejects unsupported states.
    SET @Rejected = 0;
    BEGIN TRY
        INSERT dbo.EventParticipants(EventID, UserID, Status)
            VALUES (@EventID, @User2, N'NotAStatus');
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 547 AND ERROR_MESSAGE() LIKE N'%CK_EventParticipants_Status%'
            SET @Rejected = 1;
        ELSE THROW;
    END CATCH;
    IF @Rejected = 0 THROW 51102, 'Invalid participant status was accepted.', 1;

    -- Orphaned event and user references are independently rejected.
    SET @Rejected = 0;
    BEGIN TRY
        INSERT dbo.EventParticipants(EventID, UserID) VALUES (-2147483648, @User2);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 547 AND ERROR_MESSAGE() LIKE N'%FK_EventParticipants_Events%'
            SET @Rejected = 1;
        ELSE THROW;
    END CATCH;
    IF @Rejected = 0 THROW 51103, 'Invalid event reference was accepted.', 1;

    SET @Rejected = 0;
    BEGIN TRY
        INSERT dbo.EventParticipants(EventID, UserID) VALUES (@EventID, -2147483648);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 547 AND ERROR_MESSAGE() LIKE N'%FK_EventParticipants_Users%'
            SET @Rejected = 1;
        ELSE THROW;
    END CATCH;
    IF @Rejected = 0 THROW 51104, 'Invalid user reference was accepted.', 1;

    -- A different user can register for the same event.
    INSERT dbo.EventParticipants(EventID, UserID) VALUES (@EventID, @User2);
    IF (SELECT COUNT(*) FROM dbo.EventParticipants WHERE EventID=@EventID) <> 2
        THROW 51105, 'Two distinct users could not register for one event.', 1;

    -- The same event/user pair cannot be registered twice.
    SET @Rejected = 0;
    BEGIN TRY
        INSERT dbo.EventParticipants(EventID, UserID) VALUES (@EventID, @User1);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() IN (2601, 2627)
           AND ERROR_MESSAGE() LIKE N'%UQ_EventParticipants_Event_User%'
            SET @Rejected = 1;
        ELSE THROW;
    END CATCH;
    IF @Rejected = 0 THROW 51106, 'Duplicate event/user registration was accepted.', 1;

    -- Confirm enforced, enabled referential and domain constraints and the list index.
    IF (SELECT COUNT(*) FROM sys.foreign_keys
        WHERE parent_object_id=OBJECT_ID(N'dbo.EventParticipants') AND is_disabled=0 AND is_not_trusted=0) <> 2
        THROW 51107, 'Expected trusted EventParticipants foreign keys are missing.', 1;
    IF NOT EXISTS (SELECT 1 FROM sys.key_constraints
        WHERE parent_object_id=OBJECT_ID(N'dbo.EventParticipants') AND name=N'UQ_EventParticipants_Event_User'
          AND type=N'UQ')
        THROW 51108, 'Event/user unique constraint is missing.', 1;
    IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
        WHERE parent_object_id=OBJECT_ID(N'dbo.EventParticipants') AND name=N'CK_EventParticipants_Status'
          AND is_disabled=0 AND is_not_trusted=0)
        THROW 51109, 'Trusted participant status check is missing.', 1;
    IF NOT EXISTS (SELECT 1 FROM sys.indexes
        WHERE object_id=OBJECT_ID(N'dbo.EventParticipants') AND name=N'IX_EventParticipants_Event_Status')
        THROW 51110, 'Participant event/status index is missing.', 1;

    ROLLBACK TRANSACTION;
    PRINT N'PASS: valid registration and default status';
    PRINT N'PASS: invalid event and user references rejected';
    PRINT N'PASS: duplicate event/user registration rejected';
    PRINT N'PASS: distinct users can register for the same event';
    PRINT N'PASS: unsupported status rejected';
    PRINT N'PASS: FK, UNIQUE, CHECK, and index metadata verified';
    PRINT N'PASS: all test rows rolled back';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

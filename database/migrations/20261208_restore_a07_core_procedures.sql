/* A03's legacy wrappers are older than the deployed A07 definitions. Restore
   only the two procedures A03 alters, preserving current A07 locking/rules. */
USE Societas;
GO
ALTER PROCEDURE dbo.sp_AllocateHall
    @EventID INT,
    @HallID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Capacity INT,@ExpectedParticipants INT,@StartDateTime DATETIME2,@EndDateTime DATETIME2,@Status NVARCHAR(50),@ConflictEventID INT;
    BEGIN TRY
        BEGIN TRANSACTION;
        SELECT @ExpectedParticipants=ExpectedParticipants,@StartDateTime=StartDateTime,@EndDateTime=EndDateTime,@Status=Status
        FROM dbo.Events WITH(UPDLOCK,HOLDLOCK) WHERE EventID=@EventID;
        IF @Status IS NULL THROW 50001,'Event not found.',1;
        IF @Status NOT IN(N'Submitted',N'Approved') THROW 50002,'Only submitted or approved events can be allocated.',1;
        IF @StartDateTime>=@EndDateTime THROW 50003,'Invalid event time interval.',1;
        SELECT @Capacity=Capacity FROM dbo.Halls WITH(UPDLOCK,HOLDLOCK) WHERE HallID=@HallID AND IsActive=1;
        IF @Capacity IS NULL THROW 50004,'Hall not found or inactive.',1;
        IF @Capacity<@ExpectedParticipants THROW 50005,'Hall capacity is insufficient.',1;
        IF EXISTS(SELECT 1 FROM dbo.HallAllocations WHERE EventID=@EventID AND AllocationStatus=N'Active')
            THROW 50006,'Event already has an active hall.',1;
        SELECT TOP(1) @ConflictEventID=ha.EventID FROM dbo.HallAllocations ha WITH(UPDLOCK,HOLDLOCK)
        JOIN dbo.Events e ON e.EventID=ha.EventID
        WHERE ha.HallID=@HallID AND ha.AllocationStatus=N'Active'
          AND @StartDateTime<e.EndDateTime AND @EndDateTime>e.StartDateTime;
        IF @ConflictEventID IS NOT NULL THROW 50007,'Hall has a conflicting allocation.',1;
        INSERT dbo.HallAllocations(EventID,HallID,AllocationStatus) VALUES(@EventID,@HallID,N'Active');
        COMMIT TRANSACTION;
        SELECT N'Success' AS Result,@EventID AS EventID,@HallID AS HallID,N'Active' AS AllocationStatus;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

ALTER PROCEDURE dbo.sp_ReviewEvent
    @EventID INT,
    @ReviewedByUserID INT,
    @Decision NVARCHAR(20),
    @ReviewNote NVARCHAR(1000)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @Decision IS NULL OR @Decision NOT IN(N'Approved',N'Rejected') THROW 50002,'Decision must be Approved or Rejected.',1;
    IF @Decision=N'Rejected' AND NULLIF(LTRIM(RTRIM(@ReviewNote)),N'') IS NULL THROW 50003,'A rejection reason is required.',1;
    BEGIN TRY
        BEGIN TRANSACTION;
        IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
                      WHERE u.UserID=@ReviewedByUserID AND u.IsActive=1 AND r.RoleName=N'Student Affairs Coordinator')
            THROW 50007,'Only an active Student Affairs Coordinator can review events.',1;
        DECLARE @ClubID INT,@ParticipantID INT,@LockResult INT,@LockResource NVARCHAR(255),@Ignored INT;
        SELECT @ClubID=ClubID FROM dbo.Events WHERE EventID=@EventID;
        IF @ClubID IS NULL THROW 50004,'Event not found or not awaiting review.',1;
        IF @Decision=N'Approved'
        BEGIN
            DECLARE review_users CURSOR LOCAL FAST_FORWARD FOR
                SELECT DISTINCT UserID FROM dbo.EventParticipants WHERE EventID=@EventID AND Status=N'Registered' ORDER BY UserID;
            OPEN review_users; FETCH NEXT FROM review_users INTO @ParticipantID;
            WHILE @@FETCH_STATUS=0
            BEGIN
                SET @LockResource=N'Societas:A07:Participant:'+CONVERT(NVARCHAR(20),@ParticipantID);
                EXEC @LockResult=sys.sp_getapplock @Resource=@LockResource,@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=15000,@DbPrincipal='public';
                IF @LockResult<0
                BEGIN CLOSE review_users; DEALLOCATE review_users; THROW 52790,N'Etkinlik onayı eşzamanlı kayıt nedeniyle doğrulanamadı; lütfen yeniden deneyin.',1; END;
                FETCH NEXT FROM review_users INTO @ParticipantID;
            END;
            CLOSE review_users; DEALLOCATE review_users;
            SELECT @Ignored=ClubID FROM dbo.Clubs WITH(UPDLOCK,HOLDLOCK) WHERE ClubID=@ClubID;
        END;
        UPDATE dbo.Events WITH(UPDLOCK,HOLDLOCK)
        SET Status=@Decision,ReviewedByUserID=@ReviewedByUserID,ReviewedAt=SYSDATETIME(),ReviewNote=@ReviewNote
        WHERE EventID=@EventID AND Status=N'Submitted';
        IF @@ROWCOUNT=0 THROW 50004,'Event not found or not awaiting review.',1;
        COMMIT TRANSACTION;
        SELECT EventID,Title,Status,ReviewedByUserID,ReviewedAt,ReviewNote FROM dbo.Events WHERE EventID=@EventID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

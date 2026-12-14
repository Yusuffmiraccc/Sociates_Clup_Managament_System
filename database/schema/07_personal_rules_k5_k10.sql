/*
  Societas Stage 07: Project B personal rules K5-K10.
  SQL Server 2016 compatible, additive/idempotent migration.
  Apply after a verified backup. Uses existing Events, HallAllocations, Halls,
  ExpenseRequests, ClubBudgets, and EventParticipants lifecycle/state values.

  EventParticipants has Registered/Cancelled/Attended, no Approved state;
  Registered is the active confirmed registration. K9 counts Registered and
  Attended (both consume seats); K10 considers active Registered records only.
  HallAllocations has a unique filtered index for one active hall per event;
  capacity therefore comes from that single active hall (no multi-hall sum).
*/
USE Societas_Import;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF OBJECT_ID(N'dbo.Events',N'U') IS NULL OR OBJECT_ID(N'dbo.Clubs',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Halls',N'U') IS NULL OR OBJECT_ID(N'dbo.HallAllocations',N'U') IS NULL
 OR OBJECT_ID(N'dbo.EventParticipants',N'U') IS NULL
 OR OBJECT_ID(N'dbo.ClubBudgets',N'U') IS NULL OR OBJECT_ID(N'dbo.ExpenseRequests',N'U') IS NULL
    THROW 52700,N'A07 requires the Stage 02, 05 and 06 tables. No A07 objects were changed.',1;

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Events') AND name=N'IX_Events_Club_Start_Status_A07')
    CREATE INDEX IX_Events_Club_Start_Status_A07 ON dbo.Events(ClubID,StartDateTime,Status) INCLUDE(EndDateTime);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.EventParticipants') AND name=N'IX_EventParticipants_User_Status_Event_A07')
    CREATE INDEX IX_EventParticipants_User_Status_Event_A07 ON dbo.EventParticipants(UserID,Status,EventID);
GO

/* Event validation: K5 daily limit; K6 active club/hall/time; K9 seat count;
   K10 existing registrations when a previously registered event is approved. */
IF OBJECT_ID(N'dbo.trg_Events_Enforce_A07',N'TR') IS NULL
    EXEC(N'CREATE TRIGGER dbo.trg_Events_Enforce_A07 ON dbo.Events AFTER INSERT,UPDATE AS BEGIN SET NOCOUNT ON; END;');
GO
ALTER TRIGGER dbo.trg_Events_Enforce_A07
ON dbo.Events
AFTER INSERT,UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS(SELECT 1 FROM inserted WHERE Status=N'Approved') RETURN;

    DECLARE @UserID INT,@ClubID INT,@LockResult INT,@LockResource NVARCHAR(255),@Ignored INT;
    DECLARE user_locks CURSOR LOCAL FAST_FORWARD FOR
        SELECT DISTINCT ep.UserID
        FROM dbo.EventParticipants ep JOIN inserted i ON i.EventID=ep.EventID
        WHERE i.Status=N'Approved' AND ep.Status=N'Registered'
        ORDER BY ep.UserID;
    OPEN user_locks;
    FETCH NEXT FROM user_locks INTO @UserID;
    WHILE @@FETCH_STATUS=0
    BEGIN
        SET @LockResource=N'Societas:A07:Participant:'+CONVERT(NVARCHAR(20),@UserID);
        EXEC @LockResult=sys.sp_getapplock @Resource=@LockResource,@LockMode='Exclusive',
             @LockOwner='Transaction',@LockTimeout=15000,@DbPrincipal='public';
        IF @LockResult<0
        BEGIN
            CLOSE user_locks; DEALLOCATE user_locks;
            THROW 52790,N'Kayıt eşzamanlı bir işlem nedeniyle doğrulanamadı; lütfen yeniden deneyin.',1;
        END;
        FETCH NEXT FROM user_locks INTO @UserID;
    END;
    CLOSE user_locks; DEALLOCATE user_locks;

    DECLARE club_locks CURSOR LOCAL FAST_FORWARD FOR
        SELECT DISTINCT ClubID FROM inserted WHERE Status=N'Approved' ORDER BY ClubID;
    OPEN club_locks;
    FETCH NEXT FROM club_locks INTO @ClubID;
    WHILE @@FETCH_STATUS=0
    BEGIN
        SELECT @Ignored=ClubID FROM dbo.Clubs WITH(UPDLOCK,HOLDLOCK) WHERE ClubID=@ClubID;
        FETCH NEXT FROM club_locks INTO @ClubID;
    END;
    CLOSE club_locks; DEALLOCATE club_locks;

    IF EXISTS(SELECT 1 FROM inserted i JOIN dbo.Clubs c WITH(UPDLOCK,HOLDLOCK) ON c.ClubID=i.ClubID
              WHERE i.Status=N'Approved' AND c.IsActive=0)
        THROW 52702,N'Pasif kulübün etkinliği onaylanamaz.',1;
    IF EXISTS(SELECT 1 FROM inserted i WHERE i.Status=N'Approved' AND i.StartDateTime>=i.EndDateTime)
        THROW 52704,N'Etkinlik başlangıç zamanı bitiş zamanından önce olmalıdır.',1;
    IF EXISTS
    (
        SELECT 1 FROM inserted i
        WHERE i.Status=N'Approved'
          AND NOT EXISTS
          (
              SELECT 1 FROM dbo.HallAllocations ha WITH(UPDLOCK,HOLDLOCK)
              JOIN dbo.Halls h WITH(UPDLOCK,HOLDLOCK) ON h.HallID=ha.HallID AND h.IsActive=1
              WHERE ha.EventID=i.EventID AND ha.AllocationStatus=N'Active'
          )
    )
        THROW 52703,N'Etkinlik onayı için aktif bir salon tahsisi ve aktif salon gereklidir.',1;

    IF EXISTS
    (
        SELECT 1 FROM inserted i
        CROSS APPLY
        (
            SELECT COUNT_BIG(*) AS ApprovedCount
            FROM dbo.Events e WITH(UPDLOCK,HOLDLOCK)
            WHERE e.ClubID=i.ClubID AND e.Status=N'Approved'
              AND e.StartDateTime>=CONVERT(DATETIME2,CONVERT(DATE,i.StartDateTime))
              AND e.StartDateTime<DATEADD(DAY,1,CONVERT(DATETIME2,CONVERT(DATE,i.StartDateTime)))
        ) d
        WHERE i.Status=N'Approved' AND d.ApprovedCount>2
    )
        THROW 52701,N'Bir kulüp aynı takvim gününde en fazla iki etkinlik onaylatabilir.',1;

    IF EXISTS
    (
        SELECT 1 FROM inserted i
        CROSS APPLY
        (
            SELECT TOP(1) h.Capacity
            FROM dbo.HallAllocations ha JOIN dbo.Halls h ON h.HallID=ha.HallID
            WHERE ha.EventID=i.EventID AND ha.AllocationStatus=N'Active' AND h.IsActive=1
        ) cap
        CROSS APPLY
        (
            SELECT COUNT_BIG(*) AS AttendeeCount FROM dbo.EventParticipants ep
            WHERE ep.EventID=i.EventID AND ep.Status IN(N'Registered',N'Attended')
        ) attendees
        WHERE i.Status=N'Approved' AND attendees.AttendeeCount>cap.Capacity
    )
        THROW 52731,N'Onaylı katılımcı sayısı salon kapasitesini aşamaz.',1;

    IF EXISTS
    (
        SELECT 1
        FROM inserted i
        JOIN dbo.EventParticipants ep ON ep.EventID=i.EventID AND ep.Status=N'Registered'
        JOIN dbo.Events otherEvent ON otherEvent.Status=N'Approved' AND otherEvent.EventID<>i.EventID
        JOIN dbo.EventParticipants otherRegistration ON otherRegistration.EventID=otherEvent.EventID
             AND otherRegistration.UserID=ep.UserID AND otherRegistration.Status=N'Registered'
        WHERE i.Status=N'Approved'
          AND i.StartDateTime<otherEvent.EndDateTime AND otherEvent.StartDateTime<i.EndDateTime
    )
        THROW 52740,N'Katılımcı zamanları çakışan başka bir onaylı etkinliğe kayıtlı.',1;
END;
GO

/* K7/K8 guards also cover direct INSERT/UPDATE, not just Flask procedures. */
IF OBJECT_ID(N'dbo.trg_ExpenseRequests_Enforce_A07',N'TR') IS NULL
    EXEC(N'CREATE TRIGGER dbo.trg_ExpenseRequests_Enforce_A07 ON dbo.ExpenseRequests AFTER INSERT,UPDATE AS BEGIN SET NOCOUNT ON; END;');
GO
ALTER TRIGGER dbo.trg_ExpenseRequests_Enforce_A07
ON dbo.ExpenseRequests
AFTER INSERT,UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS
    (
        SELECT 1 FROM inserted i
        WHERE NOT EXISTS(SELECT 1 FROM deleted d WHERE d.ExpenseRequestID=i.ExpenseRequestID AND d.EventID=i.EventID)
          AND NOT EXISTS(SELECT 1 FROM dbo.Events e WITH(UPDLOCK,HOLDLOCK)
                         WHERE e.EventID=i.EventID AND e.Status=N'Approved')
    )
        THROW 52720,N'Gider talebi yalnızca Approved durumundaki etkinlik için oluşturulabilir.',1;

    DECLARE @BudgetID INT,@Ignored INT;
    DECLARE budget_locks CURSOR LOCAL FAST_FORWARD FOR
        SELECT DISTINCT ClubBudgetID FROM inserted WHERE Status=N'Approved' ORDER BY ClubBudgetID;
    OPEN budget_locks;
    FETCH NEXT FROM budget_locks INTO @BudgetID;
    WHILE @@FETCH_STATUS=0
    BEGIN
        SELECT @Ignored=ClubBudgetID FROM dbo.ClubBudgets WITH(UPDLOCK,HOLDLOCK) WHERE ClubBudgetID=@BudgetID;
        FETCH NEXT FROM budget_locks INTO @BudgetID;
    END;
    CLOSE budget_locks; DEALLOCATE budget_locks;

    IF EXISTS
    (
        SELECT 1 FROM inserted i
        JOIN dbo.ClubBudgets b WITH(UPDLOCK,HOLDLOCK) ON b.ClubBudgetID=i.ClubBudgetID
        CROSS APPLY
        (
            SELECT COALESCE(SUM(CONVERT(DECIMAL(38,2),er.Amount)),CONVERT(DECIMAL(38,2),0)) AS ApprovedTotal
            FROM dbo.ExpenseRequests er WHERE er.ClubBudgetID=i.ClubBudgetID AND er.Status=N'Approved'
        ) t
        WHERE i.Status=N'Approved' AND t.ApprovedTotal>b.BudgetAmount
    )
        THROW 52710,N'Onaylanmış toplam gider yıllık bütçeyi aşamaz.',1;
END;
GO

IF OBJECT_ID(N'dbo.trg_ClubBudgets_Enforce_A07',N'TR') IS NULL
    EXEC(N'CREATE TRIGGER dbo.trg_ClubBudgets_Enforce_A07 ON dbo.ClubBudgets AFTER INSERT,UPDATE AS BEGIN SET NOCOUNT ON; END;');
GO
ALTER TRIGGER dbo.trg_ClubBudgets_Enforce_A07
ON dbo.ClubBudgets
AFTER INSERT,UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS
    (
        SELECT 1 FROM inserted b
        CROSS APPLY
        (
            SELECT COALESCE(SUM(CONVERT(DECIMAL(38,2),er.Amount)),CONVERT(DECIMAL(38,2),0)) AS ApprovedTotal
            FROM dbo.ExpenseRequests er WHERE er.ClubBudgetID=b.ClubBudgetID AND er.Status=N'Approved'
        ) t
        WHERE t.ApprovedTotal>b.BudgetAmount
    )
        THROW 52711,N'Bütçe tutarı mevcut onaylanmış gider toplamının altına indirilemez.',1;
END;
GO

/* K9/K10 guard on direct participant writes. User application locks serialize
   same-user registrations; event-row update locks serialize seat allocation. */
IF OBJECT_ID(N'dbo.trg_EventParticipants_Enforce_A07',N'TR') IS NULL
    EXEC(N'CREATE TRIGGER dbo.trg_EventParticipants_Enforce_A07 ON dbo.EventParticipants AFTER INSERT,UPDATE AS BEGIN SET NOCOUNT ON; END;');
GO
ALTER TRIGGER dbo.trg_EventParticipants_Enforce_A07
ON dbo.EventParticipants
AFTER INSERT,UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS(SELECT 1 FROM inserted WHERE Status IN(N'Registered',N'Attended')) RETURN;

    DECLARE @UserID INT,@EventID INT,@LockResult INT,@LockResource NVARCHAR(255),@Ignored INT;
    DECLARE user_locks CURSOR LOCAL FAST_FORWARD FOR
        SELECT DISTINCT UserID FROM inserted WHERE Status IN(N'Registered',N'Attended') ORDER BY UserID;
    OPEN user_locks;
    FETCH NEXT FROM user_locks INTO @UserID;
    WHILE @@FETCH_STATUS=0
    BEGIN
        SET @LockResource=N'Societas:A07:Participant:'+CONVERT(NVARCHAR(20),@UserID);
        EXEC @LockResult=sys.sp_getapplock @Resource=@LockResource,@LockMode='Exclusive',
             @LockOwner='Transaction',@LockTimeout=15000,@DbPrincipal='public';
        IF @LockResult<0
        BEGIN
            CLOSE user_locks; DEALLOCATE user_locks;
            THROW 52790,N'Katılımcı kaydı eşzamanlı bir işlem nedeniyle doğrulanamadı; lütfen yeniden deneyin.',1;
        END;
        FETCH NEXT FROM user_locks INTO @UserID;
    END;
    CLOSE user_locks; DEALLOCATE user_locks;

    DECLARE event_locks CURSOR LOCAL FAST_FORWARD FOR
        SELECT DISTINCT i.EventID FROM inserted i JOIN dbo.Events e ON e.EventID=i.EventID
        WHERE i.Status IN(N'Registered',N'Attended') AND e.Status=N'Approved' ORDER BY i.EventID;
    OPEN event_locks;
    FETCH NEXT FROM event_locks INTO @EventID;
    WHILE @@FETCH_STATUS=0
    BEGIN
        SELECT @Ignored=EventID FROM dbo.Events WITH(UPDLOCK,HOLDLOCK) WHERE EventID=@EventID;
        FETCH NEXT FROM event_locks INTO @EventID;
    END;
    CLOSE event_locks; DEALLOCATE event_locks;

    IF EXISTS
    (
        SELECT 1 FROM inserted i JOIN dbo.Events e ON e.EventID=i.EventID AND e.Status=N'Approved'
        WHERE i.Status IN(N'Registered',N'Attended')
          AND NOT EXISTS
          (
              SELECT 1 FROM dbo.HallAllocations ha JOIN dbo.Halls h ON h.HallID=ha.HallID AND h.IsActive=1
              WHERE ha.EventID=e.EventID AND ha.AllocationStatus=N'Active'
          )
    )
        THROW 52730,N'Onaylı etkinlik kaydı için aktif salon tahsisi gereklidir.',1;

    IF EXISTS
    (
        SELECT 1 FROM inserted i JOIN dbo.Events e ON e.EventID=i.EventID AND e.Status=N'Approved'
        CROSS APPLY
        (
            SELECT TOP(1) h.Capacity FROM dbo.HallAllocations ha JOIN dbo.Halls h ON h.HallID=ha.HallID
            WHERE ha.EventID=e.EventID AND ha.AllocationStatus=N'Active' AND h.IsActive=1
        ) cap
        CROSS APPLY
        (
            SELECT COUNT_BIG(*) AS AttendeeCount FROM dbo.EventParticipants ep
            WHERE ep.EventID=e.EventID AND ep.Status IN(N'Registered',N'Attended')
        ) attendees
        WHERE i.Status IN(N'Registered',N'Attended') AND attendees.AttendeeCount>cap.Capacity
    )
        THROW 52731,N'Onaylı katılımcı sayısı salon kapasitesini aşamaz.',1;

    IF EXISTS
    (
        SELECT 1 FROM inserted i
        JOIN dbo.Events e ON e.EventID=i.EventID AND e.Status=N'Approved'
        JOIN dbo.EventParticipants ep ON ep.EventParticipantID=i.EventParticipantID AND ep.Status=N'Registered'
        JOIN dbo.Events otherEvent ON otherEvent.Status=N'Approved' AND otherEvent.EventID<>e.EventID
        JOIN dbo.EventParticipants otherRegistration ON otherRegistration.EventID=otherEvent.EventID
             AND otherRegistration.UserID=ep.UserID AND otherRegistration.Status=N'Registered'
        WHERE i.Status=N'Registered'
          AND e.StartDateTime<otherEvent.EndDateTime AND otherEvent.StartDateTime<e.EndDateTime
    )
        THROW 52740,N'Katılımcı zamanları çakışan başka bir onaylı etkinliğe kayıtlı.',1;
END;
GO

/* A05 application paths call these procedures so concurrency locks are taken
   before FK/row writes; trigger checks remain the DB-level backstop. */
IF OBJECT_ID(N'dbo.usp_EventParticipant_Register',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_EventParticipant_Register AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_EventParticipant_Register
    @EventID INT,
    @UserID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @LockResult INT,@LockResource NVARCHAR(255),@EventStatus NVARCHAR(40),@CurrentStatus NVARCHAR(20);
    SET @LockResource=N'Societas:A07:Participant:'+CONVERT(NVARCHAR(20),@UserID);
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC @LockResult=sys.sp_getapplock @Resource=@LockResource,@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=15000,@DbPrincipal='public';
        IF @LockResult<0 THROW 52790,N'Katılımcı kaydı eşzamanlı bir işlem nedeniyle doğrulanamadı; lütfen yeniden deneyin.',1;
        SELECT @EventStatus=Status FROM dbo.Events WITH(UPDLOCK,HOLDLOCK) WHERE EventID=@EventID;
        IF @EventStatus IS NULL THROW 52802,N'Etkinlik bulunamadı.',1;
        IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@UserID AND IsActive=1) THROW 52802,N'Aktif kullanıcı bulunamadı.',1;
        SELECT @CurrentStatus=Status FROM dbo.EventParticipants WITH(UPDLOCK,HOLDLOCK) WHERE EventID=@EventID AND UserID=@UserID;
        IF @CurrentStatus=N'Cancelled'
            UPDATE dbo.EventParticipants SET Status=N'Registered',UpdatedAt=SYSUTCDATETIME() WHERE EventID=@EventID AND UserID=@UserID;
        ELSE IF @CurrentStatus IS NOT NULL
            THROW 52803,N'Kullanıcının bu etkinlik için zaten bir katılımcı kaydı var.',1;
        ELSE
            INSERT dbo.EventParticipants(EventID,UserID,Status) VALUES(@EventID,@UserID,N'Registered');
        COMMIT TRANSACTION;
        SELECT ep.EventParticipantID,ep.EventID,ep.UserID,u.FullName,ep.Status,ep.CreatedAt,ep.UpdatedAt
        FROM dbo.EventParticipants ep JOIN dbo.Users u ON u.UserID=ep.UserID WHERE ep.EventID=@EventID AND ep.UserID=@UserID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

IF OBJECT_ID(N'dbo.usp_EventParticipant_SetStatus',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_EventParticipant_SetStatus AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_EventParticipant_SetStatus
    @EventID INT,
    @UserID INT,
    @Status NVARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @Status NOT IN(N'Cancelled',N'Attended') THROW 52804,N'Durum Cancelled veya Attended olmalıdır.',1;
    DECLARE @LockResult INT,@LockResource NVARCHAR(255),@CurrentStatus NVARCHAR(20);
    SET @LockResource=N'Societas:A07:Participant:'+CONVERT(NVARCHAR(20),@UserID);
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC @LockResult=sys.sp_getapplock @Resource=@LockResource,@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=15000,@DbPrincipal='public';
        IF @LockResult<0 THROW 52790,N'Katılımcı kaydı eşzamanlı bir işlem nedeniyle doğrulanamadı; lütfen yeniden deneyin.',1;
        SELECT @CurrentStatus=Status FROM dbo.EventParticipants WITH(UPDLOCK,HOLDLOCK) WHERE EventID=@EventID AND UserID=@UserID;
        IF @CurrentStatus IS NULL THROW 52805,N'Katılımcı kaydı bulunamadı.',1;
        IF @CurrentStatus=N'Cancelled' AND @Status=N'Attended' THROW 52806,N'İptal edilmiş kayıt katıldı durumuna geçirilemez.',1;
        UPDATE dbo.EventParticipants SET Status=@Status,UpdatedAt=SYSUTCDATETIME() WHERE EventID=@EventID AND UserID=@UserID;
        COMMIT TRANSACTION;
        SELECT EventParticipantID,EventID,UserID,Status,CreatedAt,UpdatedAt
        FROM dbo.EventParticipants WHERE EventID=@EventID AND UserID=@UserID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* K8 stored-procedure path locks the approved event state until insertion. */
IF OBJECT_ID(N'dbo.usp_ExpenseRequest_Create',N'P') IS NULL
    THROW 52750,N'Expected Stage 06 dbo.usp_ExpenseRequest_Create was not found; apply Stage 06 first.',1;
GO
ALTER PROCEDURE dbo.usp_ExpenseRequest_Create
    @EventID INT,
    @AcademicYear CHAR(9),
    @ExpenseType NVARCHAR(100),
    @Amount DECIMAL(19,2),
    @RequestedByUserID INT,
    @Description NVARCHAR(1000)=NULL,
    @InitialStatus NVARCHAR(20)=N'Pending'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @Amount IS NULL OR @Amount<=0 THROW 52008,N'Gider tutarı sıfırdan büyük olmalıdır.',1;
    IF @ExpenseType IS NULL OR LEN(LTRIM(RTRIM(@ExpenseType)))=0 THROW 52008,N'Gider türü zorunludur.',1;
    IF @InitialStatus IS NULL OR @InitialStatus NOT IN(N'Draft',N'Pending') THROW 52008,N'Yeni gider talebi Draft veya Pending olabilir.',1;
    IF @AcademicYear IS NULL OR @AcademicYear NOT LIKE '[0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9]'
       OR TRY_CONVERT(INT,RIGHT(@AcademicYear,4))<>TRY_CONVERT(INT,LEFT(@AcademicYear,4))+1
        THROW 52002,N'Akademik yıl YYYY-YYYY biçiminde ve ardışık olmalıdır.',1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @ClubID INT,@ClubBudgetID INT,@EventStatus NVARCHAR(40);
        SELECT @ClubID=ClubID,@EventStatus=Status FROM dbo.Events WITH(UPDLOCK,HOLDLOCK) WHERE EventID=@EventID;
        IF @ClubID IS NULL THROW 52006,N'İlişkili etkinlik bulunamadı.',1;
        IF @EventStatus<>N'Approved' THROW 52720,N'Gider talebi yalnızca Approved durumundaki etkinlik için oluşturulabilir.',1;
        IF NOT EXISTS (SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
                       WHERE u.UserID=@RequestedByUserID AND u.IsActive=1 AND r.RoleName IN(N'Financial Officer',N'Student Affairs Coordinator'))
           AND NOT EXISTS (SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships cm ON cm.UserID=u.UserID
                           WHERE u.UserID=@RequestedByUserID AND u.IsActive=1 AND cm.ClubID=@ClubID
                             AND cm.IsActive=1 AND cm.MembershipType=N'Representative'
                             AND EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID
                                        WHERE ur.UserID=u.UserID AND r.RoleName=N'Club Representative'))
            THROW 52001,N'Bu kulüp için gider talebi oluşturma yetkiniz yok.',1;
        SELECT @ClubBudgetID=ClubBudgetID FROM dbo.ClubBudgets WITH(UPDLOCK,HOLDLOCK) WHERE ClubID=@ClubID AND AcademicYear=@AcademicYear;
        IF @ClubBudgetID IS NULL THROW 52007,N'Etkinliğin kulübü için bu akademik yıla ait bütçe bulunamadı.',1;
        INSERT dbo.ExpenseRequests(EventID,ClubID,ClubBudgetID,ExpenseType,Description,Amount,RequestedByUserID,Status)
        VALUES(@EventID,@ClubID,@ClubBudgetID,LTRIM(RTRIM(@ExpenseType)),@Description,@Amount,@RequestedByUserID,@InitialStatus);
        DECLARE @NewExpenseID INT=CONVERT(INT,SCOPE_IDENTITY());
        COMMIT TRANSACTION;
        SELECT ExpenseRequestID,EventID,ClubID,ClubBudgetID,ExpenseType,Description,Amount,RequestedByUserID,RequestedAt,Status
        FROM dbo.ExpenseRequests WHERE ExpenseRequestID=@NewExpenseID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* Permit pre-approval room allocation so K6's review prerequisite is reachable. */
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

/* Event-review path acquires common locks before mutating the Event row. */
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

SELECT name,type_desc FROM sys.objects WHERE name LIKE N'%_A07' OR name IN
(N'usp_EventParticipant_Register',N'usp_EventParticipant_SetStatus',N'usp_ExpenseRequest_Create',N'sp_AllocateHall',N'sp_ReviewEvent')
ORDER BY type_desc,name;
GO

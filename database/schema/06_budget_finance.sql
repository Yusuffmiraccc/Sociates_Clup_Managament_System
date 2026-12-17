/*
  Societas Stage 06 — club budgets, expense requests and payments.
  Additive/idempotent for SQL Server 2016+. Run after a verified backup.
  Assumptions documented in docs/asama06-butce-finans.md:
  - academic year format is YYYY-YYYY; zero allocation is allowed;
  - requests are Pending/Approved/Rejected; partial payments are allowed;
  - only approved expense requests consume available budget.
*/
USE Societas_Import;
GO
SET NOCOUNT ON;

IF OBJECT_ID(N'dbo.Clubs', N'U') IS NULL OR COL_LENGTH(N'dbo.Clubs', N'ClubID') IS NULL
    THROW 52000, N'Stage 06 requires dbo.Clubs(ClubID). No financial changes were applied.', 1;
IF OBJECT_ID(N'dbo.Events', N'U') IS NULL OR COL_LENGTH(N'dbo.Events', N'EventID') IS NULL
    THROW 52000, N'Stage 06 requires dbo.Events(EventID). No financial changes were applied.', 1;
IF OBJECT_ID(N'dbo.Users', N'U') IS NULL OR COL_LENGTH(N'dbo.Users', N'UserID') IS NULL
    THROW 52000, N'Stage 06 requires dbo.Users(UserID). No financial changes were applied.', 1;
IF OBJECT_ID(N'dbo.Roles', N'U') IS NULL OR OBJECT_ID(N'dbo.UserRoles', N'U') IS NULL
    THROW 52000, N'Stage 06 requires the existing role tables. No financial changes were applied.', 1;
GO

/* Candidate key lets expense rows enforce that their event and budget belong to one club. */
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints
               WHERE parent_object_id=OBJECT_ID(N'dbo.Events') AND name=N'UQ_Events_Event_Club')
    ALTER TABLE dbo.Events ADD CONSTRAINT UQ_Events_Event_Club UNIQUE (EventID, ClubID);
GO

IF OBJECT_ID(N'dbo.ClubBudgets', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.ClubBudgets
    (
        ClubBudgetID INT IDENTITY(1,1) NOT NULL
            CONSTRAINT PK_ClubBudgets PRIMARY KEY,
        ClubID INT NOT NULL,
        AcademicYear CHAR(9) NOT NULL,
        BudgetAmount DECIMAL(19,2) NOT NULL,
        CreatedAt DATETIME2(7) NOT NULL
            CONSTRAINT DF_ClubBudgets_CreatedAt DEFAULT (SYSDATETIME()),
        UpdatedAt DATETIME2(7) NOT NULL
            CONSTRAINT DF_ClubBudgets_UpdatedAt DEFAULT (SYSDATETIME()),
        CONSTRAINT FK_ClubBudgets_Clubs FOREIGN KEY (ClubID) REFERENCES dbo.Clubs(ClubID),
        CONSTRAINT UQ_ClubBudgets_Club_Year UNIQUE (ClubID, AcademicYear),
        CONSTRAINT UQ_ClubBudgets_Budget_Club UNIQUE (ClubBudgetID, ClubID),
        CONSTRAINT CK_ClubBudgets_Amount CHECK (BudgetAmount >= 0),
        CONSTRAINT CK_ClubBudgets_AcademicYear CHECK
        (
            AcademicYear LIKE '[0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9]'
            AND TRY_CONVERT(INT, RIGHT(AcademicYear,4)) = TRY_CONVERT(INT, LEFT(AcademicYear,4)) + 1
        )
    );
END;
GO

IF OBJECT_ID(N'dbo.ExpenseRequests', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.ExpenseRequests
    (
        ExpenseRequestID INT IDENTITY(1,1) NOT NULL
            CONSTRAINT PK_ExpenseRequests PRIMARY KEY,
        EventID INT NOT NULL,
        ClubID INT NOT NULL,
        ClubBudgetID INT NOT NULL,
        ExpenseType NVARCHAR(100) NOT NULL,
        Description NVARCHAR(1000) NULL,
        Amount DECIMAL(19,2) NOT NULL,
        RequestedByUserID INT NOT NULL,
        RequestedAt DATETIME2(7) NOT NULL
            CONSTRAINT DF_ExpenseRequests_RequestedAt DEFAULT (SYSDATETIME()),
        Status NVARCHAR(20) NOT NULL
            CONSTRAINT DF_ExpenseRequests_Status DEFAULT (N'Pending'),
        DecidedByUserID INT NULL,
        DecidedAt DATETIME2(7) NULL,
        DecisionNote NVARCHAR(1000) NULL,
        CONSTRAINT FK_ExpenseRequests_Event_Club FOREIGN KEY (EventID, ClubID)
            REFERENCES dbo.Events(EventID, ClubID),
        CONSTRAINT FK_ExpenseRequests_Budget_Club FOREIGN KEY (ClubBudgetID, ClubID)
            REFERENCES dbo.ClubBudgets(ClubBudgetID, ClubID),
        CONSTRAINT FK_ExpenseRequests_RequestedBy FOREIGN KEY (RequestedByUserID)
            REFERENCES dbo.Users(UserID),
        CONSTRAINT FK_ExpenseRequests_DecidedBy FOREIGN KEY (DecidedByUserID)
            REFERENCES dbo.Users(UserID),
        CONSTRAINT CK_ExpenseRequests_Amount CHECK (Amount > 0),
        CONSTRAINT CK_ExpenseRequests_ExpenseType CHECK (LEN(LTRIM(RTRIM(ExpenseType))) > 0),
        CONSTRAINT CK_ExpenseRequests_Status CHECK (Status IN (N'Draft', N'Pending', N'Approved', N'Rejected')),
        CONSTRAINT CK_ExpenseRequests_Decision CHECK
        (
            (Status IN (N'Draft',N'Pending') AND DecidedByUserID IS NULL AND DecidedAt IS NULL)
            OR (Status IN (N'Approved',N'Rejected') AND DecidedByUserID IS NOT NULL AND DecidedAt IS NOT NULL)
        )
    );
END;
GO

/* Safely widen the stage-owned status constraints to distinguish Draft from Pending. */
IF OBJECT_ID(N'dbo.ExpenseRequests',N'U') IS NOT NULL
BEGIN
    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE parent_object_id=OBJECT_ID(N'dbo.ExpenseRequests')
               AND name=N'CK_ExpenseRequests_Status' AND definition NOT LIKE N'%Draft%')
    BEGIN
        ALTER TABLE dbo.ExpenseRequests DROP CONSTRAINT CK_ExpenseRequests_Status;
        ALTER TABLE dbo.ExpenseRequests WITH CHECK ADD CONSTRAINT CK_ExpenseRequests_Status
            CHECK (Status IN (N'Draft',N'Pending',N'Approved',N'Rejected'));
    END;
    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE parent_object_id=OBJECT_ID(N'dbo.ExpenseRequests')
               AND name=N'CK_ExpenseRequests_Decision' AND definition NOT LIKE N'%Draft%')
    BEGIN
        ALTER TABLE dbo.ExpenseRequests DROP CONSTRAINT CK_ExpenseRequests_Decision;
        ALTER TABLE dbo.ExpenseRequests WITH CHECK ADD CONSTRAINT CK_ExpenseRequests_Decision CHECK
        (
            (Status IN (N'Draft',N'Pending') AND DecidedByUserID IS NULL AND DecidedAt IS NULL)
            OR (Status IN (N'Approved',N'Rejected') AND DecidedByUserID IS NOT NULL AND DecidedAt IS NOT NULL)
        );
    END;
END;
GO

IF OBJECT_ID(N'dbo.Payments', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Payments
    (
        PaymentID BIGINT IDENTITY(1,1) NOT NULL
            CONSTRAINT PK_Payments PRIMARY KEY,
        ExpenseRequestID INT NOT NULL,
        PaymentAmount DECIMAL(19,2) NOT NULL,
        PaidAt DATETIME2(7) NOT NULL
            CONSTRAINT DF_Payments_PaidAt DEFAULT (SYSDATETIME()),
        RecordedByUserID INT NOT NULL,
        IdempotencyKey UNIQUEIDENTIFIER NOT NULL,
        Notes NVARCHAR(500) NULL,
        CONSTRAINT FK_Payments_ExpenseRequests FOREIGN KEY (ExpenseRequestID)
            REFERENCES dbo.ExpenseRequests(ExpenseRequestID),
        CONSTRAINT FK_Payments_RecordedBy FOREIGN KEY (RecordedByUserID)
            REFERENCES dbo.Users(UserID),
        CONSTRAINT UQ_Payments_IdempotencyKey UNIQUE (IdempotencyKey),
        CONSTRAINT CK_Payments_Amount CHECK (PaymentAmount > 0)
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ExpenseRequests') AND name=N'IX_ExpenseRequests_Budget_Status')
    CREATE INDEX IX_ExpenseRequests_Budget_Status ON dbo.ExpenseRequests(ClubBudgetID, Status) INCLUDE(Amount, EventID, RequestedAt);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ExpenseRequests') AND name=N'IX_ExpenseRequests_Event')
    CREATE INDEX IX_ExpenseRequests_Event ON dbo.ExpenseRequests(EventID, RequestedAt DESC) INCLUDE(Status, Amount, ExpenseType);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Payments') AND name=N'IX_Payments_ExpenseRequest')
    CREATE INDEX IX_Payments_ExpenseRequest ON dbo.Payments(ExpenseRequestID, PaidAt) INCLUDE(PaymentAmount, IdempotencyKey);
GO

/* SQL 2016-compatible create stub followed by ALTER makes this script repeatable. */
IF OBJECT_ID(N'dbo.fn_ClubAvailableBudget', N'FN') IS NULL
    EXEC(N'CREATE FUNCTION dbo.fn_ClubAvailableBudget(@ClubID INT,@AcademicYear CHAR(9)) RETURNS DECIMAL(19,2) AS BEGIN RETURN NULL; END;');
GO
ALTER FUNCTION dbo.fn_ClubAvailableBudget
(
    @ClubID INT,
    @AcademicYear CHAR(9)
)
RETURNS DECIMAL(19,2)
AS
BEGIN
    DECLARE @Available DECIMAL(19,2);
    SELECT @Available = CONVERT(DECIMAL(19,2), b.BudgetAmount -
        COALESCE(SUM(CASE WHEN er.Status=N'Approved' THEN er.Amount ELSE CONVERT(DECIMAL(19,2),0) END),0))
    FROM dbo.ClubBudgets b
    LEFT JOIN dbo.ExpenseRequests er ON er.ClubBudgetID=b.ClubBudgetID
    WHERE b.ClubID=@ClubID AND b.AcademicYear=@AcademicYear
    GROUP BY b.BudgetAmount;
    RETURN @Available; -- NULL means no budget exists for this club/year.
END;
GO

IF OBJECT_ID(N'dbo.usp_ClubBudget_ClubList', N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_ClubBudget_ClubList AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_ClubBudget_ClubList
    @ActorUserID INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS
    (
        SELECT 1 FROM dbo.Users u
        JOIN dbo.UserRoles ur ON ur.UserID=u.UserID
        JOIN dbo.Roles r ON r.RoleID=ur.RoleID
        WHERE u.UserID=@ActorUserID AND u.IsActive=1
          AND r.RoleName=N'Financial Officer'
    )
        THROW 52001, N'Kulüp bütçesi atamak için finans yöneticisi yetkisi gerekir.', 1;
    SELECT ClubID, ClubName FROM dbo.Clubs WHERE IsActive=1 ORDER BY ClubName;
END;
GO

IF OBJECT_ID(N'dbo.usp_ClubBudget_List', N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_ClubBudget_List AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_ClubBudget_List
    @ActorUserID INT,
    @ClubID INT = NULL,
    @AcademicYear CHAR(9) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @IsFinance BIT = 0;
    IF EXISTS (SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
               WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName IN (N'Financial Officer',N'Student Affairs Coordinator'))
        SET @IsFinance=1;
    IF @IsFinance=0 AND NOT EXISTS
       (SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships cm ON cm.UserID=u.UserID WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND cm.IsActive=1
        AND cm.MembershipType=N'Representative' AND (@ClubID IS NULL OR cm.ClubID=@ClubID)
        AND EXISTS (SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID
                    WHERE ur.UserID=u.UserID AND r.RoleName=N'Club Representative'))
        THROW 52001, N'Bu bütçeleri görüntüleme yetkiniz yok.', 1;

    SELECT b.ClubBudgetID,b.ClubID,c.ClubName,b.AcademicYear,b.BudgetAmount,
           dbo.fn_ClubAvailableBudget(b.ClubID,b.AcademicYear) AS AvailableBudget,
           b.CreatedAt,b.UpdatedAt
    FROM dbo.ClubBudgets b JOIN dbo.Clubs c ON c.ClubID=b.ClubID
    WHERE (@ClubID IS NULL OR b.ClubID=@ClubID)
      AND (@AcademicYear IS NULL OR b.AcademicYear=@AcademicYear)
      AND (@IsFinance=1 OR EXISTS (SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships cm ON cm.UserID=u.UserID
          WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND cm.ClubID=b.ClubID AND cm.IsActive=1 AND cm.MembershipType=N'Representative'
            AND EXISTS (SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID
                        WHERE ur.UserID=u.UserID AND r.RoleName=N'Club Representative')))
    ORDER BY b.AcademicYear DESC,c.ClubName;
END;
GO

IF OBJECT_ID(N'dbo.usp_ClubBudget_Save', N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_ClubBudget_Save AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_ClubBudget_Save
    @ClubID INT,
    @AcademicYear CHAR(9),
    @BudgetAmount DECIMAL(19,2),
    @ActorUserID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
                   WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Financial Officer')
        THROW 52001, N'Bütçe tanımlamak veya güncellemek için finans yetkisi gerekir.', 1;
    IF @AcademicYear IS NULL OR @AcademicYear NOT LIKE '[0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9]'
       OR TRY_CONVERT(INT,RIGHT(@AcademicYear,4)) <> TRY_CONVERT(INT,LEFT(@AcademicYear,4))+1
        THROW 52002, N'Akademik yıl YYYY-YYYY biçiminde ve ardışık yıllardan oluşmalıdır.', 1;
    IF @BudgetAmount IS NULL OR @BudgetAmount<0
        THROW 52003, N'Bütçe tutarı sıfır veya daha büyük olmalıdır.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.Clubs WHERE ClubID=@ClubID)
        THROW 52004, N'Seçilen kulüp bulunamadı.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @ClubBudgetID INT, @ApprovedTotal DECIMAL(38,2)=0, @Created BIT=0;
        /* Lock the unique club/year budget row first; all approvals take this lock too. */
        SELECT @ClubBudgetID=ClubBudgetID FROM dbo.ClubBudgets WITH (UPDLOCK,HOLDLOCK)
        WHERE ClubID=@ClubID AND AcademicYear=@AcademicYear;
        IF @ClubBudgetID IS NOT NULL
        BEGIN
            SELECT @ApprovedTotal=COALESCE(SUM(Amount),0) FROM dbo.ExpenseRequests
            WHERE ClubBudgetID=@ClubBudgetID AND Status=N'Approved';
            IF @BudgetAmount<@ApprovedTotal
                THROW 52005, N'Yeni bütçe onaylanmış gider toplamından düşük olamaz.', 1;
            UPDATE dbo.ClubBudgets SET BudgetAmount=@BudgetAmount,UpdatedAt=SYSDATETIME()
            WHERE ClubBudgetID=@ClubBudgetID;
        END
        ELSE
        BEGIN
            INSERT dbo.ClubBudgets(ClubID,AcademicYear,BudgetAmount)
                VALUES(@ClubID,@AcademicYear,@BudgetAmount);
            SET @ClubBudgetID=CONVERT(INT,SCOPE_IDENTITY());
            SET @Created=1;
        END;
        COMMIT TRANSACTION;
        SELECT b.ClubBudgetID,b.ClubID,c.ClubName,b.AcademicYear,b.BudgetAmount,
               dbo.fn_ClubAvailableBudget(b.ClubID,b.AcademicYear) AS AvailableBudget,b.CreatedAt,b.UpdatedAt,@Created AS WasCreated
        FROM dbo.ClubBudgets b JOIN dbo.Clubs c ON c.ClubID=b.ClubID WHERE b.ClubBudgetID=@ClubBudgetID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

IF OBJECT_ID(N'dbo.usp_ExpenseRequest_List', N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_ExpenseRequest_List AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_ExpenseRequest_List
    @ActorUserID INT,
    @ClubID INT = NULL,
    @EventID INT = NULL,
    @AcademicYear CHAR(9) = NULL,
    @Status NVARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @IsFinance BIT=0;
    IF EXISTS (SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
               WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName IN (N'Financial Officer',N'Student Affairs Coordinator')) SET @IsFinance=1;
    IF @IsFinance=0 AND NOT EXISTS (SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships cm ON cm.UserID=u.UserID
        WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND cm.IsActive=1 AND cm.MembershipType=N'Representative'
          AND (@ClubID IS NULL OR cm.ClubID=@ClubID)
          AND EXISTS (SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID
                      WHERE ur.UserID=u.UserID AND r.RoleName=N'Club Representative'))
        THROW 52001, N'Gider taleplerini görüntüleme yetkiniz yok.', 1;
    SELECT er.ExpenseRequestID,er.EventID,er.ClubID,c.ClubName,er.ClubBudgetID,b.AcademicYear,
           e.Title AS EventTitle,er.ExpenseType,er.Description,er.Amount,er.RequestedByUserID,
           requester.FullName AS RequestedBy,er.RequestedAt,er.Status,er.DecidedByUserID,
           decider.FullName AS DecidedBy,er.DecidedAt,er.DecisionNote,
           COALESCE((SELECT SUM(p.PaymentAmount) FROM dbo.Payments p WHERE p.ExpenseRequestID=er.ExpenseRequestID),0) AS PaidTotal
    FROM dbo.ExpenseRequests er JOIN dbo.Events e ON e.EventID=er.EventID
    JOIN dbo.Clubs c ON c.ClubID=er.ClubID JOIN dbo.ClubBudgets b ON b.ClubBudgetID=er.ClubBudgetID
    JOIN dbo.Users requester ON requester.UserID=er.RequestedByUserID
    LEFT JOIN dbo.Users decider ON decider.UserID=er.DecidedByUserID
    WHERE (@ClubID IS NULL OR er.ClubID=@ClubID) AND (@EventID IS NULL OR er.EventID=@EventID)
      AND (@AcademicYear IS NULL OR b.AcademicYear=@AcademicYear) AND (@Status IS NULL OR er.Status=@Status)
      AND (@IsFinance=1 OR EXISTS (SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships cm ON cm.UserID=u.UserID
          WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND cm.ClubID=er.ClubID AND cm.IsActive=1 AND cm.MembershipType=N'Representative'
            AND EXISTS (SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID
                        WHERE ur.UserID=u.UserID AND r.RoleName=N'Club Representative')))
    ORDER BY er.RequestedAt DESC,er.ExpenseRequestID DESC;
END;
GO

IF OBJECT_ID(N'dbo.usp_ExpenseRequest_EventList', N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_ExpenseRequest_EventList AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_ExpenseRequest_EventList
    @ActorUserID INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS
    (
        SELECT 1 FROM dbo.Users u
        JOIN dbo.UserRoles ur ON ur.UserID=u.UserID
        JOIN dbo.Roles r ON r.RoleID=ur.RoleID
        WHERE u.UserID=@ActorUserID AND u.IsActive=1
          AND r.RoleName=N'Club Representative'
    )
        THROW 52001, N'Etkinlik gider talebi oluşturmak için kulüp temsilcisi yetkisi gerekir.', 1;
    IF NOT EXISTS
    (
        SELECT 1 FROM dbo.ClubMemberships cm
        WHERE cm.UserID=@ActorUserID AND cm.IsActive=1 AND cm.MembershipType=N'Representative'
    )
        THROW 52001, N'Aktif kulüp temsilciliği bulunamadı.', 1;
    SELECT e.EventID,e.ClubID,e.Title,e.StartDateTime,e.Status
    FROM dbo.Events e
    JOIN dbo.ClubMemberships cm ON cm.ClubID=e.ClubID
      AND cm.UserID=@ActorUserID AND cm.IsActive=1 AND cm.MembershipType=N'Representative'
    WHERE e.Status=N'Approved'
    ORDER BY e.StartDateTime DESC,e.EventID DESC;
END;
GO

IF OBJECT_ID(N'dbo.usp_ExpenseRequest_Create', N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_ExpenseRequest_Create AS RETURN 0;');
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
    IF @Amount IS NULL OR @Amount<=0 THROW 52008, N'Gider tutarı sıfırdan büyük olmalıdır.', 1;
    IF @ExpenseType IS NULL OR LEN(LTRIM(RTRIM(@ExpenseType)))=0 THROW 52008, N'Gider türü zorunludur.', 1;
    IF @InitialStatus IS NULL OR @InitialStatus NOT IN (N'Draft',N'Pending') THROW 52008, N'Yeni gider talebi Draft veya Pending olabilir.', 1;
    IF @AcademicYear IS NULL OR @AcademicYear NOT LIKE '[0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9]'
       OR TRY_CONVERT(INT,RIGHT(@AcademicYear,4)) <> TRY_CONVERT(INT,LEFT(@AcademicYear,4))+1
        THROW 52002, N'Akademik yıl YYYY-YYYY biçiminde ve ardışık yıllardan oluşmalıdır.', 1;

    DECLARE @ClubID INT,@ClubBudgetID INT;
    SELECT @ClubID=ClubID FROM dbo.Events WHERE EventID=@EventID;
    IF @ClubID IS NULL THROW 52006, N'İlişkili etkinlik bulunamadı.', 1;
    IF NOT EXISTS
    (
        SELECT 1 FROM dbo.Users u
        JOIN dbo.UserRoles ur ON ur.UserID=u.UserID
        JOIN dbo.Roles r ON r.RoleID=ur.RoleID
        JOIN dbo.ClubMemberships cm ON cm.UserID=u.UserID
        WHERE u.UserID=@RequestedByUserID AND u.IsActive=1
          AND r.RoleName=N'Club Representative'
          AND cm.ClubID=@ClubID AND cm.IsActive=1
          AND cm.MembershipType=N'Representative'
    )
        THROW 52001, N'Gider talebini yalnızca ilgili kulübün aktif temsilcisi oluşturabilir.', 1;
    SELECT @ClubBudgetID=ClubBudgetID FROM dbo.ClubBudgets WHERE ClubID=@ClubID AND AcademicYear=@AcademicYear;
    IF @ClubBudgetID IS NULL THROW 52007, N'Etkinliğin kulübü için bu akademik yıla ait bütçe bulunamadı.', 1;

    BEGIN TRY
        INSERT dbo.ExpenseRequests(EventID,ClubID,ClubBudgetID,ExpenseType,Description,Amount,RequestedByUserID,Status)
        VALUES(@EventID,@ClubID,@ClubBudgetID,LTRIM(RTRIM(@ExpenseType)),@Description,@Amount,@RequestedByUserID,@InitialStatus);
        DECLARE @CreatedExpenseRequestID int=CONVERT(int,SCOPE_IDENTITY());
        SELECT ExpenseRequestID,EventID,ClubID,ClubBudgetID,ExpenseType,Description,Amount,
               RequestedByUserID,RequestedAt,Status
        FROM dbo.ExpenseRequests WHERE ExpenseRequestID=@CreatedExpenseRequestID;
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END;
GO

IF OBJECT_ID(N'dbo.usp_ExpenseRequest_Submit', N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_ExpenseRequest_Submit AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_ExpenseRequest_Submit
    @ExpenseRequestID INT,
    @ActorUserID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @RequestedByUserID INT,@ClubID INT,@CurrentStatus NVARCHAR(20);
    SELECT @RequestedByUserID=RequestedByUserID,@ClubID=ClubID,@CurrentStatus=Status
    FROM dbo.ExpenseRequests WHERE ExpenseRequestID=@ExpenseRequestID;
    IF @CurrentStatus IS NULL THROW 52017,N'Gider talebi bulunamadı.',1;
    IF NOT EXISTS (SELECT 1 FROM dbo.Users u WHERE u.UserID=@ActorUserID AND u.IsActive=1)
       OR (@ActorUserID<>@RequestedByUserID AND NOT EXISTS
          (SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
           WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName IN (N'Financial Officer',N'Student Affairs Coordinator')))
        THROW 52001,N'Yalnızca talep sahibi veya finans yetkilisi taslağı gönderebilir.',1;
    IF @ActorUserID=@RequestedByUserID AND NOT EXISTS
       (SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships cm ON cm.UserID=u.UserID
        WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND cm.ClubID=@ClubID AND cm.IsActive=1 AND cm.MembershipType=N'Representative'
          AND EXISTS (SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID
                      WHERE ur.UserID=u.UserID AND r.RoleName=N'Club Representative'))
       AND NOT EXISTS (SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID
                       WHERE ur.UserID=@ActorUserID AND r.RoleName IN (N'Financial Officer',N'Student Affairs Coordinator'))
        THROW 52001,N'Talep sahibi artık bu kulüp için yetkili değil.',1;
    IF @CurrentStatus<>N'Draft' THROW 52010,N'Yalnızca taslak gider talepleri gönderilebilir.',1;
    BEGIN TRY
        BEGIN TRANSACTION;
        UPDATE dbo.ExpenseRequests SET Status=N'Pending'
        WHERE ExpenseRequestID=@ExpenseRequestID AND Status=N'Draft';
        IF @@ROWCOUNT<>1 THROW 52010,N'Taslak başka bir işlem tarafından güncellendi.',1;
        COMMIT TRANSACTION;
        SELECT ExpenseRequestID,EventID,ClubID,ClubBudgetID,ExpenseType,Description,Amount,
               RequestedByUserID,RequestedAt,Status FROM dbo.ExpenseRequests WHERE ExpenseRequestID=@ExpenseRequestID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

IF OBJECT_ID(N'dbo.usp_ExpenseRequest_Decide', N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_ExpenseRequest_Decide AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_ExpenseRequest_Decide
    @ExpenseRequestID INT,
    @Decision NVARCHAR(20),
    @ActorUserID INT,
    @DecisionNote NVARCHAR(1000)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @Decision IS NULL OR @Decision NOT IN (N'Approved',N'Rejected') THROW 52012, N'Karar Approved veya Rejected olmalıdır.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
                   WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Financial Officer')
        THROW 52001, N'Gider talebini karara bağlamak için finans yetkisi gerekir.', 1;
    DECLARE @ClubBudgetID INT;
    SELECT @ClubBudgetID=ClubBudgetID FROM dbo.ExpenseRequests WHERE ExpenseRequestID=@ExpenseRequestID;
    IF @ClubBudgetID IS NULL THROW 52017, N'Gider talebi bulunamadı.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @LockedBudgetID INT,@CurrentStatus NVARCHAR(20),@Amount DECIMAL(19,2),@BudgetAmount DECIMAL(19,2),@ApprovedTotal DECIMAL(38,2);
        /* Every decision locks the budget before its request, serializing all approvals for that budget. */
        SELECT @LockedBudgetID=ClubBudgetID,@BudgetAmount=BudgetAmount
        FROM dbo.ClubBudgets WITH (UPDLOCK,HOLDLOCK) WHERE ClubBudgetID=@ClubBudgetID;
        SELECT @CurrentStatus=Status,@Amount=Amount FROM dbo.ExpenseRequests WITH (UPDLOCK,HOLDLOCK)
        WHERE ExpenseRequestID=@ExpenseRequestID AND ClubBudgetID=@LockedBudgetID;
        IF @CurrentStatus IS NULL THROW 52017, N'Gider talebi bulunamadı.', 1;
        IF @CurrentStatus<>N'Pending' THROW 52010, N'Yalnızca bekleyen gider talepleri karara bağlanabilir.', 1;
        IF @Decision=N'Approved'
        BEGIN
            SELECT @ApprovedTotal=COALESCE(SUM(Amount),0) FROM dbo.ExpenseRequests
            WHERE ClubBudgetID=@ClubBudgetID AND Status=N'Approved';
            IF @ApprovedTotal+@Amount>@BudgetAmount
                THROW 52011, N'Gider onayı yıllık kullanılabilir bütçeyi aşar.', 1;
        END;
        UPDATE dbo.ExpenseRequests SET Status=@Decision,DecidedByUserID=@ActorUserID,
               DecidedAt=SYSDATETIME(),DecisionNote=@DecisionNote
        WHERE ExpenseRequestID=@ExpenseRequestID AND Status=N'Pending';
        IF @@ROWCOUNT<>1 THROW 52010, N'Gider talebi başka bir işlem tarafından güncellendi.', 1;
        COMMIT TRANSACTION;
        SELECT ExpenseRequestID,EventID,ClubID,ClubBudgetID,ExpenseType,Description,Amount,
               RequestedByUserID,RequestedAt,Status,DecidedByUserID,DecidedAt,DecisionNote
        FROM dbo.ExpenseRequests WHERE ExpenseRequestID=@ExpenseRequestID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

IF OBJECT_ID(N'dbo.usp_Payment_List', N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Payment_List AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Payment_List
    @ActorUserID INT,
    @ExpenseRequestID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @IsFinance BIT=0;
    IF EXISTS (SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
               WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Financial Officer') SET @IsFinance=1;
    IF @IsFinance=0
        THROW 52001, N'Ödeme kayıtlarını yalnızca finans yöneticisi görüntüleyebilir.', 1;
    SELECT p.PaymentID,p.ExpenseRequestID,er.ClubID,c.ClubName,er.EventID,e.Title AS EventTitle,
           p.PaymentAmount,p.PaidAt,p.RecordedByUserID,u.FullName AS RecordedBy,p.IdempotencyKey,p.Notes
    FROM dbo.Payments p JOIN dbo.ExpenseRequests er ON er.ExpenseRequestID=p.ExpenseRequestID
    JOIN dbo.Clubs c ON c.ClubID=er.ClubID JOIN dbo.Events e ON e.EventID=er.EventID
    JOIN dbo.Users u ON u.UserID=p.RecordedByUserID
    WHERE (@ExpenseRequestID IS NULL OR p.ExpenseRequestID=@ExpenseRequestID)
      AND (@IsFinance=1 OR EXISTS (SELECT 1 FROM dbo.Users u JOIN dbo.ClubMemberships cm ON cm.UserID=u.UserID
          WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND cm.ClubID=er.ClubID AND cm.IsActive=1 AND cm.MembershipType=N'Representative'
            AND EXISTS (SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID
                        WHERE ur.UserID=u.UserID AND r.RoleName=N'Club Representative')))
    ORDER BY p.PaidAt DESC,p.PaymentID DESC;
END;
GO

IF OBJECT_ID(N'dbo.usp_Payment_Create', N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Payment_Create AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Payment_Create
    @ExpenseRequestID INT,
    @PaymentAmount DECIMAL(19,2),
    @IdempotencyKey UNIQUEIDENTIFIER,
    @ActorUserID INT,
    @PaidAt DATETIME2(7)=NULL,
    @Notes NVARCHAR(500)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.Users u JOIN dbo.UserRoles ur ON ur.UserID=u.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
                   WHERE u.UserID=@ActorUserID AND u.IsActive=1 AND r.RoleName=N'Financial Officer')
        THROW 52001, N'Ödeme kaydetmek için finans yetkisi gerekir.', 1;
    IF @PaymentAmount IS NULL OR @PaymentAmount<=0 THROW 52014, N'Ödeme tutarı sıfırdan büyük olmalıdır.', 1;
    IF @IdempotencyKey IS NULL THROW 52016, N'Ödeme tekrarı güvenliği için işlem anahtarı zorunludur.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @Status NVARCHAR(20),@RequestAmount DECIMAL(19,2),@PaidTotal DECIMAL(38,2),@PaymentID BIGINT;
        SELECT @Status=Status,@RequestAmount=Amount FROM dbo.ExpenseRequests WITH (UPDLOCK,HOLDLOCK)
        WHERE ExpenseRequestID=@ExpenseRequestID;
        IF @Status IS NULL THROW 52017, N'Gider talebi bulunamadı.', 1;
        IF @Status<>N'Approved' THROW 52013, N'Yalnızca onaylanmış gider talepleri için ödeme yapılabilir.', 1;

        SELECT @PaymentID=PaymentID FROM dbo.Payments WITH (UPDLOCK,HOLDLOCK) WHERE IdempotencyKey=@IdempotencyKey;
        IF @PaymentID IS NOT NULL
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.Payments WHERE PaymentID=@PaymentID
                           AND ExpenseRequestID=@ExpenseRequestID AND PaymentAmount=@PaymentAmount)
                THROW 52016, N'İşlem anahtarı daha önce farklı bir ödeme için kullanılmış.', 1;
        END
        ELSE
        BEGIN
            SELECT @PaidTotal=COALESCE(SUM(PaymentAmount),0) FROM dbo.Payments WHERE ExpenseRequestID=@ExpenseRequestID;
            IF @PaidTotal+@PaymentAmount>@RequestAmount
                THROW 52015, N'Ödeme toplamı onaylanmış gider tutarını aşamaz.', 1;
            INSERT dbo.Payments(ExpenseRequestID,PaymentAmount,PaidAt,RecordedByUserID,IdempotencyKey,Notes)
                VALUES(@ExpenseRequestID,@PaymentAmount,COALESCE(@PaidAt,SYSDATETIME()),@ActorUserID,@IdempotencyKey,@Notes);
            SET @PaymentID=CONVERT(BIGINT,SCOPE_IDENTITY());
        END;
        COMMIT TRANSACTION;
        SELECT PaymentID,ExpenseRequestID,PaymentAmount,PaidAt,RecordedByUserID,IdempotencyKey,Notes
        FROM dbo.Payments WHERE PaymentID=@PaymentID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* Schema verification output for repeatable setup and review. */
SELECT t.name AS TableName,c.column_id,c.name AS ColumnName,ty.name AS TypeName,c.is_nullable
FROM sys.tables t JOIN sys.columns c ON c.object_id=t.object_id JOIN sys.types ty ON ty.user_type_id=c.user_type_id
WHERE t.name IN (N'ClubBudgets',N'ExpenseRequests',N'Payments') ORDER BY t.name,c.column_id;
SELECT o.name,o.type_desc FROM sys.objects o WHERE o.is_ms_shipped=0
AND (o.name LIKE N'usp_ClubBudget_%' OR o.name LIKE N'usp_ExpenseRequest_%' OR o.name LIKE N'usp_Payment_%' OR o.name=N'fn_ClubAvailableBudget')
ORDER BY o.type_desc,o.name;
GO

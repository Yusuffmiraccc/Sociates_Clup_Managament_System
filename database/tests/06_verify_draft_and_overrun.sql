IF DB_NAME() <> N'Societas_A06_Test'
    THROW 52109, N'A06 SQL test is restricted to Societas_A06_Test.', 1;
GO
SET NOCOUNT ON;
DECLARE @Tag NVARCHAR(40)=N'CODEX_A06_20261125';
DECLARE @ClubID INT=(SELECT ClubID FROM dbo.Clubs WHERE ClubName=N'__'+@Tag+N'_CLUB_A__');
DECLARE @EventID INT=(SELECT EventID FROM dbo.Events WHERE Title=N'__'+@Tag+N'_EVENT_1__');
DECLARE @RepID INT=(SELECT UserID FROM dbo.Users WHERE Email=@Tag+N'_rep@example.invalid');
DECLARE @FinanceID INT=(SELECT UserID FROM dbo.Users WHERE Email=@Tag+N'_finance@example.invalid');
DECLARE @OutsiderID INT=(SELECT UserID FROM dbo.Users WHERE Email=@Tag+N'_outsider@example.invalid');
DECLARE @DraftID INT,@TooLargeID INT,@RejectedExpenseID INT,@Rejected BIT,@Before DECIMAL(19,2);
SET @Before=dbo.fn_ClubAvailableBudget(@ClubID,'2026-2027');
EXEC dbo.usp_ExpenseRequest_Create @EventID,'2026-2027',N'Draft test',1000.00,@RepID,N'__A06_DRAFT__',N'Draft';
SELECT @DraftID=ExpenseRequestID FROM dbo.ExpenseRequests WHERE Description=N'__A06_DRAFT__';
IF (SELECT Status FROM dbo.ExpenseRequests WHERE ExpenseRequestID=@DraftID)<>N'Draft'
   OR dbo.fn_ClubAvailableBudget(@ClubID,'2026-2027')<>@Before
    THROW 52300,N'Draft request was not distinct or affected available budget.',1;
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ExpenseRequest_Decide @DraftID,N'Approved',@FinanceID,NULL; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52010 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52301,N'Draft was approved without submission.',1;
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ExpenseRequest_Submit @DraftID,@OutsiderID; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52001 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52302,N'Unauthorized actor submitted a draft.',1;
EXEC dbo.usp_ExpenseRequest_Submit @DraftID,@RepID;
IF (SELECT Status FROM dbo.ExpenseRequests WHERE ExpenseRequestID=@DraftID)<>N'Pending'
   OR dbo.fn_ClubAvailableBudget(@ClubID,'2026-2027')<>@Before
    THROW 52303,N'Draft submission did not enter Pending without consuming budget.',1;
EXEC dbo.usp_ExpenseRequest_Decide @DraftID,N'Approved',@FinanceID,N'Draft workflow test';
IF dbo.fn_ClubAvailableBudget(@ClubID,'2026-2027')<>@Before-1000.00
    THROW 52304,N'Approved submitted draft was not included in spend.',1;

/* Budget at this point has 19,000 available after the two concurrent and prior approvals. */
EXEC dbo.usp_ExpenseRequest_Create @EventID,'2026-2027',N'Overrun test',19000.01,@RepID,N'__A06_OVERRUN__';
SELECT @TooLargeID=ExpenseRequestID FROM dbo.ExpenseRequests WHERE Description=N'__A06_OVERRUN__';
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ExpenseRequest_Decide @TooLargeID,N'Approved',@FinanceID,NULL; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52011 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52305,N'Approval beyond the remaining budget was accepted.',1;
IF (SELECT Status FROM dbo.ExpenseRequests WHERE ExpenseRequestID=@TooLargeID)<>N'Pending'
   OR dbo.fn_ClubAvailableBudget(@ClubID,'2026-2027')<>@Before-1000.00
    THROW 52306,N'Rejected over-budget approval left partial financial changes.',1;

SET @Rejected=0;
SELECT @RejectedExpenseID=ExpenseRequestID FROM dbo.ExpenseRequests WHERE Description=N'__A06_REJECTED__';
BEGIN TRY
    EXEC dbo.usp_Payment_Create @RejectedExpenseID,1.00,
        'a06a0000-0000-4000-8000-000000000099',@FinanceID,NULL,NULL;
END TRY
BEGIN CATCH IF ERROR_NUMBER()=52013 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52307,N'Payment against rejected request was accepted.',1;
PRINT N'PASS: Draft, Pending, Approved and Rejected remain distinct; submit permissions and transitions verified.';
PRINT N'PASS: budget overrun is rejected without status or balance changes.';
PRINT N'PASS: payment against rejected expense is rejected.';
GO

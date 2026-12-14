IF DB_NAME() <> N'Societas_A06_Test'
    THROW 52109, N'A06 SQL test is restricted to Societas_A06_Test.', 1;
GO
SET NOCOUNT ON;
DECLARE @Tag NVARCHAR(40)=N'CODEX_A06_20261125';
DECLARE @ClubID INT=(SELECT ClubID FROM dbo.Clubs WHERE ClubName=N'__'+@Tag+N'_CLUB_A__');
DECLARE @EventID INT=(SELECT EventID FROM dbo.Events WHERE Title=N'__'+@Tag+N'_EVENT_1__');
DECLARE @FinanceID INT=(SELECT UserID FROM dbo.Users WHERE Email=@Tag+N'_finance@example.invalid');
DECLARE @BudgetID INT=(SELECT ClubBudgetID FROM dbo.ClubBudgets WHERE ClubID=@ClubID AND AcademicYear='2026-2027');
DECLARE @ExpenseID INT=(SELECT ExpenseRequestID FROM dbo.ExpenseRequests WHERE Description=N'__A06_APPROVED__');
DECLARE @Rejected BIT;
SET @Rejected=0;
BEGIN TRY
    INSERT dbo.ExpenseRequests(EventID,ClubID,ClubBudgetID,ExpenseType,Amount,RequestedByUserID,Status)
    VALUES(@EventID,@ClubID,@BudgetID,N'Invalid status direct test',1.00,@FinanceID,N'Unknown');
END TRY
BEGIN CATCH IF ERROR_NUMBER()=547 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52320,N'Unknown direct expense status was accepted.',1;
SET @Rejected=0;
BEGIN TRY
    INSERT dbo.Payments(ExpenseRequestID,PaymentAmount,RecordedByUserID,IdempotencyKey)
    VALUES(@ExpenseID,0.00,@FinanceID,NEWID());
END TRY
BEGIN CATCH IF ERROR_NUMBER()=547 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52321,N'Zero direct payment was accepted.',1;
SET @Rejected=0;
BEGIN TRY
    INSERT dbo.ClubBudgets(ClubID,AcademicYear,BudgetAmount) VALUES(@ClubID,'2030-2032',1.00);
END TRY
BEGIN CATCH IF ERROR_NUMBER()=547 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52322,N'Nonconsecutive academic year was accepted.',1;
PRINT N'PASS: invalid direct status, zero payment and malformed academic year rejected by constraints.';
GO

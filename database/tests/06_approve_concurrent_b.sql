IF DB_NAME() <> N'Societas_A06_Test'
    THROW 52109, N'A06 SQL test is restricted to Societas_A06_Test.', 1;
GO
SET NOCOUNT ON;
DECLARE @Tag NVARCHAR(40)=N'CODEX_A06_20261125';
DECLARE @Actor INT=(SELECT UserID FROM dbo.Users WHERE Email=@Tag+N'_finance@example.invalid');
DECLARE @Expense INT=(SELECT ExpenseRequestID FROM dbo.ExpenseRequests WHERE Description=N'__A06_CONCURRENT_B__');
IF @Actor IS NULL OR @Expense IS NULL THROW 52201,N'Concurrency fixture B is missing.',1;
WAITFOR DELAY '00:00:02';
BEGIN TRY
    EXEC dbo.usp_ExpenseRequest_Decide @Expense,N'Approved',@Actor,N'Concurrent SQL test';
    PRINT N'APPROVED_B';
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()=52011 PRINT N'REJECTED_B_BUDGET';
    ELSE THROW;
END CATCH;
GO

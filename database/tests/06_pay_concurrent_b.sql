IF DB_NAME() <> N'Societas_A06_Test'
    THROW 52109, N'A06 SQL test is restricted to Societas_A06_Test.', 1;
GO
SET NOCOUNT ON;
DECLARE @Tag NVARCHAR(40)=N'CODEX_A06_20261125';
DECLARE @Actor INT=(SELECT UserID FROM dbo.Users WHERE Email=@Tag+N'_finance@example.invalid');
DECLARE @Expense INT=(SELECT ExpenseRequestID FROM dbo.ExpenseRequests WHERE Description=N'__A06_APPROVED__');
DECLARE @Key UNIQUEIDENTIFIER=CONVERT(UNIQUEIDENTIFIER,'a06a0000-0000-4000-8000-000000000002');
IF @Actor IS NULL OR @Expense IS NULL THROW 52211,N'Payment concurrency fixture is missing.',1;
WAITFOR DELAY '00:00:02';
BEGIN TRY
    EXEC dbo.usp_Payment_Create @Expense,6000.00,@Key,@Actor,NULL,N'Concurrent payment B';
    PRINT N'PAYMENT_ACCEPTED_B';
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()=52015 PRINT N'PAYMENT_REJECTED_B_LIMIT';
    ELSE THROW;
END CATCH;
GO

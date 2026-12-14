IF DB_NAME() <> N'Societas_A06_Test'
    THROW 52109, N'A06 SQL test is restricted to Societas_A06_Test.', 1;
GO
SET NOCOUNT ON;
DECLARE @Tag NVARCHAR(40)=N'CODEX_A06_20261125';
DECLARE @Actor INT=(SELECT UserID FROM dbo.Users WHERE Email=@Tag+N'_finance@example.invalid');
DECLARE @Expense INT=(SELECT ExpenseRequestID FROM dbo.ExpenseRequests WHERE Description=N'__A06_APPROVED__');
DECLARE @Key UNIQUEIDENTIFIER=CONVERT(UNIQUEIDENTIFIER,'a06a0000-0000-4000-8000-000000000003');
IF @Actor IS NULL OR @Expense IS NULL THROW 52212,N'Idempotency concurrency fixture is missing.',1;
WAITFOR DELAY '00:00:02';
EXEC dbo.usp_Payment_Create @Expense,1000.00,@Key,@Actor,NULL,N'Same-key retry';
PRINT N'SAME_KEY_CALL_A_OK';
GO

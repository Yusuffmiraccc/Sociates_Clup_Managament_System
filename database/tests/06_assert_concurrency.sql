IF DB_NAME() <> N'Societas_A06_Test'
    THROW 52109, N'A06 SQL test is restricted to Societas_A06_Test.', 1;
GO
SET NOCOUNT ON;
DECLARE @Tag NVARCHAR(40)=N'CODEX_A06_20261125';
DECLARE @ClubID INT=(SELECT ClubID FROM dbo.Clubs WHERE ClubName=N'__'+@Tag+N'_CLUB_A__');
DECLARE @RequestA INT=(SELECT ExpenseRequestID FROM dbo.ExpenseRequests WHERE Description=N'__A06_CONCURRENT_A__');
DECLARE @RequestB INT=(SELECT ExpenseRequestID FROM dbo.ExpenseRequests WHERE Description=N'__A06_CONCURRENT_B__');
DECLARE @PaymentExpense INT=(SELECT ExpenseRequestID FROM dbo.ExpenseRequests WHERE Description=N'__A06_APPROVED__');
DECLARE @SameKey UNIQUEIDENTIFIER=CONVERT(UNIQUEIDENTIFIER,'a06a0000-0000-4000-8000-000000000003');
DECLARE @ApprovedCount INT=(SELECT COUNT(*) FROM dbo.ExpenseRequests WHERE ExpenseRequestID IN (@RequestA,@RequestB) AND Status=N'Approved');
DECLARE @PendingCount INT=(SELECT COUNT(*) FROM dbo.ExpenseRequests WHERE ExpenseRequestID IN (@RequestA,@RequestB) AND Status=N'Pending');
DECLARE @ConcurrentPayments INT=(SELECT COUNT(*) FROM dbo.Payments WHERE IdempotencyKey IN
 (CONVERT(UNIQUEIDENTIFIER,'a06a0000-0000-4000-8000-000000000001'),CONVERT(UNIQUEIDENTIFIER,'a06a0000-0000-4000-8000-000000000002')));
IF @ApprovedCount<>1 OR @PendingCount<>1
    THROW 52220,N'Concurrent approvals did not serialize to exactly one approval and one pending request.',1;
IF dbo.fn_ClubAvailableBudget(@ClubID,'2026-2027')<>20000.00
    THROW 52221,N'Concurrent approvals overspent or miscomputed the budget.',1;
IF @ConcurrentPayments<>1
    THROW 52222,N'Concurrent partial payments exceeded the approved expense limit.',1;
IF (SELECT SUM(PaymentAmount) FROM dbo.Payments WHERE ExpenseRequestID=@PaymentExpense)<>17000.00
    THROW 52223,N'Concurrent payment totals are inconsistent.',1;
IF (SELECT COUNT(*) FROM dbo.Payments WHERE IdempotencyKey=@SameKey)<>1
    THROW 52224,N'Concurrent idempotency-key calls created more than one payment.',1;
PRINT N'PASS: concurrent different approvals serialized; only one fit the remaining budget.';
PRINT N'PASS: concurrent partial payments serialized; total did not exceed approved expense.';
PRINT N'PASS: concurrent same-key payment request produced one idempotent payment.';
GO

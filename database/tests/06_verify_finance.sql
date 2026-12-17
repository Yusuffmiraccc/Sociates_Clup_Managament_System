/* Live Stage 06 SQL integration tests. Fixtures are removed by 06_cleanup_finance.sql. */
IF DB_NAME() <> N'Societas_A06_Test'
    THROW 52109, N'A06 SQL test is restricted to Societas_A06_Test.', 1;
GO
SET NOCOUNT ON;
DECLARE @Tag NVARCHAR(40)=N'CODEX_A06_20261125';
DECLARE @CoordinatorID INT=(SELECT UserID FROM dbo.Users WHERE Email=@Tag+N'_coord@example.invalid');
DECLARE @FinanceID INT=(SELECT UserID FROM dbo.Users WHERE Email=@Tag+N'_finance@example.invalid');
DECLARE @RepID INT=(SELECT UserID FROM dbo.Users WHERE Email=@Tag+N'_rep@example.invalid');
DECLARE @OutsiderID INT=(SELECT UserID FROM dbo.Users WHERE Email=@Tag+N'_outsider@example.invalid');
DECLARE @ClubA INT=(SELECT ClubID FROM dbo.Clubs WHERE ClubName=N'__'+@Tag+N'_CLUB_A__');
DECLARE @ClubB INT=(SELECT ClubID FROM dbo.Clubs WHERE ClubName=N'__'+@Tag+N'_CLUB_B__');
DECLARE @Event1 INT=(SELECT EventID FROM dbo.Events WHERE Title=N'__'+@Tag+N'_EVENT_1__');
DECLARE @Event2 INT=(SELECT EventID FROM dbo.Events WHERE Title=N'__'+@Tag+N'_EVENT_2__');
DECLARE @Rejected BIT,@ExpenseApproved INT,@ExpensePending INT,@ExpenseRejected INT,@ExpenseOver INT;
DECLARE @PaymentKey UNIQUEIDENTIFIER=NEWID(),@PaymentKey2 UNIQUEIDENTIFIER=NEWID(),@TempKey UNIQUEIDENTIFIER;
DECLARE @PaymentID BIGINT,@PaymentCount INT,@Available DECIMAL(19,2);
IF @CoordinatorID IS NULL OR @FinanceID IS NULL OR @RepID IS NULL OR @OutsiderID IS NULL OR @ClubA IS NULL OR @ClubB IS NULL OR @Event1 IS NULL OR @Event2 IS NULL
    THROW 52110, N'Run 06_setup_finance_test_data.sql before this test.', 1;

/* Budget create/update, zero balance, club/year scoping, and exact remaining formula. */
EXEC dbo.usp_ClubBudget_Save @ClubA,'2026-2027',100000.00,@FinanceID;
EXEC dbo.usp_ClubBudget_Save @ClubA,'2027-2028',30000.00,@FinanceID;
EXEC dbo.usp_ClubBudget_Save @ClubA,'2028-2029',0.00,@FinanceID;
EXEC dbo.usp_ClubBudget_Save @ClubB,'2026-2027',500.00,@FinanceID;
SET @Available=dbo.fn_ClubAvailableBudget(@ClubA,'2026-2027');
IF @Available<>100000.00 THROW 52111, N'Initial available budget is incorrect.', 1;
IF dbo.fn_ClubAvailableBudget(@ClubA,'2027-2028')<>30000.00
   OR dbo.fn_ClubAvailableBudget(@ClubB,'2026-2027')<>500.00
   OR dbo.fn_ClubAvailableBudget(@ClubA,'2028-2029')<>0.00
    THROW 52112, N'Club/year budget isolation or zero allocation failed.', 1;
IF dbo.fn_ClubAvailableBudget(@ClubB,'2027-2028') IS NOT NULL
    THROW 52113, N'Missing club/year budget must return NULL.', 1;
PRINT N'PASS: budget save, zero allocation, missing budget and club/year isolation.';

/* Pending/rejected claims do not consume; approved expense, not payment total, does. */
EXEC dbo.usp_ExpenseRequest_Create @Event1,'2026-2027',N'Approved test',20000.00,@RepID,N'__A06_APPROVED__';
SELECT @ExpenseApproved=MAX(ExpenseRequestID) FROM dbo.ExpenseRequests WHERE EventID=@Event1 AND Description=N'__A06_APPROVED__';
EXEC dbo.usp_ExpenseRequest_Create @Event1,'2026-2027',N'Pending test',10000.00,@RepID,N'__A06_PENDING__';
SELECT @ExpensePending=MAX(ExpenseRequestID) FROM dbo.ExpenseRequests WHERE EventID=@Event1 AND Description=N'__A06_PENDING__';
EXEC dbo.usp_ExpenseRequest_Create @Event1,'2026-2027',N'Rejected test',5000.00,@RepID,N'__A06_REJECTED__';
SELECT @ExpenseRejected=MAX(ExpenseRequestID) FROM dbo.ExpenseRequests WHERE EventID=@Event1 AND Description=N'__A06_REJECTED__';
EXEC dbo.usp_ExpenseRequest_Decide @ExpenseRejected,N'Rejected',@FinanceID,N'Test rejection';
EXEC dbo.usp_ExpenseRequest_Decide @ExpenseApproved,N'Approved',@FinanceID,N'Test approval';
SET @Available=dbo.fn_ClubAvailableBudget(@ClubA,'2026-2027');
IF @Available<>80000.00 THROW 52114, N'Only the approved expense should reduce the available budget.', 1;
IF (SELECT Status FROM dbo.ExpenseRequests WHERE ExpenseRequestID=@ExpensePending)<>N'Pending'
   OR (SELECT Status FROM dbo.ExpenseRequests WHERE ExpenseRequestID=@ExpenseRejected)<>N'Rejected'
    THROW 52115, N'Expense request states were not preserved.', 1;
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ExpenseRequest_Decide @ExpenseApproved,N'Approved',@FinanceID,NULL; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52010 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52116, N'A second decision on an approved request was accepted.', 1;
PRINT N'PASS: request creation, status transitions, idempotent decision guard, approved-spend function.';

/* Server-side validation and authorization. */
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ClubBudget_Save @ClubA,'2026-2027',19999.99,@FinanceID; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52005 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52117, N'Budget below approved spend was accepted.', 1;
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ClubBudget_Save @ClubA,'2026-2027',-1.00,@FinanceID; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52003 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52118, N'Negative budget was accepted.', 1;
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ClubBudget_Save @ClubA,'2026-2028',100.00,@FinanceID; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52002 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52119, N'Invalid academic year was accepted.', 1;
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ClubBudget_Save 2147483000,'2026-2027',100.00,@FinanceID; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52004 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52120, N'Nonexistent club budget was accepted.', 1;
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ClubBudget_Save @ClubA,'2029-2030',100.00,@CoordinatorID; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52001 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52121, N'Coordinator budget edit was accepted.', 1;
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ClubBudget_Save @ClubA,'2029-2030',100.00,@OutsiderID; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52001 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52143, N'Outsider budget edit was accepted.', 1;
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ExpenseRequest_Create @Event1,'2026-2027',N'Test',10.00,@OutsiderID,NULL; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52001 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52122, N'Unauthorized expense request was accepted.', 1;
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ExpenseRequest_Create -2147483000,'2026-2027',N'Test',10.00,@RepID,NULL; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52006 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52123, N'Expense request for nonexistent event was accepted.', 1;
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ExpenseRequest_Create @Event1,'2026-2027',N'Test',-1.00,@RepID,NULL; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52008 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52124, N'Negative expense amount was accepted.', 1;
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_ExpenseRequest_Decide @ExpensePending,N'Approved',@OutsiderID,NULL; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52001 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52125, N'Unauthorized expense approval was accepted.', 1;
PRINT N'PASS: negative/malformed amounts, bad references, budget overrun and authorization rejected.';

/* Partial payments, replay safety, overpayment protection, and separation from budget spend. */
EXEC dbo.usp_Payment_Create @ExpenseApproved,5000.00,@PaymentKey,@FinanceID,NULL,N'Part one';
SELECT @PaymentID=PaymentID FROM dbo.Payments WHERE IdempotencyKey=@PaymentKey;
EXEC dbo.usp_Payment_Create @ExpenseApproved,5000.00,@PaymentKey,@FinanceID,NULL,N'Part one retry';
IF (SELECT COUNT(*) FROM dbo.Payments WHERE IdempotencyKey=@PaymentKey)<>1
    THROW 52126, N'Idempotent payment retry created an additional payment.', 1;
EXEC dbo.usp_Payment_Create @ExpenseApproved,5000.00,@PaymentKey2,@FinanceID,NULL,N'Part two';
SELECT @PaymentCount=COUNT(*) FROM dbo.Payments WHERE ExpenseRequestID=@ExpenseApproved;
IF @PaymentCount<>2 THROW 52127, N'Partial payments were not stored separately.', 1;
IF dbo.fn_ClubAvailableBudget(@ClubA,'2026-2027')<>80000.00
    THROW 52128, N'Payment totals were incorrectly used in the available-budget function.', 1;
SET @Rejected=0;
SET @TempKey=NEWID();
BEGIN TRY EXEC dbo.usp_Payment_Create @ExpenseApproved,10001.00,@TempKey,@FinanceID,NULL,NULL; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52015 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52129, N'Overpayment was accepted.', 1;
SET @Rejected=0;
SET @TempKey=NEWID();
BEGIN TRY EXEC dbo.usp_Payment_Create @ExpensePending,1.00,@TempKey,@FinanceID,NULL,NULL; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52013 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52130, N'Payment against a pending expense was accepted.', 1;
SET @Rejected=0;
BEGIN TRY EXEC dbo.usp_Payment_Create @ExpenseApproved,5000.01,@PaymentKey,@FinanceID,NULL,NULL; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52016 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52131, N'Conflicting idempotency key reuse was accepted.', 1;
SET @Rejected=0;
SET @TempKey=NEWID();
BEGIN TRY EXEC dbo.usp_Payment_Create -2147483000,1.00,@TempKey,@FinanceID,NULL,NULL; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52017 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52132, N'Payment for nonexistent expense was accepted.', 1;
SET @Rejected=0;
SET @TempKey=NEWID();
BEGIN TRY EXEC dbo.usp_Payment_Create @ExpenseApproved,-1.00,@TempKey,@FinanceID,NULL,NULL; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52014 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52133, N'Negative payment was accepted.', 1;
SET @Rejected=0;
SET @TempKey=NEWID();
BEGIN TRY EXEC dbo.usp_Payment_Create @ExpenseApproved,1.00,@TempKey,@OutsiderID,NULL,NULL; END TRY
BEGIN CATCH IF ERROR_NUMBER()=52001 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52134, N'Unauthorized payment was accepted.', 1;
PRINT N'PASS: partial payments, idempotency, payment limits and payment/budget separation.';

/* Two concurrent claims cannot jointly spend more than the budget remainder. */
EXEC dbo.usp_ExpenseRequest_Create @Event2,'2026-2027',N'Concurrency A',60000.00,@RepID,N'__A06_CONCURRENT_A__';
EXEC dbo.usp_ExpenseRequest_Create @Event2,'2026-2027',N'Concurrency B',60000.00,@RepID,N'__A06_CONCURRENT_B__';
PRINT N'PASS: concurrency fixtures created; run the A and B scripts concurrently, then the verification query.';

/* Cross-table and single-table constraints must also reject direct SQL writes. */
SET @Rejected=0;
BEGIN TRY
    INSERT dbo.ClubBudgets(ClubID,AcademicYear,BudgetAmount) VALUES(@ClubA,'2026-2027',1.00);
END TRY BEGIN CATCH IF ERROR_NUMBER() IN (2601,2627) SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52135, N'Duplicate club/year budget insert was accepted.', 1;
SET @Rejected=0;
BEGIN TRY
    INSERT dbo.ClubBudgets(ClubID,AcademicYear,BudgetAmount) VALUES(2147483000,'2030-2031',1.00);
END TRY BEGIN CATCH IF ERROR_NUMBER()=547 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52136, N'Budget with invalid club foreign key was accepted.', 1;
SET @Rejected=0;
BEGIN TRY
    INSERT dbo.ClubBudgets(ClubID,AcademicYear,BudgetAmount) VALUES(@ClubB,'2030-2031',-1.00);
END TRY BEGIN CATCH IF ERROR_NUMBER()=547 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52140, N'Negative direct budget insert was accepted.', 1;
SET @Rejected=0;
BEGIN TRY
    INSERT dbo.ExpenseRequests(EventID,ClubID,ClubBudgetID,ExpenseType,Amount,RequestedByUserID)
    VALUES(-2147483000,@ClubA,(SELECT ClubBudgetID FROM dbo.ClubBudgets WHERE ClubID=@ClubA AND AcademicYear='2026-2027'),N'Test',1.00,@RepID);
END TRY BEGIN CATCH IF ERROR_NUMBER()=547 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52137, N'Expense with invalid event foreign key was accepted.', 1;
SET @Rejected=0;
BEGIN TRY
    INSERT dbo.ExpenseRequests(EventID,ClubID,ClubBudgetID,ExpenseType,Amount,RequestedByUserID)
    VALUES(@Event1,@ClubA,(SELECT ClubBudgetID FROM dbo.ClubBudgets WHERE ClubID=@ClubA AND AcademicYear='2026-2027'),N'Test',-1.00,@RepID);
END TRY BEGIN CATCH IF ERROR_NUMBER()=547 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52138, N'Negative expense direct insert was accepted.', 1;
SET @Rejected=0;
BEGIN TRY
    INSERT dbo.Payments(ExpenseRequestID,PaymentAmount,RecordedByUserID,IdempotencyKey)
    VALUES(@ExpenseApproved,-1.00,@FinanceID,NEWID());
END TRY BEGIN CATCH IF ERROR_NUMBER()=547 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52141, N'Negative direct payment insert was accepted.', 1;
SET @Rejected=0;
BEGIN TRY
    INSERT dbo.Payments(ExpenseRequestID,PaymentAmount,RecordedByUserID,IdempotencyKey)
    VALUES(-2147483000,1.00,@FinanceID,NEWID());
END TRY BEGIN CATCH IF ERROR_NUMBER()=547 SET @Rejected=1; ELSE THROW; END CATCH;
IF @Rejected=0 THROW 52142, N'Payment with invalid expense foreign key was accepted.', 1;
IF (SELECT COUNT(*) FROM sys.foreign_keys WHERE parent_object_id=OBJECT_ID(N'dbo.ExpenseRequests') AND is_disabled=0 AND is_not_trusted=0)<>4
   OR (SELECT COUNT(*) FROM sys.foreign_keys WHERE parent_object_id=OBJECT_ID(N'dbo.Payments') AND is_disabled=0 AND is_not_trusted=0)<>2
   OR NOT EXISTS(SELECT 1 FROM sys.check_constraints WHERE parent_object_id=OBJECT_ID(N'dbo.ClubBudgets') AND is_disabled=0 AND is_not_trusted=0)
   OR NOT EXISTS(SELECT 1 FROM sys.key_constraints WHERE parent_object_id=OBJECT_ID(N'dbo.ClubBudgets') AND name=N'UQ_ClubBudgets_Club_Year')
   OR NOT EXISTS(SELECT 1 FROM sys.key_constraints WHERE parent_object_id=OBJECT_ID(N'dbo.Payments') AND name=N'UQ_Payments_IdempotencyKey')
    THROW 52139, N'Expected finance integrity constraints are missing or untrusted.', 1;
PRINT N'PASS: direct-SQL FK/CHECK/UNIQUE constraints and finance metadata verified.';
GO

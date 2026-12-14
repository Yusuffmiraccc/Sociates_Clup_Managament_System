/* Deletes only rows created by the tagged disposable Stage 06 integration suite. */
IF DB_NAME() <> N'Societas_A06_Test'
    THROW 52209, N'A06 fixture cleanup is restricted to Societas_A06_Test.', 1;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
DECLARE @Tag NVARCHAR(40)=N'CODEX_A06_20261125';
BEGIN TRANSACTION;
DELETE p FROM dbo.Payments p JOIN dbo.ExpenseRequests er ON er.ExpenseRequestID=p.ExpenseRequestID
JOIN dbo.Events e ON e.EventID=er.EventID
WHERE e.Title IN (N'__'+@Tag+N'_EVENT_1__',N'__'+@Tag+N'_EVENT_2__');
DELETE er FROM dbo.ExpenseRequests er JOIN dbo.Events e ON e.EventID=er.EventID
WHERE e.Title IN (N'__'+@Tag+N'_EVENT_1__',N'__'+@Tag+N'_EVENT_2__');
DELETE b FROM dbo.ClubBudgets b JOIN dbo.Clubs c ON c.ClubID=b.ClubID
WHERE c.ClubName IN (N'__'+@Tag+N'_CLUB_A__',N'__'+@Tag+N'_CLUB_B__');
DELETE ha FROM dbo.HallAllocations ha JOIN dbo.Events e ON e.EventID=ha.EventID
WHERE e.Title IN (N'__'+@Tag+N'_EVENT_1__',N'__'+@Tag+N'_EVENT_2__');
DELETE FROM dbo.Events WHERE Title IN (N'__'+@Tag+N'_EVENT_1__',N'__'+@Tag+N'_EVENT_2__');
DELETE cm FROM dbo.ClubMemberships cm JOIN dbo.Clubs c ON c.ClubID=cm.ClubID
WHERE c.ClubName IN (N'__'+@Tag+N'_CLUB_A__',N'__'+@Tag+N'_CLUB_B__');
DELETE ur FROM dbo.UserRoles ur JOIN dbo.Users u ON u.UserID=ur.UserID WHERE u.Email IN
(@Tag+N'_coord@example.invalid',@Tag+N'_finance@example.invalid',@Tag+N'_rep@example.invalid',@Tag+N'_outsider@example.invalid');
DELETE FROM dbo.Clubs WHERE ClubName IN (N'__'+@Tag+N'_CLUB_A__',N'__'+@Tag+N'_CLUB_B__');
DELETE FROM dbo.Users WHERE Email IN
(@Tag+N'_coord@example.invalid',@Tag+N'_finance@example.invalid',@Tag+N'_rep@example.invalid',@Tag+N'_outsider@example.invalid');
IF EXISTS(SELECT 1 FROM dbo.Users WHERE Email IN
    (@Tag+N'_coord@example.invalid',@Tag+N'_finance@example.invalid',@Tag+N'_rep@example.invalid',@Tag+N'_outsider@example.invalid'))
   OR EXISTS(SELECT 1 FROM dbo.Clubs WHERE ClubName IN (N'__'+@Tag+N'_CLUB_A__',N'__'+@Tag+N'_CLUB_B__'))
    THROW 52202,N'Tagged finance test fixtures could not be fully cleaned.',1;
COMMIT TRANSACTION;
PRINT N'PASS: all tagged temporary finance test rows removed.';
GO

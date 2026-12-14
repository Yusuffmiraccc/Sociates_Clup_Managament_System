/* Creates uniquely tagged, disposable Stage 06 test records. Run cleanup after tests. */
IF DB_NAME() <> N'Societas_A06_Test'
    THROW 52109, N'A06 fixture setup is restricted to Societas_A06_Test.', 1;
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
IF EXISTS (SELECT 1 FROM dbo.Clubs WHERE ClubName IN (N'__CODEX_A06_20261125_CLUB_A__',N'__CODEX_A06_20261125_CLUB_B__'))
   OR EXISTS (SELECT 1 FROM dbo.Users WHERE Email IN
      (N'CODEX_A06_20261125_coord@example.invalid',N'CODEX_A06_20261125_finance@example.invalid',
       N'CODEX_A06_20261125_rep@example.invalid',N'CODEX_A06_20261125_outsider@example.invalid'))
    THROW 52100, N'A06 test fixture already exists; inspect and clean it before rerunning.', 1;
IF NOT EXISTS(SELECT 1 FROM dbo.Roles WHERE RoleName=N'Student Affairs Coordinator')
   OR NOT EXISTS(SELECT 1 FROM dbo.Roles WHERE RoleName=N'Financial Officer')
   OR NOT EXISTS(SELECT 1 FROM dbo.Roles WHERE RoleName=N'Club Representative')
    THROW 52001, N'Required Societas finance roles are missing.', 1;
BEGIN TRANSACTION;
GO
INSERT dbo.Users(FullName,Email,PasswordHash,IsActive) VALUES
 (N'A06 disposable coordinator',N'CODEX_A06_20261125_coord@example.invalid',N'scrypt:32768:8:1$7lLTGx6AID6foRW8$e8ff28b9ceeb787c6db49cf171773af5caae2a10f993efd89d041bd2d3ae2e658aff8f5fda0191a33bd6ebe8a732bffcc9e076e8b57006c1135284f55962c982',1),
 (N'A06 disposable finance user',N'CODEX_A06_20261125_finance@example.invalid',N'scrypt:32768:8:1$7lLTGx6AID6foRW8$e8ff28b9ceeb787c6db49cf171773af5caae2a10f993efd89d041bd2d3ae2e658aff8f5fda0191a33bd6ebe8a732bffcc9e076e8b57006c1135284f55962c982',1),
 (N'A06 disposable representative',N'CODEX_A06_20261125_rep@example.invalid',N'scrypt:32768:8:1$7lLTGx6AID6foRW8$e8ff28b9ceeb787c6db49cf171773af5caae2a10f993efd89d041bd2d3ae2e658aff8f5fda0191a33bd6ebe8a732bffcc9e076e8b57006c1135284f55962c982',1),
 (N'A06 disposable outsider',N'CODEX_A06_20261125_outsider@example.invalid',N'scrypt:32768:8:1$7lLTGx6AID6foRW8$e8ff28b9ceeb787c6db49cf171773af5caae2a10f993efd89d041bd2d3ae2e658aff8f5fda0191a33bd6ebe8a732bffcc9e076e8b57006c1135284f55962c982',1);
GO
INSERT dbo.UserRoles(UserID,RoleID)
SELECT u.UserID,r.RoleID FROM dbo.Users u CROSS JOIN dbo.Roles r
WHERE (u.Email=N'CODEX_A06_20261125_coord@example.invalid' AND r.RoleName=N'Student Affairs Coordinator')
   OR (u.Email=N'CODEX_A06_20261125_finance@example.invalid' AND r.RoleName=N'Financial Officer')
   OR (u.Email=N'CODEX_A06_20261125_rep@example.invalid' AND r.RoleName=N'Club Representative');
IF @@ROWCOUNT<>3 THROW 52101, N'Expected Societas roles were not linked to the test users.', 1;
GO
INSERT dbo.Clubs(ClubName,Description,IsActive,FoundedDate,AdvisorName) VALUES
 (N'__CODEX_A06_20261125_CLUB_A__',N'Temporary Stage 06 test fixture',1,'2026-01-01',N'A06 Test'),
 (N'__CODEX_A06_20261125_CLUB_B__',N'Temporary Stage 06 test fixture',1,'2026-01-01',N'A06 Test');
GO
INSERT dbo.ClubMemberships(ClubID,UserID,MembershipType,IsActive)
SELECT c.ClubID,u.UserID,N'Representative',1
FROM dbo.Clubs c CROSS JOIN dbo.Users u
WHERE c.ClubName=N'__CODEX_A06_20261125_CLUB_A__'
  AND u.Email=N'CODEX_A06_20261125_rep@example.invalid';
IF @@ROWCOUNT<>1 THROW 52102, N'Test club representative membership was not created.', 1;
GO
INSERT dbo.Events(ClubID,EventTypeID,CreatedByUserID,Title,Description,StartDateTime,EndDateTime,ExpectedParticipants,Status)
SELECT c.ClubID,(SELECT MIN(EventTypeID) FROM dbo.EventTypes),u.UserID,
       N'__CODEX_A06_20261125_EVENT_1__',N'A06 disposable event',
       '2099-01-01T10:00:00','2099-01-01T11:00:00',5,N'Submitted'
FROM dbo.Clubs c CROSS JOIN dbo.Users u
WHERE c.ClubName=N'__CODEX_A06_20261125_CLUB_A__'
  AND u.Email=N'CODEX_A06_20261125_coord@example.invalid';
INSERT dbo.Events(ClubID,EventTypeID,CreatedByUserID,Title,Description,StartDateTime,EndDateTime,ExpectedParticipants,Status)
SELECT c.ClubID,(SELECT MIN(EventTypeID) FROM dbo.EventTypes),u.UserID,
       N'__CODEX_A06_20261125_EVENT_2__',N'A06 disposable concurrency event',
       '2099-01-02T10:00:00','2099-01-02T11:00:00',5,N'Submitted'
FROM dbo.Clubs c CROSS JOIN dbo.Users u
WHERE c.ClubName=N'__CODEX_A06_20261125_CLUB_A__'
  AND u.Email=N'CODEX_A06_20261125_coord@example.invalid';
IF @@ROWCOUNT<>1 THROW 52103, N'Concurrency test event was not created.', 1;
GO
DECLARE @FixtureHallID INT=(SELECT MIN(HallID) FROM dbo.Halls WHERE IsActive=1);
DECLARE @CoordinatorID INT=(SELECT UserID FROM dbo.Users WHERE Email=N'CODEX_A06_20261125_coord@example.invalid');
DECLARE @Event1ID INT=(SELECT EventID FROM dbo.Events WHERE Title=N'__CODEX_A06_20261125_EVENT_1__');
DECLARE @Event2ID INT=(SELECT EventID FROM dbo.Events WHERE Title=N'__CODEX_A06_20261125_EVENT_2__');
IF @FixtureHallID IS NULL OR @CoordinatorID IS NULL OR @Event1ID IS NULL OR @Event2ID IS NULL
    THROW 52104,N'A06 event approval prerequisites are missing.',1;
EXEC dbo.sp_AllocateHall @Event1ID,@FixtureHallID;
EXEC dbo.sp_AllocateHall @Event2ID,@FixtureHallID;
EXEC dbo.sp_ReviewEvent @Event1ID,@CoordinatorID,N'Approved',NULL;
EXEC dbo.sp_ReviewEvent @Event2ID,@CoordinatorID,N'Approved',NULL;
GO
COMMIT TRANSACTION;
PRINT N'PASS: disposable Stage 06 actors, clubs, membership and events created.';
GO

/* Live A08 SQL acceptance checks. Creates unique disposable fixtures and cleans only its tag. */
USE Societas;
GO
SET NOCOUNT ON;
SET XACT_ABORT OFF;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
DECLARE @Tag NVARCHAR(70)=N'__CODEX_A08_'+CONVERT(NVARCHAR(36),NEWID())+N'__';
DECLARE @TitleOK NVARCHAR(160),@TitleForbidden NVARCHAR(160),@TitleWrongEvent NVARCHAR(160);
DECLARE @EmailA NVARCHAR(120),@EmailB NVARCHAR(120),@EmailC NVARCHAR(120);
DECLARE @ClubAName NVARCHAR(150),@ClubBName NVARCHAR(150),@ClubCName NVARCHAR(150);
SELECT @TitleOK=@Tag+N'OK',@TitleForbidden=@Tag+N'FORBIDDEN',@TitleWrongEvent=@Tag+N'WRONG_EVENT',
 @EmailA=@Tag+N'A@example.invalid',@EmailB=@Tag+N'B@example.invalid',@EmailC=@Tag+N'C@example.invalid',
 @ClubAName=@Tag+N'CLUB_A',@ClubBName=@Tag+N'CLUB_B',@ClubCName=@Tag+N'CLUB_C';
DECLARE @UserA INT,@UserB INT,@UserC INT,@ClubA INT,@ClubB INT,@ClubC INT,@EventA INT,@EventB INT,@Collab INT,@Task INT,@RepRole INT,@EventType INT;
IF NOT EXISTS(SELECT 1 FROM dbo.Roles WHERE RoleName=N'Club Representative') OR NOT EXISTS(SELECT 1 FROM dbo.EventTypes)
 THROW 52900,N'A08 SQL test requires the Club Representative role and an EventType.',1;
BEGIN TRY
 INSERT dbo.Users(FullName,Email,PasswordHash,IsActive) VALUES(@Tag+N'Owner',@EmailA,N'A08_TEST_ONLY_HASH',1),(@Tag+N'Invitee',@EmailB,N'A08_TEST_ONLY_HASH',1),(@Tag+N'Outsider',@EmailC,N'A08_TEST_ONLY_HASH',1);
 SELECT @UserA=UserID FROM dbo.Users WHERE Email=@EmailA;
 SELECT @UserB=UserID FROM dbo.Users WHERE Email=@EmailB;
 SELECT @UserC=UserID FROM dbo.Users WHERE Email=@EmailC;
 SELECT @RepRole=RoleID FROM dbo.Roles WHERE RoleName=N'Club Representative';
 INSERT dbo.UserRoles(UserID,RoleID) VALUES(@UserA,@RepRole),(@UserB,@RepRole),(@UserC,@RepRole);
 INSERT dbo.Clubs(ClubName,Description,IsActive,FoundedDate,AdvisorName) VALUES
  (@ClubAName,N'A08 disposable SQL fixture',1,'2026-01-01',N'A08 Test'),
  (@ClubBName,N'A08 disposable SQL fixture',1,'2026-01-01',N'A08 Test'),
  (@ClubCName,N'A08 disposable SQL fixture',1,'2026-01-01',N'A08 Test');
 SELECT @ClubA=ClubID FROM dbo.Clubs WHERE ClubName=@ClubAName;
 SELECT @ClubB=ClubID FROM dbo.Clubs WHERE ClubName=@ClubBName;
 SELECT @ClubC=ClubID FROM dbo.Clubs WHERE ClubName=@ClubCName;
 INSERT dbo.ClubMemberships(ClubID,UserID,MembershipType,IsActive) VALUES(@ClubA,@UserA,N'Representative',1),(@ClubB,@UserB,N'Representative',1),(@ClubC,@UserC,N'Representative',1);
 SELECT @EventType=MIN(EventTypeID) FROM dbo.EventTypes;
 INSERT dbo.Events(ClubID,EventTypeID,CreatedByUserID,Title,Description,StartDateTime,EndDateTime,ExpectedParticipants,Status)
  VALUES(@ClubA,@EventType,@UserA,@Tag+N'EVENT_A',@Tag,'2099-05-01T10:00:00','2099-05-01T11:00:00',5,N'Draft'),
        (@ClubB,@EventType,@UserB,@Tag+N'EVENT_B',@Tag,'2099-05-02T10:00:00','2099-05-02T11:00:00',5,N'Draft');
 SELECT @EventA=EventID FROM dbo.Events WHERE Title=@Tag+N'EVENT_A';
 SELECT @EventB=EventID FROM dbo.Events WHERE Title=@Tag+N'EVENT_B';

 /* Only procedure execution is used under the app principal; all fixture management is under this admin script. */
 EXECUTE AS USER=N'SocietasAppLogin';
 BEGIN TRY EXEC dbo.usp_Collaboration_Create @Title=@TitleOK,@Description=N'A08 SQL verification',@CreatedByClubID=@ClubA,@CreatedByUserID=@UserA,@RelatedEventID=@EventA; END TRY BEGIN CATCH REVERT; THROW; END CATCH;
 REVERT;
 SELECT @Collab=CollaborationID FROM dbo.Collaborations WHERE Title=@TitleOK;
 IF @Collab IS NULL THROW 52901,N'A08 create or event relation failed.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.CollaborationClubs WHERE CollaborationID=@Collab AND ClubID=@ClubA AND InvitationStatus=N'Accepted') THROW 52902,N'Creator club was not enrolled as accepted.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Collaborations WHERE CollaborationID=@Collab AND RelatedEventID=@EventA) THROW 52903,N'Creator-club event link was not stored.',1;

 EXECUTE AS USER=N'SocietasAppLogin';
 BEGIN TRY
  BEGIN TRY EXEC dbo.usp_Collaboration_Create @Title=@TitleForbidden,@Description=NULL,@CreatedByClubID=@ClubA,@CreatedByUserID=@UserC,@RelatedEventID=NULL; THROW 52990,N'Expected unauthorized create rejection.',1; END TRY
  BEGIN CATCH IF ERROR_NUMBER() NOT IN(52802) THROW; END CATCH;
  BEGIN TRY EXEC dbo.usp_Collaboration_Create @Title=@TitleWrongEvent,@Description=NULL,@CreatedByClubID=@ClubA,@CreatedByUserID=@UserA,@RelatedEventID=@EventB; THROW 52991,N'Expected event ownership rejection.',1; END TRY
  BEGIN CATCH IF ERROR_NUMBER() NOT IN(52803) THROW; END CATCH;
  EXEC dbo.usp_Collaboration_Invite @CollaborationID=@Collab,@ClubID=@ClubB,@ActorUserID=@UserA,@Responsibility=N'Invitee responsibility';
  BEGIN TRY EXEC dbo.usp_Collaboration_Invite @CollaborationID=@Collab,@ClubID=@ClubB,@ActorUserID=@UserA,@Responsibility=NULL; THROW 52992,N'Expected duplicate invitation rejection.',1; END TRY
  BEGIN CATCH IF ERROR_NUMBER() NOT IN(52806) THROW; END CATCH;
  BEGIN TRY EXEC dbo.usp_Collaboration_Invite @CollaborationID=@Collab,@ClubID=2147483647,@ActorUserID=@UserA,@Responsibility=NULL; THROW 52993,N'Expected invalid club rejection.',1; END TRY
  BEGIN CATCH IF ERROR_NUMBER() NOT IN(52805) THROW; END CATCH;
  BEGIN TRY EXEC dbo.usp_Collaboration_Respond @CollaborationID=@Collab,@ClubID=@ClubB,@ActorUserID=@UserC,@Decision=N'Accepted',@ResponseNote=NULL; THROW 52994,N'Expected non-member response rejection.',1; END TRY
  BEGIN CATCH IF ERROR_NUMBER() NOT IN(52808) THROW; END CATCH;
  EXEC dbo.usp_Collaboration_Respond @CollaborationID=@Collab,@ClubID=@ClubB,@ActorUserID=@UserB,@Decision=N'Accepted',@ResponseNote=N'Accepted by representative';
  EXEC dbo.usp_Collaboration_Invite @CollaborationID=@Collab,@ClubID=@ClubC,@ActorUserID=@UserA,@Responsibility=N'Reject test';
  EXEC dbo.usp_Collaboration_Respond @CollaborationID=@Collab,@ClubID=@ClubC,@ActorUserID=@UserC,@Decision=N'Rejected',@ResponseNote=N'Rejected by representative';
  BEGIN TRY EXEC dbo.usp_Collaboration_Respond @CollaborationID=@Collab,@ClubID=@ClubC,@ActorUserID=@UserC,@Decision=N'Accepted',@ResponseNote=NULL; THROW 52995,N'Expected single-response rejection.',1; END TRY
  BEGIN CATCH IF ERROR_NUMBER() NOT IN(52809) THROW; END CATCH;
  BEGIN TRY EXEC dbo.usp_Collaboration_Task_Create @CollaborationID=@Collab,@AssignedClubID=@ClubC,@Title=N'Invalid assignment',@Description=NULL,@DueDate=NULL,@ActorUserID=@UserA; THROW 52996,N'Expected unaccepted-club assignment rejection.',1; END TRY
  BEGIN CATCH IF ERROR_NUMBER() NOT IN(52820) THROW; END CATCH;
  EXEC dbo.usp_Collaboration_Task_Create @CollaborationID=@Collab,@AssignedClubID=@ClubB,@Title=N'Accepted club task',@Description=NULL,@DueDate='2099-06-01',@ActorUserID=@UserA;
  REVERT;
 END TRY BEGIN CATCH REVERT; THROW; END CATCH;
 SELECT @Task=CollaborationTaskID FROM dbo.CollaborationTasks WHERE CollaborationID=@Collab AND Title=N'Accepted club task';
 IF @Task IS NULL THROW 52904,N'Task for accepted club was not created.',1;

 EXECUTE AS USER=N'SocietasAppLogin';
 BEGIN TRY
  BEGIN TRY EXEC dbo.usp_Collaboration_Task_Update @CollaborationTaskID=@Task,@Status=N'Bogus',@ActorUserID=@UserB; THROW 52997,N'Expected invalid task state rejection.',1; END TRY
  BEGIN CATCH IF ERROR_NUMBER() NOT IN(52812) THROW; END CATCH;
  BEGIN TRY EXEC dbo.usp_Collaboration_Task_Update @CollaborationTaskID=@Task,@Status=N'InProgress',@ActorUserID=@UserC; THROW 52998,N'Expected unauthorized task update rejection.',1; END TRY
  BEGIN CATCH IF ERROR_NUMBER() NOT IN(52811) THROW; END CATCH;
  EXEC dbo.usp_Collaboration_Task_Update @CollaborationTaskID=@Task,@Status=N'InProgress',@ActorUserID=@UserB;
  EXEC dbo.usp_Collaboration_Task_Update @CollaborationTaskID=@Task,@Status=N'Completed',@ActorUserID=@UserB;
  BEGIN TRY EXEC dbo.usp_Collaboration_SetStatus @CollaborationID=@Collab,@Status=N'Completed',@ActorUserID=@UserB; THROW 52999,N'Expected non-owner close rejection.',1; END TRY
  BEGIN CATCH IF ERROR_NUMBER() NOT IN(52823) THROW; END CATCH;
  EXEC dbo.usp_Collaboration_SetStatus @CollaborationID=@Collab,@Status=N'Completed',@ActorUserID=@UserA;
  BEGIN TRY EXEC dbo.usp_Collaboration_Invite @CollaborationID=@Collab,@ClubID=@ClubC,@ActorUserID=@UserA,@Responsibility=NULL; THROW 52989,N'Expected closed collaboration rejection.',1; END TRY
  BEGIN CATCH IF ERROR_NUMBER() NOT IN(52804,52825) THROW; END CATCH;
 END TRY BEGIN CATCH REVERT; THROW; END CATCH;
 REVERT;
 BEGIN TRY INSERT dbo.CollaborationTasks(CollaborationID,AssignedClubID,Title,CreatedByUserID) VALUES(@Collab,@ClubC,N'Direct unaccepted assignment',@UserA); THROW 52988,N'Expected DB trigger to reject unaccepted assignment.',1; END TRY
 BEGIN CATCH IF ERROR_NUMBER() NOT IN(52820) THROW; END CATCH;
 BEGIN TRY INSERT dbo.CollaborationClubs(CollaborationID,ClubID,InvitationStatus,InvitedByUserID) VALUES(2147483647,@ClubA,N'Accepted',@UserA); THROW 52987,N'Expected foreign key enforcement.',1; END TRY
 BEGIN CATCH IF ERROR_NUMBER() NOT IN(547) THROW; END CATCH;

 EXECUTE AS USER=N'SocietasAppLogin';
 IF HAS_PERMS_BY_NAME(N'dbo.usp_Collaboration_Create',N'OBJECT',N'EXECUTE')<>1 OR HAS_PERMS_BY_NAME(N'dbo.Collaborations',N'OBJECT',N'SELECT')<>0 OR HAS_PERMS_BY_NAME(N'dbo.CollaborationTasks',N'OBJECT',N'INSERT')<>0
 BEGIN REVERT; THROW 52905,N'App principal A08 permissions do not match least-privilege policy.',1; END;
 REVERT;
 PRINT N'PASS A08-SQL-01: create, ownership, invitations, accepted/rejected response, duplicate prevention, event relation, FK, trigger and procedure task assignment enforcement, state transitions, closure, and app least privilege.';
 PRINT N'A08 fixture tag for cleanup: '+@Tag;
END TRY
BEGIN CATCH
 DECLARE @ErrorNumber INT=ERROR_NUMBER(),@ErrorMessage NVARCHAR(2048)=ERROR_MESSAGE();
 BEGIN TRY
  REVERT;
 END TRY BEGIN CATCH END CATCH;
 DELETE t FROM dbo.CollaborationTasks t JOIN dbo.Collaborations c ON c.CollaborationID=t.CollaborationID WHERE LEFT(c.Title,LEN(@Tag))=@Tag;
 DELETE cc FROM dbo.CollaborationClubs cc JOIN dbo.Collaborations c ON c.CollaborationID=cc.CollaborationID WHERE LEFT(c.Title,LEN(@Tag))=@Tag;
 DELETE dbo.Collaborations WHERE LEFT(Title,LEN(@Tag))=@Tag;
 DELETE dbo.Events WHERE LEFT(Title,LEN(@Tag))=@Tag;
 DELETE dbo.ClubMemberships WHERE ClubID IN(SELECT ClubID FROM dbo.Clubs WHERE LEFT(ClubName,LEN(@Tag))=@Tag);
 DELETE ur FROM dbo.UserRoles ur JOIN dbo.Users u ON u.UserID=ur.UserID WHERE LEFT(u.Email,LEN(@Tag))=@Tag;
 DELETE dbo.Clubs WHERE LEFT(ClubName,LEN(@Tag))=@Tag;
 DELETE dbo.Users WHERE LEFT(Email,LEN(@Tag))=@Tag;
 PRINT N'FAIL A08-SQL-01: fixture cleanup attempted for unique tag '+@Tag;
 RAISERROR(N'A08 SQL fixture test failed (error %d): %s',16,1,@ErrorNumber,@ErrorMessage);
 RETURN;
END CATCH;

/* Successful path cleanup: exact collision-resistant email, club and collaboration tag only. */
DELETE t FROM dbo.CollaborationTasks t JOIN dbo.Collaborations c ON c.CollaborationID=t.CollaborationID WHERE LEFT(c.Title,LEN(@Tag))=@Tag;
DELETE cc FROM dbo.CollaborationClubs cc JOIN dbo.Collaborations c ON c.CollaborationID=cc.CollaborationID WHERE LEFT(c.Title,LEN(@Tag))=@Tag;
DELETE dbo.Collaborations WHERE LEFT(Title,LEN(@Tag))=@Tag;
DELETE dbo.Events WHERE LEFT(Title,LEN(@Tag))=@Tag;
DELETE dbo.ClubMemberships WHERE ClubID IN(SELECT ClubID FROM dbo.Clubs WHERE LEFT(ClubName,LEN(@Tag))=@Tag);
DELETE ur FROM dbo.UserRoles ur JOIN dbo.Users u ON u.UserID=ur.UserID WHERE LEFT(u.Email,LEN(@Tag))=@Tag;
DELETE dbo.Clubs WHERE LEFT(ClubName,LEN(@Tag))=@Tag;
DELETE dbo.Users WHERE LEFT(Email,LEN(@Tag))=@Tag;
GO

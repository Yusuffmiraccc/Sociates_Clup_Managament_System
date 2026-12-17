/* Controlled template for a dedicated Windows service identity on shared SQL Server.
   Replace the login name only after the DBA creates and reviews that server login.
   Do not run as the LocalDB developer/sysadmin identity. This grants no table DML.
   LocalDB development login provisioning is handled separately. */
USE Societas;
GO
SET XACT_ABORT ON;
DECLARE @LoginName sysname = N'DOMAIN\SocietasFinanceApp';
IF @LoginName = N'DOMAIN\SocietasFinanceApp'
    THROW 52300, N'Replace @LoginName with the approved application Windows login first.', 1;
IF SUSER_SID(@LoginName) IS NULL
    THROW 52301, N'The approved server login does not exist.', 1;
IF IS_SRVROLEMEMBER(N'sysadmin', @LoginName) = 1
    THROW 52302, N'The application login must not be a sysadmin.', 1;
DECLARE @sql nvarchar(max) = N'CREATE USER ' + QUOTENAME(@LoginName) + N' FOR LOGIN ' + QUOTENAME(@LoginName) + N';';
IF DATABASE_PRINCIPAL_ID(@LoginName) IS NULL EXEC sys.sp_executesql @sql;
IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL
    CREATE ROLE SocietasAppRole AUTHORIZATION dbo;
SET @sql = N'ALTER ROLE SocietasAppRole ADD MEMBER ' + QUOTENAME(@LoginName) + N';';
IF NOT EXISTS (SELECT 1 FROM sys.database_role_members drm
               JOIN sys.database_principals r ON r.principal_id=drm.role_principal_id
               JOIN sys.database_principals m ON m.principal_id=drm.member_principal_id
               WHERE r.name=N'SocietasAppRole' AND m.name=@LoginName)
    EXEC sys.sp_executesql @sql;
GRANT SELECT (UserID, FullName, Email, PasswordHash, IsActive) ON dbo.Users TO SocietasAppRole;
GRANT SELECT (EventParticipantID, EventID, UserID, Status, CreatedAt, UpdatedAt) ON dbo.EventParticipants TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_EventParticipant_Register TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_EventParticipant_SetStatus TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_ClubBudget_ClubList TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_ClubBudget_List TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_ClubBudget_Save TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_ExpenseRequest_List TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_ExpenseRequest_EventList TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_ExpenseRequest_Create TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_ExpenseRequest_Submit TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_ExpenseRequest_Decide TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Payment_List TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Payment_Create TO SocietasAppRole;
GO

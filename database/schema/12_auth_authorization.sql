/* A13 role lookup. Existing Roles/UserRoles are authoritative; no role data is copied
   into new tables or trusted from client input. Requires the A10 signed SQL context. */
USE Societas_Import;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
IF OBJECT_ID(N'dbo.Users',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Roles',N'U') IS NULL
 OR OBJECT_ID(N'dbo.UserRoles',N'U') IS NULL
 OR OBJECT_ID(N'dbo.usp_Audit_ResolveContext',N'P') IS NULL
 OR DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL
 THROW 55100,N'A13 role lookup requires the existing user/role tables, A10 signing context, and app role.',1;
GO
CREATE OR ALTER PROCEDURE dbo.usp_Auth_CurrentRoles
WITH EXECUTE AS OWNER
AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @ActorKind varchar(12),@ActorUserID int,@ActorPrincipal sysname,@CorrelationID uniqueidentifier;
 EXEC dbo.usp_Audit_ResolveContext @ActorKind OUTPUT,@ActorUserID OUTPUT,@ActorPrincipal OUTPUT,@CorrelationID OUTPUT;
 IF @ActorKind<>'USER' OR @ActorUserID IS NULL
  THROW 55101,N'Rol bilgisi için imzalı kullanıcı oturumu gereklidir.',1;
 SELECT DISTINCT r.RoleName
 FROM dbo.Users u
 JOIN dbo.UserRoles ur ON ur.UserID=u.UserID
 JOIN dbo.Roles r ON r.RoleID=ur.RoleID
 WHERE u.UserID=@ActorUserID AND u.IsActive=1
 ORDER BY r.RoleName;
END;
GO

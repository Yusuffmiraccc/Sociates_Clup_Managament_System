/* Least-privilege A13 role lookup grant. The proc binds its result to signed actor context. */
USE Societas;
GO
IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL
 OR OBJECT_ID(N'dbo.usp_Auth_CurrentRoles',N'P') IS NULL
 THROW 55110,N'Apply A13 role lookup and provision SocietasAppRole first.',1;
GO
GRANT EXECUTE ON dbo.usp_Auth_CurrentRoles TO SocietasAppRole;
GO

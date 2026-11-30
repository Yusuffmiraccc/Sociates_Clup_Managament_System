/* A09 runtime grants: stored procedures only; no direct access to A09 tables. */
USE Societas;
GO
IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL THROW 52990,N'SocietasAppRole bulunamadı.',1;
GO
GRANT EXECUTE ON dbo.usp_A09_List TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_A09_CreateDocument TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_A09_DocumentDownload TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_A09_DocumentUpdate TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_A09_CreateDecision TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_A09_DecisionUpdate TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_A09_CreateTask TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_A09_UpdateTask TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_A09_CreateHandover TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_A09_HandoverLink TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_A09_HandoverTransition TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_A09_HandoverConfirm TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_A09_HandoverDetail TO SocietasAppRole;
GO

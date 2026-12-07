/* A11 reports are exposed only through actor-aware procedures, never direct view SELECT. */
USE Societas;
GO
IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL
 THROW 52190,N'SocietasAppRole must exist before A11 report permissions.',1;
IF OBJECT_ID(N'dbo.vw_ReportHallUsage',N'V') IS NULL
 OR OBJECT_ID(N'dbo.vw_ReportClubEvents',N'V') IS NULL
 OR OBJECT_ID(N'dbo.vw_ReportBudgetExpenses',N'V') IS NULL
 OR OBJECT_ID(N'dbo.vw_ReportEquipmentUsage',N'V') IS NULL
 THROW 52191,N'A11 reporting views must be installed before permissions.',1;
GO
GRANT EXECUTE ON dbo.usp_Report_HallUsage TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Report_ClubEvents TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Report_BudgetExpenses TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Report_EquipmentUsage TO SocietasAppRole;
GO

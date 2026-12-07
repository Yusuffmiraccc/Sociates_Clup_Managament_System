/* Read-only A11 metadata/permission smoke checks. Run only on the disposable
   acceptance database after schema/11_reporting.sql and security/11...sql. */
:ON ERROR EXIT
IF DB_NAME() <> N'Societas_A11_Test'
    THROW 52179,N'A11 acceptance script only runs in Societas_A11_Test.',1;
GO
SET NOCOUNT ON;

IF OBJECT_ID(N'dbo.vw_ReportHallUsage',N'V') IS NULL
 OR OBJECT_ID(N'dbo.vw_ReportClubEvents',N'V') IS NULL
 OR OBJECT_ID(N'dbo.vw_ReportBudgetExpenses',N'V') IS NULL
 OR OBJECT_ID(N'dbo.vw_ReportEquipmentUsage',N'V') IS NULL
 THROW 52180,N'A11 metadata check failed: one or more reporting views are missing.',1;

IF OBJECT_ID(N'dbo.usp_Report_HallUsage',N'P') IS NULL
 OR OBJECT_ID(N'dbo.usp_Report_ClubEvents',N'P') IS NULL
 OR OBJECT_ID(N'dbo.usp_Report_BudgetExpenses',N'P') IS NULL
 OR OBJECT_ID(N'dbo.usp_Report_EquipmentUsage',N'P') IS NULL
 OR OBJECT_ID(N'dbo.usp_Report_AssertActor',N'P') IS NULL
 THROW 52181,N'A11 metadata check failed: one or more report procedures are missing.',1;

IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL
 THROW 52182,N'A11 metadata check failed: SocietasAppRole is missing.',1;

IF (SELECT COUNT(*) FROM sys.database_permissions p
    JOIN sys.database_principals grantee ON grantee.principal_id=p.grantee_principal_id
    JOIN sys.objects o ON o.object_id=p.major_id
    WHERE grantee.name=N'SocietasAppRole' AND p.permission_name=N'EXECUTE' AND p.state IN('G','W')
      AND o.name IN(N'usp_Report_HallUsage',N'usp_Report_ClubEvents',N'usp_Report_BudgetExpenses',N'usp_Report_EquipmentUsage'))<>4
 THROW 52183,N'A11 metadata check failed: expected EXECUTE grants are missing.',1;

IF EXISTS(SELECT 1 FROM sys.database_permissions p
    JOIN sys.database_principals grantee ON grantee.principal_id=p.grantee_principal_id
    JOIN sys.objects o ON o.object_id=p.major_id
    WHERE grantee.name=N'SocietasAppRole' AND p.permission_name=N'SELECT'
      AND o.name IN(N'vw_ReportHallUsage',N'vw_ReportClubEvents',N'vw_ReportBudgetExpenses',N'vw_ReportEquipmentUsage'))
 THROW 52184,N'A11 metadata check failed: app role has direct SELECT on a report view.',1;
GO

/* Compile/bind each view without reading business rows. */
EXEC sys.sp_executesql N'SELECT TOP (0) HallAllocationID,HallName,EventID,ScheduledUsageMinutes FROM dbo.vw_ReportHallUsage;';
EXEC sys.sp_executesql N'SELECT TOP (0) ClubID,ClubName,EventID,RegistrationCount,AttendedCount FROM dbo.vw_ReportClubEvents;';
EXEC sys.sp_executesql N'SELECT TOP (0) ClubID,AcademicYear,HasBudget,ApprovedExpenseAmount,PaidAmount,AvailableBudget FROM dbo.vw_ReportBudgetExpenses;';
EXEC sys.sp_executesql N'SELECT TOP (0) EquipmentID,InventoryQuantity,ActiveAllocatedQuantity,CancelledAllocationQuantity FROM dbo.vw_ReportEquipmentUsage;';
GO
SELECT N'PASS' AS Result,N'A11 views, procedures, and role grants exist; view bindings compile.' AS Detail;
SELECT name,type_desc FROM sys.objects WHERE name LIKE N'vw_Report%' OR name LIKE N'usp_Report_%' ORDER BY type_desc,name;
GO

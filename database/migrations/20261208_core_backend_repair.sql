/* SQLCMD entry point. Set MigrationRoot to the copied database directory.
   Apply only after taking and verifying a fresh Societas backup. */
USE Societas;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @DryRun bit=TRY_CONVERT(bit,'$(DryRun)');
IF @DryRun IS NULL THROW 52827,N'DryRun must be 0 or 1.',1;
IF DB_NAME()<>N'Societas'
    THROW 52820,N'Core backend repair stopped outside Societas.',1;
IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL
 OR DATABASE_PRINCIPAL_ID(N'SocietasAppLogin') IS NULL
    THROW 52821,N'Core backend repair requires the existing restricted application principal and role.',1;
BEGIN TRANSACTION;
GO

PRINT N'Applying legacy core column alignment';
:r $(MigrationRoot)/migrations/20261208_legacy_core_column_alignment.sql
PRINT N'Applying tracked A03 core schema';
:r $(MigrationRoot)/schema/03_core_management.sql
PRINT N'Restoring current A07 core procedures';
:r $(MigrationRoot)/migrations/20261208_restore_a07_core_procedures.sql
PRINT N'Applying A03 application permissions';
:r $(MigrationRoot)/security/03_core_management_app_permissions.sql
PRINT N'Applying A11 reporting schema';
:r $(MigrationRoot)/schema/11_reporting.sql
PRINT N'Applying A11 reporting permissions';
:r $(MigrationRoot)/security/11_reporting_app_permissions.sql

GO
DECLARE @Required TABLE(ObjectName sysname NOT NULL PRIMARY KEY);
INSERT @Required(ObjectName) VALUES
 (N'usp_Club_List'),(N'usp_Club_Save'),(N'usp_Club_Users'),(N'usp_Club_UserCandidates'),
 (N'usp_ClubMembership_Save'),(N'usp_EventType_List'),(N'usp_EventType_Save'),
 (N'usp_Event_List'),(N'usp_Event_SaveDraft'),(N'usp_Event_Submit'),(N'usp_Event_Cancel'),
 (N'sp_ReviewEvent'),(N'usp_Hall_List'),(N'usp_Hall_Save'),(N'usp_Equipment_List'),
 (N'usp_Equipment_Save'),(N'sp_AllocateHall'),(N'usp_Resource_AllocateHall'),
 (N'usp_HallAllocation_List'),(N'usp_HallAllocation_Release'),
 (N'usp_EquipmentAllocation_Save'),(N'usp_EquipmentAllocation_Release'),
 (N'usp_Report_AssertActor'),(N'usp_Report_HallUsage'),(N'usp_Report_ClubEvents'),
 (N'usp_Report_BudgetExpenses'),(N'usp_Report_EquipmentUsage');
IF EXISTS(SELECT 1 FROM @Required r WHERE OBJECT_ID(N'dbo.'+r.ObjectName,N'P') IS NULL)
    THROW 52822,N'Core backend repair validation found a missing required procedure; transaction will roll back.',1;
IF EXISTS
   (SELECT 1 FROM @Required r
    JOIN sys.objects o ON o.object_id=OBJECT_ID(N'dbo.'+r.ObjectName,N'P')
    WHERE r.ObjectName NOT IN(N'usp_Report_AssertActor')
      AND NOT EXISTS
      (SELECT 1 FROM sys.database_permissions p
       WHERE p.class=1 AND p.major_id=o.object_id
         AND p.grantee_principal_id=DATABASE_PRINCIPAL_ID(N'SocietasAppRole')
         AND p.permission_name=N'EXECUTE' AND p.state_desc=N'GRANT'))
    THROW 52823,N'Core backend repair validation found a missing least-privilege EXECUTE grant; transaction will roll back.',1;
IF COL_LENGTH(N'dbo.EventTypes',N'EventTypeName') IS NULL OR COL_LENGTH(N'dbo.Equipment',N'Quantity') IS NULL
    THROW 52824,N'Core backend repair validation found incompatible core columns; transaction will roll back.',1;
IF (SELECT COUNT(*) FROM sys.triggers WHERE parent_class=1 AND name LIKE N'%A07%' AND is_disabled=0)<>4
    THROW 52825,N'Core backend repair did not preserve all four enabled A07 triggers; transaction will roll back.',1;
IF OBJECT_ID(N'dbo.usp_Collaboration_List',N'P') IS NULL
 OR OBJECT_ID(N'dbo.usp_A09_List',N'P') IS NULL
 OR OBJECT_ID(N'dbo.usp_Audit_Record',N'P') IS NULL
 OR OBJECT_ID(N'dbo.usp_Audit_ResolveContext',N'P') IS NULL
 OR NOT EXISTS(SELECT 1 FROM dbo.AuditSigningKeys)
    THROW 52826,N'Core backend repair validation found an A08/A09/A10 dependency missing; transaction will roll back.',1;
DECLARE @DryRun bit=TRY_CONVERT(bit,'$(DryRun)');
IF @DryRun IS NULL THROW 52827,N'DryRun must be 0 or 1.',1;
IF @DryRun=1
BEGIN
    ROLLBACK TRANSACTION;
    SELECT DB_NAME() AS database_name,@@SERVERNAME AS instance_name,N'dry run passed and rolled back' AS repair_status;
END
ELSE
BEGIN
    COMMIT TRANSACTION;
    SELECT DB_NAME() AS database_name,@@SERVERNAME AS instance_name,N'core backend repair committed' AS repair_status;
END;
GO

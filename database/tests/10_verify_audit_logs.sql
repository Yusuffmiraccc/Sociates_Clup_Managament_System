/* Read-only A10 install, schema, append-only grants, triggers and key readiness. */
USE Societas;
GO
SET NOCOUNT ON;
IF OBJECT_ID(N'dbo.AuditLogs',N'U') IS NULL THROW 55060,N'AuditLogs table is missing.',1;
IF OBJECT_ID(N'dbo.AuditSigningKeys',N'U') IS NULL THROW 55061,N'Audit signing key store is missing.',1;
IF OBJECT_ID(N'dbo.usp_Audit_Record',N'P') IS NULL OR OBJECT_ID(N'dbo.usp_Audit_List',N'P') IS NULL
 OR OBJECT_ID(N'dbo.usp_Audit_ResolveContext',N'P') IS NULL OR OBJECT_ID(N'dbo.fn_AuditHmacSha256',N'FN') IS NULL
 THROW 55062,N'A10 controlled audit objects are missing.',1;
IF NOT EXISTS(SELECT 1 FROM dbo.AuditSigningKeys WHERE KeyID=1 AND DATALENGTH(SigningKey)=32)
 THROW 55063,N'Audit signing key has not been provisioned.',1;
IF DATABASE_PRINCIPAL_ID(N'SocietasAuditReader') IS NULL THROW 55064,N'Audit reader role is missing.',1;
IF EXISTS(SELECT 1 FROM sys.database_permissions p JOIN sys.objects o ON o.object_id=p.major_id
 WHERE p.grantee_principal_id=DATABASE_PRINCIPAL_ID(N'SocietasAppRole') AND p.state IN('G','W')
 AND p.permission_name IN(N'SELECT',N'INSERT',N'UPDATE',N'DELETE') AND o.name IN(N'AuditLogs',N'AuditSigningKeys'))
 THROW 55065,N'Runtime role has a direct grant on audit storage.',1;
IF NOT EXISTS(SELECT 1 FROM sys.database_permissions p JOIN sys.objects o ON o.object_id=p.major_id
 WHERE p.grantee_principal_id=DATABASE_PRINCIPAL_ID(N'SocietasAppRole') AND p.permission_name=N'EXECUTE'
 AND p.state IN('G','W') AND o.name=N'usp_Audit_Record')
 THROW 55066,N'Runtime role cannot use the controlled audit writer.',1;
IF NOT EXISTS(SELECT 1 FROM sys.database_permissions p JOIN sys.objects o ON o.object_id=p.major_id
 WHERE p.grantee_principal_id=DATABASE_PRINCIPAL_ID(N'SocietasAuditReader') AND p.permission_name=N'EXECUTE'
 AND p.state IN('G','W') AND o.name=N'usp_Audit_List')
 THROW 55067,N'Audit reader procedure grant is missing.',1;
DECLARE @ExpectedTriggers int=(SELECT COUNT(*) FROM sys.triggers WHERE name LIKE N'trg_Audit_%' AND is_disabled=0);
IF @ExpectedTriggers<15 THROW 55068,N'Expected A05-A09 audit triggers were not installed.',1;
SELECT N'AuditLogs' ObjectName,COUNT_BIG(*) CurrentRows FROM dbo.AuditLogs;
SELECT N'Enabled audit triggers' CheckName,@ExpectedTriggers Actual;
SELECT s.name SchemaName,t.name TableName,tr.name TriggerName,tr.is_disabled
FROM sys.triggers tr JOIN sys.tables t ON t.object_id=tr.parent_id JOIN sys.schemas s ON s.schema_id=t.schema_id
WHERE tr.name LIKE N'trg_Audit_%' ORDER BY t.name;
PRINT N'A10 read-only verification passed.';
GO

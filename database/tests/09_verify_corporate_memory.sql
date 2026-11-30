/* Read-only A09 installation and permission metadata checks. */
USE Societas;
GO
SET NOCOUNT ON;
DECLARE @ExpectedTables int=(SELECT COUNT(*) FROM sys.tables WHERE name IN(N'ClubDocuments',N'ClubDecisions',N'ClubTasks',N'ManagementHandovers',N'HandoverDocuments',N'HandoverDecisions',N'HandoverTasks'));
DECLARE @ExpectedProcedures int=(SELECT COUNT(*) FROM sys.procedures WHERE name LIKE N'usp_A09_%');
IF @ExpectedTables<>7 THROW 52991,N'A09 tablo kurulumu eksik.',1;
IF @ExpectedProcedures<13 THROW 52992,N'A09 prosedür kurulumu eksik.',1;
IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL THROW 52993,N'SocietasAppRole bulunamadı.',1;
IF EXISTS(SELECT 1 FROM sys.database_permissions p JOIN sys.objects o ON o.object_id=p.major_id WHERE p.grantee_principal_id=DATABASE_PRINCIPAL_ID(N'SocietasAppRole') AND p.state IN('G','W') AND p.permission_name IN(N'SELECT',N'INSERT',N'UPDATE',N'DELETE') AND o.name IN(N'ClubDocuments',N'ClubDecisions',N'ClubTasks',N'ManagementHandovers',N'HandoverDocuments',N'HandoverDecisions',N'HandoverTasks')) THROW 52994,N'Runtime role A09 tablolarında doğrudan yazma/okuma iznine sahip.',1;
SELECT N'A09 tables' CheckName,@ExpectedTables Actual UNION ALL SELECT N'A09 procedures',@ExpectedProcedures;
SELECT name ProcedureName FROM sys.procedures WHERE name LIKE N'usp_A09_%' ORDER BY name;
SELECT t.name TableName,c.name ConstraintName,c.type_desc FROM sys.tables t JOIN sys.objects c ON c.parent_object_id=t.object_id AND c.type IN('F','C','PK','UQ') WHERE t.name IN(N'ClubDocuments',N'ClubDecisions',N'ClubTasks',N'ManagementHandovers',N'HandoverDocuments',N'HandoverDecisions',N'HandoverTasks') ORDER BY t.name,c.type_desc,c.name;
PRINT N'A09 metadata checks passed.';
GO

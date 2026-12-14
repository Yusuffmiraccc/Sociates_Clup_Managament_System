SET NOCOUNT ON;

USE Societas;
SELECT DB_NAME() AS DatabaseName,
       CASE
         WHEN OBJECT_ID(N'dbo.AuditSigningKeys', N'U') IS NULL THEN N'MISSING_TABLE'
         WHEN EXISTS (SELECT 1 FROM dbo.AuditSigningKeys WHERE KeyID = 1) THEN N'KEY_PRESENT'
         ELSE N'KEY_MISSING'
       END AS SigningKeyStatus;

USE Societas_Import;
SELECT DB_NAME() AS DatabaseName,
       CASE
         WHEN OBJECT_ID(N'dbo.AuditSigningKeys', N'U') IS NULL THEN N'MISSING_TABLE'
         WHEN EXISTS (SELECT 1 FROM dbo.AuditSigningKeys WHERE KeyID = 1) THEN N'KEY_PRESENT'
         ELSE N'KEY_MISSING'
       END AS SigningKeyStatus;

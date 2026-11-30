/* A10: the runtime may append only through signed-context validation; it cannot
   read, insert, alter, or delete audit rows/keys directly. */
USE Societas;
GO
IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL
 THROW 55050,N'SocietasAppRole must exist before A10 permissions are applied.',1;
IF DATABASE_PRINCIPAL_ID(N'SocietasAuditReader') IS NULL
 THROW 55051,N'Apply database/schema/10_audit_logs.sql before A10 permissions.',1;
GO
DENY SELECT,INSERT,UPDATE,DELETE ON dbo.AuditLogs TO SocietasAppRole;
DENY SELECT,INSERT,UPDATE,DELETE ON dbo.AuditSigningKeys TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Audit_Record TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Audit_List TO SocietasAuditReader;
GO

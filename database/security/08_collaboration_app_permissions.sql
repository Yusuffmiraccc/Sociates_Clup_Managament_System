/* Least-privilege A08 grants. Run after schema/08_collaborations.sql. */
USE Societas;
GO
IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL
    THROW 52901, N'SocietasAppRole must be provisioned before applying A08 permissions.', 1;
GO
GRANT EXECUTE ON dbo.usp_Collaboration_Create TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Collaboration_Invite TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Collaboration_Respond TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Collaboration_SetStatus TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Collaboration_Task_Create TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Collaboration_Task_Update TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Collaboration_List TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Collaboration_Invitations TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Collaboration_Detail TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Collaboration_Clubs TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Collaboration_Tasks TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Collaboration_ActiveClubs TO SocietasAppRole;
GO

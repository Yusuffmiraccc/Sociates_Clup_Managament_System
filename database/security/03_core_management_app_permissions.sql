/* Least-privilege A01-A04 grants. Run after schema 03 and participant schema 05. */
USE Societas;
GO
IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL
    THROW 52390,N'SocietasAppRole must exist before A01-A04 permissions.',1;
GO
GRANT EXECUTE ON dbo.usp_Club_List TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Club_Save TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Club_Users TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Club_UserCandidates TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_ClubMembership_Save TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_EventType_List TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_EventType_Save TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Event_List TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Event_SaveDraft TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Event_Submit TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Event_Cancel TO SocietasAppRole;
GRANT EXECUTE ON dbo.sp_ReviewEvent TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Hall_List TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Hall_Save TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Equipment_List TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Equipment_Save TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_Resource_AllocateHall TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_HallAllocation_List TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_EquipmentAllocation_List TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_HallAllocation_Release TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_EquipmentAllocation_Save TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_EquipmentAllocation_Release TO SocietasAppRole;
GRANT EXECUTE ON dbo.usp_EventParticipant_List TO SocietasAppRole;
GO

/* The representative-current procedure is installed in the explicitly
   configured Sociates_Import database, separate from the Societas baseline. */
USE Sociates_Import;
GO
IF DATABASE_PRINCIPAL_ID(N'SocietasAppRole') IS NULL
 OR OBJECT_ID(N'dbo.usp_Club_RepresentativeCurrent',N'P') IS NULL
    THROW 52391,N'Sociates_Import current-club procedure or app role is missing.',1;
GRANT EXECUTE ON dbo.usp_Club_RepresentativeCurrent TO SocietasAppRole;
GO

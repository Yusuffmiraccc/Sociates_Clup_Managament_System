/*
  Societas A11 reporting objects. Additive and repeatable; never drops source data.
  Run after A01-A10. Views are internal to EXECUTE-only report procedures so that
  callers cannot bypass the actor/club visibility checks by selecting a view.
*/
USE Societas_Import;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'dbo.Events',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Clubs',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Halls',N'U') IS NULL
 OR OBJECT_ID(N'dbo.HallAllocations',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Equipment',N'U') IS NULL
 OR OBJECT_ID(N'dbo.EquipmentAllocations',N'U') IS NULL
 OR OBJECT_ID(N'dbo.EventParticipants',N'U') IS NULL
 OR OBJECT_ID(N'dbo.EventTypes',N'U') IS NULL
 OR OBJECT_ID(N'dbo.ClubBudgets',N'U') IS NULL
 OR OBJECT_ID(N'dbo.ExpenseRequests',N'U') IS NULL
 OR OBJECT_ID(N'dbo.Payments',N'U') IS NULL
 OR OBJECT_ID(N'dbo.fn_ClubAvailableBudget',N'FN') IS NULL
 OR OBJECT_ID(N'dbo.usp_Audit_ResolveContext',N'P') IS NULL
 THROW 52100,N'A11 requires the existing A01-A10 reporting source objects; no reporting object was changed.',1;
GO

/* A11-R1: one row per historical hall allocation. Minutes are scheduled minutes,
   not measured physical usage; canceled allocation/event rows contribute zero. */
IF OBJECT_ID(N'dbo.vw_ReportHallUsage',N'V') IS NULL
 EXEC(N'CREATE VIEW dbo.vw_ReportHallUsage AS SELECT HallAllocationID FROM dbo.HallAllocations;');
GO
ALTER VIEW dbo.vw_ReportHallUsage AS
SELECT ha.HallAllocationID,ha.HallID,h.HallName,h.Capacity,h.Location,
       ha.AllocationStatus,ha.AllocatedAt,
       e.EventID,e.Title AS EventTitle,e.ClubID,c.ClubName,e.EventTypeID,t.EventTypeName,
       e.StartDateTime,e.EndDateTime,e.Status AS EventStatus,e.ExpectedParticipants,
       CONVERT(bigint,CASE WHEN ha.AllocationStatus=N'Active' AND e.Status IN(N'Submitted',N'Approved')
                           THEN DATEDIFF_BIG(MINUTE,e.StartDateTime,e.EndDateTime) ELSE 0 END) AS ScheduledUsageMinutes
FROM dbo.HallAllocations ha
JOIN dbo.Halls h ON h.HallID=ha.HallID
JOIN dbo.Events e ON e.EventID=ha.EventID
JOIN dbo.Clubs c ON c.ClubID=e.ClubID
JOIN dbo.EventTypes t ON t.EventTypeID=e.EventTypeID;
GO

/* A11-R2: one row per club/event, plus one NULL-event row for clubs with none.
   Aggregate participants before joining, preventing event or registration fanout. */
IF OBJECT_ID(N'dbo.vw_ReportClubEvents',N'V') IS NULL
 EXEC(N'CREATE VIEW dbo.vw_ReportClubEvents AS SELECT ClubID FROM dbo.Clubs;');
GO
ALTER VIEW dbo.vw_ReportClubEvents AS
WITH ParticipantCounts AS
(
 SELECT EventID,
        COUNT(DISTINCT CASE WHEN Status IN(N'Registered',N'Attended') THEN UserID END) AS RegistrationCount,
        COUNT(DISTINCT CASE WHEN Status=N'Attended' THEN UserID END) AS AttendedCount
 FROM dbo.EventParticipants
 GROUP BY EventID
)
SELECT c.ClubID,c.ClubName,
       e.EventID,e.Title AS EventTitle,e.EventTypeID,t.EventTypeName,
       e.StartDateTime,e.EndDateTime,e.Status AS EventStatus,e.ExpectedParticipants,
       COALESCE(pc.RegistrationCount,0) AS RegistrationCount,
       COALESCE(pc.AttendedCount,0) AS AttendedCount
FROM dbo.Clubs c
LEFT JOIN dbo.Events e ON e.ClubID=c.ClubID
LEFT JOIN dbo.EventTypes t ON t.EventTypeID=e.EventTypeID
LEFT JOIN ParticipantCounts pc ON pc.EventID=e.EventID;
GO

/* A11-R3: pre-aggregate requests and payments independently by budget to prevent
   duplicate expense sums from payment joins. AvailableBudget uses the existing
   Stage 06 function: budget allocation less every Approved request, paid or not. */
IF OBJECT_ID(N'dbo.vw_ReportBudgetExpenses',N'V') IS NULL
 EXEC(N'CREATE VIEW dbo.vw_ReportBudgetExpenses AS SELECT ClubBudgetID FROM dbo.ClubBudgets;');
GO
ALTER VIEW dbo.vw_ReportBudgetExpenses AS
WITH PaymentByExpense AS
(
 SELECT ExpenseRequestID,SUM(PaymentAmount) AS PaidAmount
 FROM dbo.Payments GROUP BY ExpenseRequestID
),
ExpenseTotals AS
(
 SELECT er.ClubBudgetID,
        SUM(CASE WHEN er.Status=N'Approved' THEN er.Amount ELSE CONVERT(decimal(38,2),0) END) AS ApprovedExpenseAmount,
        SUM(CASE WHEN er.Status=N'Approved' THEN COALESCE(pe.PaidAmount,CONVERT(decimal(38,2),0)) ELSE CONVERT(decimal(38,2),0) END) AS PaidAmount
 FROM dbo.ExpenseRequests er
 LEFT JOIN PaymentByExpense pe ON pe.ExpenseRequestID=er.ExpenseRequestID
 GROUP BY er.ClubBudgetID
)
SELECT c.ClubID,c.ClubName,
       b.ClubBudgetID,b.AcademicYear,
       CONVERT(bit,CASE WHEN b.ClubBudgetID IS NULL THEN 0 ELSE 1 END) AS HasBudget,
       b.BudgetAmount,
       COALESCE(et.ApprovedExpenseAmount,CONVERT(decimal(38,2),0)) AS ApprovedExpenseAmount,
       COALESCE(et.PaidAmount,CONVERT(decimal(38,2),0)) AS PaidAmount,
       COALESCE(et.ApprovedExpenseAmount,CONVERT(decimal(38,2),0))
         - COALESCE(et.PaidAmount,CONVERT(decimal(38,2),0)) AS ApprovedUnpaidAmount,
       CASE WHEN b.ClubBudgetID IS NULL THEN NULL
            ELSE dbo.fn_ClubAvailableBudget(b.ClubID,b.AcademicYear) END AS AvailableBudget
FROM dbo.Clubs c
LEFT JOIN dbo.ClubBudgets b ON b.ClubID=c.ClubID
LEFT JOIN ExpenseTotals et ON et.ClubBudgetID=b.ClubBudgetID;
GO

/* A11-R4: one row per equipment allocation, retaining canceled history; unused
   equipment has one row with NULL allocation/event. No separate demand table exists. */
IF OBJECT_ID(N'dbo.vw_ReportEquipmentUsage',N'V') IS NULL
 EXEC(N'CREATE VIEW dbo.vw_ReportEquipmentUsage AS SELECT EquipmentID FROM dbo.Equipment;');
GO
ALTER VIEW dbo.vw_ReportEquipmentUsage AS
SELECT eq.EquipmentID,eq.EquipmentName,eq.Quantity AS InventoryQuantity,
       eq.OutOfServiceQuantity,
       eq.Quantity-eq.OutOfServiceQuantity AS ServiceableInventory,
       eq.IsActive AS EquipmentIsActive,
       ea.EquipmentAllocationID,ea.EventID,ea.Quantity AS AllocationQuantity,
       ea.AllocationStatus,ea.AllocatedAt,
       e.ClubID,c.ClubName,e.Title AS EventTitle,e.StartDateTime,e.EndDateTime,
       e.Status AS EventStatus,
       CONVERT(int,CASE WHEN ea.AllocationStatus=N'Active' AND e.Status IN(N'Submitted',N'Approved')
                        THEN ea.Quantity ELSE 0 END) AS ActiveAllocatedQuantity,
       CONVERT(int,CASE WHEN ea.AllocationStatus=N'Cancelled' OR e.Status=N'Cancelled'
                        THEN ea.Quantity ELSE 0 END) AS CancelledAllocationQuantity
FROM dbo.Equipment eq
LEFT JOIN dbo.EquipmentAllocations ea ON ea.EquipmentID=eq.EquipmentID
LEFT JOIN dbo.Events e ON e.EventID=ea.EventID
LEFT JOIN dbo.Clubs c ON c.ClubID=e.ClubID;
GO

/* Reports require the actor asserted by the A10 signed session context.
   Coordinator sees all rows; club users see only their active memberships; budget
   reports additionally restrict non-finance users to active representative role. */
IF OBJECT_ID(N'dbo.usp_Report_AssertActor',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Report_AssertActor AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Report_AssertActor @ActorUserID int WITH EXECUTE AS OWNER AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @ActorKind varchar(12),@ContextUserID int,@ActorPrincipal sysname,@CorrelationID uniqueidentifier;
 EXEC dbo.usp_Audit_ResolveContext @ActorKind OUTPUT,@ContextUserID OUTPUT,@ActorPrincipal OUTPUT,@CorrelationID OUTPUT;
 IF @ActorKind<>'USER' OR @ContextUserID IS NULL OR @ContextUserID<>@ActorUserID
  THROW 52105,N'Rapor kimliği imzalı oturum kullanıcısıyla eşleşmiyor.',1;
END;
GO

IF OBJECT_ID(N'dbo.usp_Report_HallUsage',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Report_HallUsage AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Report_HallUsage
 @ActorUserID int,@FromDateTime datetime2(0)=NULL,@ToDateTime datetime2(0)=NULL,
 @HallID int=NULL,@EventStatus nvarchar(20)=NULL,@AllocationStatus nvarchar(20)=NULL
AS
BEGIN
 SET NOCOUNT ON;
 EXEC dbo.usp_Report_AssertActor @ActorUserID;
 IF @FromDateTime IS NOT NULL AND @ToDateTime IS NOT NULL AND @FromDateTime>=@ToDateTime
  THROW 52101,N'Başlangıç tarihi bitiş tarihinden önce olmalıdır.',1;
 IF @EventStatus IS NOT NULL AND @EventStatus NOT IN(N'Draft',N'Submitted',N'Approved',N'Rejected',N'Cancelled')
  THROW 52102,N'Etkinlik durumu geçersiz.',1;
 IF @AllocationStatus IS NOT NULL AND @AllocationStatus NOT IN(N'Active',N'Cancelled')
  THROW 52103,N'Salon tahsis durumu geçersiz.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1)
  THROW 52104,N'Aktif kullanıcı bulunamadı.',1;
 DECLARE @IsCoordinator bit=0;
 IF EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Student Affairs Coordinator') SET @IsCoordinator=1;
 SELECT HallAllocationID,HallID,HallName,Capacity,Location,AllocationStatus,AllocatedAt,
        EventID,EventTitle,ClubID,ClubName,EventTypeID,EventTypeName,StartDateTime,EndDateTime,
        EventStatus,ExpectedParticipants,ScheduledUsageMinutes
 FROM dbo.vw_ReportHallUsage v
 WHERE (@IsCoordinator=1 OR EXISTS(SELECT 1 FROM dbo.ClubMemberships m WHERE m.ClubID=v.ClubID AND m.UserID=@ActorUserID AND m.IsActive=1))
   AND (@HallID IS NULL OR v.HallID=@HallID)
   AND (@EventStatus IS NULL OR v.EventStatus=@EventStatus)
   AND (@AllocationStatus IS NULL OR v.AllocationStatus=@AllocationStatus)
   AND (@FromDateTime IS NULL OR v.EndDateTime>@FromDateTime)
   AND (@ToDateTime IS NULL OR v.StartDateTime<@ToDateTime)
 ORDER BY HallName,StartDateTime,EventID,HallAllocationID;
END;
GO

IF OBJECT_ID(N'dbo.usp_Report_ClubEvents',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Report_ClubEvents AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Report_ClubEvents
 @ActorUserID int,@FromDateTime datetime2(0)=NULL,@ToDateTime datetime2(0)=NULL,
 @ClubID int=NULL,@EventTypeID int=NULL,@EventStatus nvarchar(20)=NULL
AS
BEGIN
 SET NOCOUNT ON;
 EXEC dbo.usp_Report_AssertActor @ActorUserID;
 IF @FromDateTime IS NOT NULL AND @ToDateTime IS NOT NULL AND @FromDateTime>=@ToDateTime
  THROW 52111,N'Başlangıç tarihi bitiş tarihinden önce olmalıdır.',1;
 IF @EventStatus IS NOT NULL AND @EventStatus NOT IN(N'Draft',N'Submitted',N'Approved',N'Rejected',N'Cancelled')
  THROW 52112,N'Etkinlik durumu geçersiz.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1)
  THROW 52113,N'Aktif kullanıcı bulunamadı.',1;
 DECLARE @IsCoordinator bit=0;
 IF EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Student Affairs Coordinator') SET @IsCoordinator=1;
 SELECT c.ClubID,c.ClubName,
        COUNT(v.EventID) OVER(PARTITION BY c.ClubID) AS FilteredClubEventCount,
        v.EventID,v.EventTitle,v.EventTypeID,v.EventTypeName,v.StartDateTime,v.EndDateTime,
        v.EventStatus,v.ExpectedParticipants,v.RegistrationCount,v.AttendedCount
 FROM dbo.Clubs c
 LEFT JOIN dbo.vw_ReportClubEvents v ON v.ClubID=c.ClubID
   AND (@FromDateTime IS NULL OR v.EndDateTime>@FromDateTime)
   AND (@ToDateTime IS NULL OR v.StartDateTime<@ToDateTime)
   AND (@EventTypeID IS NULL OR v.EventTypeID=@EventTypeID)
   AND (@EventStatus IS NULL OR v.EventStatus=@EventStatus)
 WHERE (@ClubID IS NULL OR c.ClubID=@ClubID)
   AND (@IsCoordinator=1 OR EXISTS(SELECT 1 FROM dbo.ClubMemberships m WHERE m.ClubID=c.ClubID AND m.UserID=@ActorUserID AND m.IsActive=1))
 ORDER BY c.ClubName,v.StartDateTime,v.EventID;
END;
GO

IF OBJECT_ID(N'dbo.usp_Report_BudgetExpenses',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Report_BudgetExpenses AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Report_BudgetExpenses @ActorUserID int,@ClubID int=NULL,@AcademicYear char(9)=NULL AS
BEGIN
 SET NOCOUNT ON;
 EXEC dbo.usp_Report_AssertActor @ActorUserID;
 IF @AcademicYear IS NOT NULL AND (@AcademicYear NOT LIKE '[0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9]'
   OR TRY_CONVERT(int,RIGHT(@AcademicYear,4))<>TRY_CONVERT(int,LEFT(@AcademicYear,4))+1)
  THROW 52121,N'Akademik yıl YYYY-YYYY biçiminde olmalı ve ardışık yılları göstermelidir.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1)
  THROW 52122,N'Aktif kullanıcı bulunamadı.',1;
 DECLARE @CanSeeAll bit=0;
 IF EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@ActorUserID AND r.RoleName IN(N'Student Affairs Coordinator',N'Financial Officer')) SET @CanSeeAll=1;
 IF @CanSeeAll=0 AND NOT EXISTS
  (SELECT 1 FROM dbo.ClubMemberships m JOIN dbo.UserRoles ur ON ur.UserID=m.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
   WHERE m.UserID=@ActorUserID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative'
     AND (@ClubID IS NULL OR m.ClubID=@ClubID))
  THROW 52123,N'Bütçe raporunu görüntüleme yetkiniz yok.',1;
 SELECT v.ClubID,v.ClubName,v.ClubBudgetID,v.AcademicYear,v.HasBudget,
        COALESCE(v.BudgetAmount,CONVERT(decimal(19,2),0)) AS BudgetAmount,
        v.ApprovedExpenseAmount,v.PaidAmount,v.ApprovedUnpaidAmount,
        COALESCE(v.AvailableBudget,CONVERT(decimal(19,2),0)) AS AvailableBudget
 FROM dbo.vw_ReportBudgetExpenses v
 WHERE (@ClubID IS NULL OR v.ClubID=@ClubID)
   AND (@AcademicYear IS NULL OR v.AcademicYear=@AcademicYear)
   AND (@CanSeeAll=1 OR EXISTS(SELECT 1 FROM dbo.ClubMemberships m JOIN dbo.UserRoles ur ON ur.UserID=m.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
       WHERE m.ClubID=v.ClubID AND m.UserID=@ActorUserID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative'))
 UNION ALL
 SELECT c.ClubID,c.ClubName,CONVERT(int,NULL) AS ClubBudgetID,@AcademicYear AS AcademicYear,
        CONVERT(bit,0) AS HasBudget,CONVERT(decimal(19,2),0) AS BudgetAmount,
        CONVERT(decimal(38,2),0) AS ApprovedExpenseAmount,CONVERT(decimal(38,2),0) AS PaidAmount,
        CONVERT(decimal(38,2),0) AS ApprovedUnpaidAmount,CONVERT(decimal(19,2),0) AS AvailableBudget
 FROM dbo.Clubs c
 WHERE @AcademicYear IS NOT NULL AND (@ClubID IS NULL OR c.ClubID=@ClubID)
   AND NOT EXISTS(SELECT 1 FROM dbo.ClubBudgets b WHERE b.ClubID=c.ClubID AND b.AcademicYear=@AcademicYear)
   AND (@CanSeeAll=1 OR EXISTS(SELECT 1 FROM dbo.ClubMemberships m JOIN dbo.UserRoles ur ON ur.UserID=m.UserID JOIN dbo.Roles r ON r.RoleID=ur.RoleID
       WHERE m.ClubID=c.ClubID AND m.UserID=@ActorUserID AND m.IsActive=1 AND m.MembershipType=N'Representative' AND r.RoleName=N'Club Representative'))
 ORDER BY AcademicYear DESC,ClubName,ClubID;
END;
GO

IF OBJECT_ID(N'dbo.usp_Report_EquipmentUsage',N'P') IS NULL EXEC(N'CREATE PROCEDURE dbo.usp_Report_EquipmentUsage AS RETURN 0;');
GO
ALTER PROCEDURE dbo.usp_Report_EquipmentUsage
 @ActorUserID int,@FromDateTime datetime2(0)=NULL,@ToDateTime datetime2(0)=NULL,
 @EquipmentID int=NULL,@AllocationStatus nvarchar(20)=NULL,@IncludeUnused bit=1
AS
BEGIN
 SET NOCOUNT ON;
 EXEC dbo.usp_Report_AssertActor @ActorUserID;
 IF @FromDateTime IS NOT NULL AND @ToDateTime IS NOT NULL AND @FromDateTime>=@ToDateTime
  THROW 52131,N'Başlangıç tarihi bitiş tarihinden önce olmalıdır.',1;
 IF @AllocationStatus IS NOT NULL AND @AllocationStatus NOT IN(N'Active',N'Cancelled')
  THROW 52132,N'Ekipman tahsis durumu geçersiz.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users WHERE UserID=@ActorUserID AND IsActive=1)
  THROW 52133,N'Aktif kullanıcı bulunamadı.',1;
 DECLARE @IsCoordinator bit=0;
 IF EXISTS(SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleID=ur.RoleID WHERE ur.UserID=@ActorUserID AND r.RoleName=N'Student Affairs Coordinator') SET @IsCoordinator=1;
 ;WITH Filtered AS
 (
  SELECT v.EquipmentID,v.EquipmentName,v.InventoryQuantity,v.OutOfServiceQuantity,
         v.ServiceableInventory,v.EquipmentIsActive,v.EquipmentAllocationID,v.EventID,
         v.AllocationQuantity,v.AllocationStatus,v.AllocatedAt,v.ClubID,v.ClubName,
         v.EventTitle,v.StartDateTime,v.EndDateTime,v.EventStatus,
         v.ActiveAllocatedQuantity,v.CancelledAllocationQuantity
  FROM dbo.vw_ReportEquipmentUsage v
  WHERE (@EquipmentID IS NULL OR v.EquipmentID=@EquipmentID)
    AND (@AllocationStatus IS NULL OR v.AllocationStatus=@AllocationStatus OR v.EventID IS NULL)
    AND (@FromDateTime IS NULL OR v.EventID IS NULL OR v.EndDateTime>@FromDateTime)
    AND (@ToDateTime IS NULL OR v.EventID IS NULL OR v.StartDateTime<@ToDateTime)
    AND (@IsCoordinator=1 OR v.EventID IS NULL OR EXISTS(SELECT 1 FROM dbo.ClubMemberships m WHERE m.ClubID=v.ClubID AND m.UserID=@ActorUserID AND m.IsActive=1))
 )
 SELECT EquipmentID,EquipmentName,InventoryQuantity,OutOfServiceQuantity,ServiceableInventory,EquipmentIsActive,
        SUM(COALESCE(ActiveAllocatedQuantity,0)) AS ActiveAllocatedQuantity,
        SUM(COALESCE(CancelledAllocationQuantity,0)) AS CancelledAllocationQuantity,
        SUM(COALESCE(AllocationQuantity,0)) AS HistoricalAllocationQuantity,
        COUNT(EquipmentAllocationID) AS AllocationRecordCount
 FROM Filtered
 GROUP BY EquipmentID,EquipmentName,InventoryQuantity,OutOfServiceQuantity,ServiceableInventory,EquipmentIsActive
 HAVING @IncludeUnused=1 OR COUNT(EquipmentAllocationID)>0
 ORDER BY SUM(COALESCE(ActiveAllocatedQuantity,0)) DESC,EquipmentName,EquipmentID;
END;
GO

SELECT name,type_desc FROM sys.objects
WHERE name LIKE N'vw_Report%' OR name LIKE N'usp_Report_%'
ORDER BY type_desc,name;
GO

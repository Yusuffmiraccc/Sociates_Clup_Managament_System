/*
  Forward-only compatibility bridge for the 2026-11-28 Societas recovery image.
  It preserves the existing values and exposes read-only computed aliases for
  legacy procedures while aligning column names with tracked A03/A11 SQL.
  Run only through 20261208_core_backend_repair.sql after a verified backup.
*/
USE Societas;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME()<>N'Societas'
    THROW 52800,N'Core compatibility migration stopped outside Societas.',1;
IF OBJECT_ID(N'dbo.EventTypes',N'U') IS NULL OR OBJECT_ID(N'dbo.Equipment',N'U') IS NULL
    THROW 52801,N'Core compatibility migration requires existing dbo.EventTypes and dbo.Equipment tables.',1;
GO

/* EventTypes.TypeName -> EventTypeName. The unique constraint stays attached
   to the same physical column; the computed alias preserves legacy reads. */
IF COL_LENGTH(N'dbo.EventTypes',N'EventTypeName') IS NULL
BEGIN
    IF COL_LENGTH(N'dbo.EventTypes',N'TypeName') IS NULL
        THROW 52802,N'EventTypes has neither supported name column; no alignment was attempted.',1;
    IF NOT EXISTS
       (SELECT 1 FROM sys.columns
        WHERE object_id=OBJECT_ID(N'dbo.EventTypes') AND name=N'TypeName'
          AND system_type_id=231 AND max_length=200 AND is_nullable=0 AND is_computed=0)
        THROW 52803,N'Legacy EventTypes.TypeName does not match the expected nvarchar(100) schema.',1;
    EXEC sys.sp_rename N'dbo.EventTypes.TypeName',N'EventTypeName',N'COLUMN';
    ALTER TABLE dbo.EventTypes ADD TypeName AS EventTypeName;
END
ELSE IF COL_LENGTH(N'dbo.EventTypes',N'TypeName') IS NOT NULL
 AND NOT EXISTS
    (SELECT 1 FROM sys.computed_columns
     WHERE object_id=OBJECT_ID(N'dbo.EventTypes') AND name=N'TypeName'
       AND definition LIKE N'%EventTypeName%')
    THROW 52804,N'Both EventTypes name columns exist but the legacy alias is not the expected computed column.',1;
GO

/* Equipment.TotalQuantity -> Quantity. The old checks are replaced atomically
   with an equivalent trusted check against the canonical name. Existing
   procedures that read TotalQuantity continue through the computed alias. */
IF COL_LENGTH(N'dbo.Equipment',N'Quantity') IS NULL
BEGIN
    IF COL_LENGTH(N'dbo.Equipment',N'TotalQuantity') IS NULL
        THROW 52805,N'Equipment has neither supported quantity column; no alignment was attempted.',1;
    IF NOT EXISTS
       (SELECT 1 FROM sys.columns
        WHERE object_id=OBJECT_ID(N'dbo.Equipment') AND name=N'TotalQuantity'
          AND system_type_id=56 AND is_nullable=0 AND is_computed=0)
        THROW 52806,N'Legacy Equipment.TotalQuantity does not match the expected non-null int schema.',1;
    IF NOT EXISTS
       (SELECT 1 FROM sys.check_constraints
        WHERE parent_object_id=OBJECT_ID(N'dbo.Equipment') AND name=N'CK_Equipment_TotalQuantity'
          AND is_disabled=0 AND is_not_trusted=0 AND definition LIKE N'%TotalQuantity%>=%(0)%')
     OR NOT EXISTS
       (SELECT 1 FROM sys.check_constraints
        WHERE parent_object_id=OBJECT_ID(N'dbo.Equipment') AND name=N'CK_Equipment_OutOfServiceQuantity'
          AND is_disabled=0 AND is_not_trusted=0 AND definition LIKE N'%OutOfServiceQuantity%<=%TotalQuantity%')
        THROW 52807,N'Legacy Equipment quantity checks are missing, disabled, untrusted, or incompatible.',1;
    IF EXISTS(SELECT 1 FROM dbo.Equipment WHERE TotalQuantity<0 OR OutOfServiceQuantity<0 OR OutOfServiceQuantity>TotalQuantity)
        THROW 52808,N'Existing equipment values violate the canonical quantity invariant; no alignment was attempted.',1;

    ALTER TABLE dbo.Equipment DROP CONSTRAINT CK_Equipment_TotalQuantity;
    ALTER TABLE dbo.Equipment DROP CONSTRAINT CK_Equipment_OutOfServiceQuantity;
    EXEC sys.sp_rename N'dbo.Equipment.TotalQuantity',N'Quantity',N'COLUMN';
    /* Compile post-rename DDL after the column rename has completed. */
    EXEC(N'ALTER TABLE dbo.Equipment ADD TotalQuantity AS Quantity;');
    EXEC(N'ALTER TABLE dbo.Equipment WITH CHECK ADD CONSTRAINT CK_Equipment_Quantity
        CHECK(Quantity>=0 AND OutOfServiceQuantity>=0 AND OutOfServiceQuantity<=Quantity);');
    ALTER TABLE dbo.Equipment CHECK CONSTRAINT CK_Equipment_Quantity;
END
ELSE IF COL_LENGTH(N'dbo.Equipment',N'TotalQuantity') IS NOT NULL
 AND NOT EXISTS
    (SELECT 1 FROM sys.computed_columns
     WHERE object_id=OBJECT_ID(N'dbo.Equipment') AND name=N'TotalQuantity'
       AND definition LIKE N'%Quantity%')
    THROW 52809,N'Both Equipment quantity columns exist but the legacy alias is not the expected computed column.',1;
GO

IF COL_LENGTH(N'dbo.EventTypes',N'EventTypeName') IS NULL
 OR COL_LENGTH(N'dbo.Equipment',N'Quantity') IS NULL
    THROW 52810,N'Core column alignment did not produce the canonical A03/A11 columns.',1;
IF NOT EXISTS
   (SELECT 1 FROM sys.check_constraints
    WHERE parent_object_id=OBJECT_ID(N'dbo.Equipment') AND name=N'CK_Equipment_Quantity'
      AND is_disabled=0 AND is_not_trusted=0)
    THROW 52811,N'Canonical equipment quantity invariant is not enabled and trusted.',1;
GO

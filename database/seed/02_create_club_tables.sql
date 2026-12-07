
/*
    Project: Societas
    File: 02_create_club_tables.sql
    Purpose: Create clubs and club membership tables.
*/

USE Societas;
GO

-- Clubs and memberships can be safely included in a fresh setup more than once.
IF OBJECT_ID(N'dbo.Clubs', N'U') IS NULL
CREATE TABLE dbo.Clubs
(
    ClubID INT IDENTITY(1,1) PRIMARY KEY,
    ClubName NVARCHAR(150) NOT NULL UNIQUE,
    Description NVARCHAR(500) NULL,
    FoundedDate DATE NULL,
    AdvisorName NVARCHAR(150) NULL,
    IsActive BIT NOT NULL
        CONSTRAINT DF_Clubs_IsActive DEFAULT (1),
    CreatedAt DATETIME2 NOT NULL
        CONSTRAINT DF_Clubs_CreatedAt DEFAULT (SYSDATETIME())
);
GO

IF COL_LENGTH(N'dbo.Clubs', N'FoundedDate') IS NULL
    ALTER TABLE dbo.Clubs ADD FoundedDate DATE NULL;
IF COL_LENGTH(N'dbo.Clubs', N'AdvisorName') IS NULL
    ALTER TABLE dbo.Clubs ADD AdvisorName NVARCHAR(150) NULL;
IF COL_LENGTH(N'dbo.Clubs', N'ClubName') IS NULL OR COL_LENGTH(N'dbo.Clubs', N'IsActive') IS NULL
    THROW 52000, N'Existing dbo.Clubs schema is incompatible with the Societas baseline.', 1;
GO

-- 2. ClubMemberships table
IF OBJECT_ID(N'dbo.ClubMemberships', N'U') IS NULL
CREATE TABLE dbo.ClubMemberships
(
    ClubID INT NOT NULL,
    UserID INT NOT NULL,

    MembershipType NVARCHAR(30) NOT NULL
        CONSTRAINT DF_ClubMemberships_MembershipType
        DEFAULT (N'Member'),

    JoinedAt DATETIME2 NOT NULL
        CONSTRAINT DF_ClubMemberships_JoinedAt
        DEFAULT (SYSDATETIME()),

    IsActive BIT NOT NULL
        CONSTRAINT DF_ClubMemberships_IsActive
        DEFAULT (1),

    CONSTRAINT PK_ClubMemberships
        PRIMARY KEY (ClubID, UserID),

    CONSTRAINT FK_ClubMemberships_Clubs
        FOREIGN KEY (ClubID)
        REFERENCES dbo.Clubs(ClubID),

    CONSTRAINT FK_ClubMemberships_Users
        FOREIGN KEY (UserID)
        REFERENCES dbo.Users(UserID),

    CONSTRAINT CK_ClubMemberships_MembershipType
        CHECK (MembershipType IN
            (N'Member', N'Representative'))
);
GO

IF COL_LENGTH(N'dbo.ClubMemberships', N'ClubID') IS NULL
 OR COL_LENGTH(N'dbo.ClubMemberships', N'UserID') IS NULL
 OR COL_LENGTH(N'dbo.ClubMemberships', N'MembershipType') IS NULL
 OR COL_LENGTH(N'dbo.ClubMemberships', N'IsActive') IS NULL
    THROW 52001, N'Existing dbo.ClubMemberships schema is incompatible with the Societas baseline.', 1;
GO


/*
    Project: Societas
    File: 01_create_user_tables.sql
    Purpose: Create user, role, and user-role tables.
*/

USE Societas_Import;
GO

-- Existing user data is preserved. Incompatible pre-existing tables fail clearly.
IF OBJECT_ID(N'dbo.Users', N'U') IS NULL
CREATE TABLE dbo.Users
(
    UserID INT IDENTITY(1,1) PRIMARY KEY,
    FullName NVARCHAR(100) NOT NULL,
    Email NVARCHAR(255) NOT NULL UNIQUE,
    PasswordHash NVARCHAR(255) NOT NULL,
    IsActive BIT NOT NULL
        CONSTRAINT DF_Users_IsActive DEFAULT (1),
    CreatedAt DATETIME2 NOT NULL
        CONSTRAINT DF_Users_CreatedAt DEFAULT (SYSDATETIME())
);
GO
IF COL_LENGTH(N'dbo.Users',N'UserID') IS NULL OR COL_LENGTH(N'dbo.Users',N'FullName') IS NULL
 OR COL_LENGTH(N'dbo.Users',N'Email') IS NULL OR COL_LENGTH(N'dbo.Users',N'PasswordHash') IS NULL
 OR COL_LENGTH(N'dbo.Users',N'IsActive') IS NULL OR COL_LENGTH(N'dbo.Users',N'CreatedAt') IS NULL
    THROW 52010, N'Existing dbo.Users schema is incompatible with the Societas baseline.', 1;
GO

-- 2. Roles table
IF OBJECT_ID(N'dbo.Roles', N'U') IS NULL
CREATE TABLE dbo.Roles
(
    RoleID INT IDENTITY(1,1) PRIMARY KEY,
    RoleName NVARCHAR(50) NOT NULL UNIQUE,
    Description NVARCHAR(255) NULL
);
GO
IF COL_LENGTH(N'dbo.Roles',N'RoleID') IS NULL OR COL_LENGTH(N'dbo.Roles',N'RoleName') IS NULL
    THROW 52011, N'Existing dbo.Roles schema is incompatible with the Societas baseline.', 1;
GO

-- 3. UserRoles table
IF OBJECT_ID(N'dbo.UserRoles', N'U') IS NULL
CREATE TABLE dbo.UserRoles
(
    UserID INT NOT NULL,
    RoleID INT NOT NULL,
    AssignedAt DATETIME2 NOT NULL
        CONSTRAINT DF_UserRoles_AssignedAt DEFAULT (SYSDATETIME()),

    CONSTRAINT PK_UserRoles
        PRIMARY KEY (UserID, RoleID),

    CONSTRAINT FK_UserRoles_Users
        FOREIGN KEY (UserID)
        REFERENCES dbo.Users(UserID),

    CONSTRAINT FK_UserRoles_Roles
        FOREIGN KEY (RoleID)
        REFERENCES dbo.Roles(RoleID)
);
GO
IF COL_LENGTH(N'dbo.UserRoles',N'UserID') IS NULL OR COL_LENGTH(N'dbo.UserRoles',N'RoleID') IS NULL
 OR COL_LENGTH(N'dbo.UserRoles',N'AssignedAt') IS NULL
    THROW 52012, N'Existing dbo.UserRoles schema is incompatible with the Societas baseline.', 1;
GO

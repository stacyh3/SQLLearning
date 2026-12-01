CREATE TABLE [dbo].[Customers]
(
    [CustomerId] INT IDENTITY(1, 1) NOT NULL,
    [FullName] NVARCHAR(100) NOT NULL,
    [Email] NVARCHAR(254) NOT NULL,
    [CreatedAt] DATETIME2(0) NOT NULL
        CONSTRAINT [DF_Customers_CreatedAt] DEFAULT SYSUTCDATETIME(),
    CONSTRAINT [PK_Customers] PRIMARY KEY ([CustomerId]),
    CONSTRAINT [UQ_Customers_Email] UNIQUE ([Email])
);

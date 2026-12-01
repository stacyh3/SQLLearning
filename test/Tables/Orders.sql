CREATE TABLE [dbo].[Orders]
(
    [OrderId] INT IDENTITY(1, 1) NOT NULL,
    [OrderNumber] NVARCHAR(20) NOT NULL,
    [CustomerId] INT NOT NULL,
    [OrderDate] DATE NOT NULL,
    [TotalAmount] DECIMAL(12, 2) NOT NULL,
    [Status] NVARCHAR(20) NOT NULL
        CONSTRAINT [DF_Orders_Status] DEFAULT N'Pending',
    CONSTRAINT [PK_Orders] PRIMARY KEY ([OrderId]),
    CONSTRAINT [UQ_Orders_OrderNumber] UNIQUE ([OrderNumber]),
    CONSTRAINT [FK_Orders_Customers] FOREIGN KEY ([CustomerId])
        REFERENCES [dbo].[Customers] ([CustomerId]),
    CONSTRAINT [CK_Orders_TotalAmount] CHECK ([TotalAmount] >= 0),
    CONSTRAINT [CK_Orders_Status] CHECK ([Status] IN (N'Pending', N'Paid', N'Cancelled'))
);
GO

CREATE INDEX [IX_Orders_CustomerId] ON [dbo].[Orders] ([CustomerId]);

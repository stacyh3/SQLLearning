IF N'$(SeedDemoData)' = N'True'
BEGIN
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;

    INSERT INTO [dbo].[Customers] ([FullName], [Email])
    SELECT sample.[FullName], sample.[Email]
    FROM (VALUES
        (N'Alex Sample', N'alex@example.com'),
        (N'Jordan Demo', N'jordan@example.com'),
        (N'Taylor Example', N'taylor@example.com')
    ) AS sample ([FullName], [Email])
    WHERE NOT EXISTS (
        SELECT 1 FROM [dbo].[Customers] AS c WHERE c.[Email] = sample.[Email]
    );

    INSERT INTO [dbo].[Orders] ([OrderNumber], [CustomerId], [OrderDate], [TotalAmount], [Status])
    SELECT sample.[OrderNumber], c.[CustomerId], sample.[OrderDate], sample.[TotalAmount], sample.[Status]
    FROM (VALUES
        (N'DEMO-001', N'alex@example.com', CONVERT(DATE, '20260110', 112), 49.95, N'Paid'),
        (N'DEMO-002', N'alex@example.com', CONVERT(DATE, '20260115', 112), 25.00, N'Pending'),
        (N'DEMO-003', N'jordan@example.com', CONVERT(DATE, '20260120', 112), 99.00, N'Paid')
    ) AS sample ([OrderNumber], [Email], [OrderDate], [TotalAmount], [Status])
    INNER JOIN [dbo].[Customers] AS c ON c.[Email] = sample.[Email]
    WHERE NOT EXISTS (
        SELECT 1 FROM [dbo].[Orders] AS o WHERE o.[OrderNumber] = sample.[OrderNumber]
    );

    COMMIT TRANSACTION;
    PRINT N'Demo data inserted; existing demo rows were left unchanged.';
END
ELSE
BEGIN
    PRINT N'Demo data skipped. Publish with SeedDemoData=True to insert sample rows.';
END;

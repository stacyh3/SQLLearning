CREATE VIEW [dbo].[CustomerOrderSummary]
AS
SELECT
    c.[CustomerId],
    c.[FullName],
    c.[Email],
    COUNT(o.[OrderId]) AS [OrderCount],
    COALESCE(SUM(o.[TotalAmount]), CONVERT(DECIMAL(12, 2), 0)) AS [TotalOrderAmount]
FROM [dbo].[Customers] AS c
LEFT JOIN [dbo].[Orders] AS o ON o.[CustomerId] = c.[CustomerId]
GROUP BY c.[CustomerId], c.[FullName], c.[Email];

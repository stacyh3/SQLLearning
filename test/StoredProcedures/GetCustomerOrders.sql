CREATE PROCEDURE [dbo].[GetCustomerOrders]
    @CustomerId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT [OrderId], [OrderNumber], [OrderDate], [TotalAmount], [Status]
    FROM [dbo].[Orders]
    WHERE [CustomerId] = @CustomerId
    ORDER BY [OrderDate] DESC, [OrderId] DESC;
END;

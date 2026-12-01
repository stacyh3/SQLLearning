# DACPAC deployment playground

A small SQL Server database for practicing declarative database deployment.
Use a disposable learning database, not an existing application database.
The project targets SQL Server 2019 or later.

For the deployed local SQL Server container and verified PowerShell instructions,
see [Deploying with Podman](PODMAN-DEPLOYMENT.md).

## What is in the project?

- `test\Tables`: Customers and Orders, including keys, defaults, checks, and an index.
- `test\Views`: CustomerOrderSummary, including customers with no orders.
- `test\StoredProcedures`: GetCustomerOrders.
- `test\Scripts\PostDeployment.sql`: optional demo data, safe to rerun sequentially.

The original placeholder `Script1.sql` is now `test\Tables\Customers.sql`.
The SQL SDK automatically discovers SQL object files. The post-deployment script
is explicitly excluded from the schema build and embedded separately in the DACPAC.

## 1. Build

Prerequisites: a supported .NET SDK, NuGet access for the first build, and a
reachable SQL Server 2019+ instance for deployment. No server is needed to build.

Run these PowerShell commands from this workspace's root:

```powershell
dotnet build .\test\test.sqlproj
```

Output: `test\bin\Debug\test.dacpac`. A DACPAC contains the compiled schema model,
not a database backup. Table data is not automatically included.

## 2. Install SqlPackage

If you do not already have SqlPackage:

```powershell
dotnet tool install --tool-path .\.tools microsoft.sqlpackage
```

The following examples use that local installation.

## 3. Preview, then publish

Set the connection string to your own disposable SQL Server database. This
example uses Windows authentication; your login needs permission to create
the database (if absent) and deploy its schema.

```powershell
$connection = 'Server=localhost;Initial Catalog=DacpacLearning;Integrated Security=True;Encrypt=True;TrustServerCertificate=True'
$dacpac = '.\test\bin\Debug\test.dacpac'

# Generate a plan without changing the database.
& .\.tools\sqlpackage.exe /Action:Script "/SourceFile:$dacpac" "/TargetConnectionString:$connection" /OutputPath:.\deployment-preview.sql /v:SeedDemoData=True /p:BlockOnPossibleDataLoss=True /p:DropObjectsNotInSource=False

# Read deployment-preview.sql before publishing.
& .\.tools\sqlpackage.exe /Action:Publish "/SourceFile:$dacpac" "/TargetConnectionString:$connection" /v:SeedDemoData=True /p:BlockOnPossibleDataLoss=True /p:DropObjectsNotInSource=False
```

`TrustServerCertificate=True` is for local learning with a self-signed certificate;
use a trusted certificate and `TrustServerCertificate=False` outside that scenario.
For Azure SQL or another authentication method, replace the connection string and
use a project target platform appropriate to that server.

The target database is created if it does not exist and your login permits it.
Publishing compares the DACPAC with the live database and applies differences.
It is not a replay of every source file.

Always pass `/v:SeedDemoData=True` or `/v:SeedDemoData=False` explicitly to SqlPackage.
The project default is for tools that consume project defaults; SqlPackage does
not automatically use those defaults from a DACPAC. Seeding runs after schema
deployment, adds missing demo rows, and does not reset or overwrite existing rows.
Use `False` when you only want the schema.

## 4. Query the result

Connect to `DacpacLearning` in the VS Code MSSQL extension or SSMS, then run:

```sql
SELECT * FROM dbo.Customers;
SELECT * FROM dbo.Orders;
SELECT * FROM dbo.CustomerOrderSummary ORDER BY CustomerId;

DECLARE @CustomerId INT =
    (SELECT CustomerId FROM dbo.Customers WHERE Email = N'alex@example.com');
EXEC dbo.GetCustomerOrders @CustomerId = @CustomerId;
```

On a fresh database with seeding enabled, expect 3 customers, 3 orders, and 3
summary rows. Alex has 2 orders totaling 74.95; Taylor has no orders.

## 5. Try a schema upgrade

1. Add `[PhoneNumber] NVARCHAR(30) NULL,` inside the Customers table definition,
   before its constraints.
2. Build again.
3. Generate the deployment preview again and inspect the `ALTER TABLE`.
4. Publish again. Existing customer data should remain.
5. Publish the same DACPAC once more and review its plan. Demo rows should not be
   duplicated. In the verified Podman deployment, SqlPackage recreated the status
   check constraint on a repeat publish; do not assume there will be zero DDL.

Keep the data-loss protection enabled. It is not a backup or an absolute
guarantee of data safety. Dropping objects absent from the source is disabled
in these commands, so removing an object file alone will not delete that object.
Post-deployment scripts run on every publish, even when the schema is unchanged.

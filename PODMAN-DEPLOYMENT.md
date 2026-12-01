# Deploying the learning DACPAC to SQL Server in Podman

## What is running now?

This deployment was completed and verified on December 1, 2026.

| Setting | Value |
| --- | --- |
| Container | `dacpac-learning-sql` |
| Image | `mcr.microsoft.com/mssql/server:2022-latest` |
| Verified SQL Server version | `16.0.4265.3` (SQL Server 2022) |
| Edition | Developer (development/testing only) |
| Server from Windows | `127.0.0.1,14333` |
| Database | `DacpacLearning` |
| Authentication | SQL Login |
| User | `sa` |
| Password | Randomly generated; not written into this document |
| Persistent Podman volume | `dacpac-learning-data` |
| Container memory limit | 3 GiB |
| SQL Server memory setting | 2048 MB |
| SqlPackage version used | `170.6.60` |

The port is bound only to localhost, not your network interfaces. Existing
containers were left untouched. No Podman machine settings were changed.

**The container and database already exist.** Use steps 5-9 to redeploy or query
them. Steps 1-4 explain how to reproduce the initial setup on a clean environment;
do not rerun creation against existing resources.

## 1. Check the prerequisites

Open PowerShell and run all Windows commands from the workspace root:

```powershell
Set-Location C:\repos.learning\SQLLearning
podman --version
podman machine list
podman ps -a
dotnet --version
```

You need a running Podman machine, a supported .NET SDK, and sufficient available
memory for the container. SQL Server containers require an x86-64 environment.
If your Podman machine exists but is stopped, start it with `podman machine start`.
Do not reset or reconfigure a machine that other projects use.

On this machine, Podman was already running and the SQL Server 2022 image was
already cached. On another machine, download the image first:

```powershell
podman pull mcr.microsoft.com/mssql/server:2022-latest
if ($LASTEXITCODE -ne 0) { throw 'SQL Server image download failed.' }
```

`2022-latest` is a moving tag; a later download may have a newer SQL Server patch.

## 2. Create dedicated storage and a SQL Server container

**Initial setup only.** Check that the names and host port are unused:

```powershell
podman container exists dacpac-learning-sql
if ($LASTEXITCODE -eq 0) { throw 'Container already exists; skip creation.' }
if ($LASTEXITCODE -ne 1) { throw 'Could not check the container name.' }
podman volume exists dacpac-learning-data
if ($LASTEXITCODE -eq 0) { throw 'Volume already exists; inspect it before reusing it.' }
if ($LASTEXITCODE -ne 1) { throw 'Could not check the volume name.' }
if (Get-NetTCPConnection -State Listen -LocalPort 14333 -ErrorAction SilentlyContinue) {
    throw 'Port 14333 is already in use.'
}
```

Create a strong random password in memory. Passing the environment variable by
name avoids putting its literal value in the command or shell history:

```powershell
$ErrorActionPreference = 'Stop'
$bytes = [System.Security.Cryptography.RandomNumberGenerator]::GetBytes(24)
$env:MSSQL_SA_PASSWORD = 'Dac!1a' + [Convert]::ToHexString($bytes)
try {
    podman volume create dacpac-learning-data
    if ($LASTEXITCODE -ne 0) { throw 'Volume creation failed.' }

    podman run --detach --name dacpac-learning-sql --pull=never `
        --publish 127.0.0.1:14333:1433 `
        --volume dacpac-learning-data:/var/opt/mssql `
        --memory 3g `
        --env ACCEPT_EULA=Y `
        --env MSSQL_PID=Developer `
        --env MSSQL_MEMORY_LIMIT_MB=2048 `
        --env MSSQL_SA_PASSWORD `
        mcr.microsoft.com/mssql/server:2022-latest
    if ($LASTEXITCODE -ne 0) { throw 'Container creation failed.' }
}
finally {
    Remove-Item Env:\MSSQL_SA_PASSWORD
}
```

What these options mean:

- `--detach`: SQL Server continues running after the command finishes.
- `14333:1433`: Windows port 14333 forwards to SQL Server's container port 1433.
- `--volume`: database files live outside the container's writable layer.
- `ACCEPT_EULA=Y`: accepts the SQL Server container license terms.
- `MSSQL_PID=Developer`: selects the free development/testing edition.
- The memory settings constrain this learning instance's resource use.

This is a local learning setup, not a production security configuration. The
password remains in the container environment and is accessible to people with
Podman access. Environment credentials can also appear in container inspection.
SqlPackage receives credentials in its process arguments during deployment.
Do not share inspection output, credentials, or diagnostic command lines.

## 3. Wait until SQL Server accepts queries

A running container is not necessarily a ready database server. Use the `sqlcmd`
installed inside this image to check readiness:

```powershell
$ready = $false
for ($attempt = 0; $attempt -lt 60; $attempt++) {
    $result = podman exec dacpac-learning-sql bash -c `
        'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b -l 3 -Q "SET NOCOUNT ON; SELECT 1 AS Ready;"' 2>&1
    if ($LASTEXITCODE -eq 0) {
        $ready = $true
        $result
        break
    }
    Start-Sleep -Seconds 2
}
if (-not $ready) {
    podman logs --tail 60 dacpac-learning-sql
    throw 'SQL Server did not become ready.'
}
```

`SQLCMDPASSWORD` supplies the password without a literal `-P` argument.
`-C` trusts the local self-signed certificate. `-b` makes SQL errors fail the
command. Linux executable paths in `bash -c` refer to the container, not Windows.

## 4. Install SqlPackage and build the DACPAC

SqlPackage is installed locally in this workspace, not globally:

```powershell
if (-not (Test-Path .\.tools\sqlpackage.exe)) {
    dotnet tool install --tool-path .\.tools microsoft.sqlpackage
    if ($LASTEXITCODE -ne 0) { throw 'SqlPackage installation failed.' }
}

dotnet build .\test\test.sqlproj --nologo
if ($LASTEXITCODE -ne 0) { throw 'DACPAC build failed.' }
```

The output is `test\bin\Debug\test.dacpac`. Building validates SQL definitions and
references, then compiles a desired-state database model. It does not connect to
SQL Server or deploy anything.

The project targets SQL Server 2019 features, which SQL Server 2022 supports.

## 5. Prepare the deployment connection

Run this in the same PowerShell session as steps 6 and 7:

```powershell
$password = (podman exec dacpac-learning-sql printenv MSSQL_SA_PASSWORD).Trim()
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($password)) {
    throw 'Could not retrieve the local container password.'
}
$builder = [System.Data.Common.DbConnectionStringBuilder]::new()
$builder['Server'] = '127.0.0.1,14333'
$builder['Initial Catalog'] = 'DacpacLearning'
$builder['User ID'] = 'sa'
$builder['Password'] = $password
$builder['Encrypt'] = 'True'
$builder['TrustServerCertificate'] = 'True'
$connection = $builder.ConnectionString
$dacpac = '.\test\bin\Debug\test.dacpac'
```

The connection uses SQL authentication because this Linux SQL Server container
is not configured for Windows integrated authentication. Trusting its self-signed
certificate is appropriate only for this local exercise.

## 6. Preview the deployment

```powershell
& .\.tools\sqlpackage.exe /Action:Script `
    "/SourceFile:$dacpac" "/TargetConnectionString:$connection" `
    /OutputPath:.\deployment-preview.sql `
    /v:SeedDemoData=True `
    /p:CreateNewDatabase=False `
    /p:BlockOnPossibleDataLoss=True `
    /p:DropObjectsNotInSource=False
if ($LASTEXITCODE -ne 0) { throw 'Deployment preview failed.' }
```

Open `deployment-preview.sql` and review it. This action writes a deployment
script but does not execute it. The original verified preview was saved in the
Copilot session artifacts rather than the project; the command above creates
your own copy in the workspace.

Always regenerate a preview against the current database. An initial-creation
script can contain conditional database-drop/recreate logic and must not be
replayed later against a database containing data you want to keep. Use Publish
below to calculate a fresh plan rather than manually running an old preview.

## 7. Publish the DACPAC

```powershell
& .\.tools\sqlpackage.exe /Action:Publish `
    "/SourceFile:$dacpac" "/TargetConnectionString:$connection" `
    /v:SeedDemoData=True `
    /p:CreateNewDatabase=False `
    /p:BlockOnPossibleDataLoss=True `
    /p:DropObjectsNotInSource=False
if ($LASTEXITCODE -ne 0) { throw 'DACPAC deployment failed.' }

$password = $null
$connection = $null
$builder.Clear()
```

SqlPackage connects to the server, compares the model with the target, creates
`DacpacLearning` if absent, and applies the required changes. It then executes the
embedded post-deployment script.

- `SeedDemoData=True` inserts the sample customers and orders. Pass `False` to
  skip seeding; doing so does not delete data previously inserted.
- `CreateNewDatabase=False` avoids intentionally replacing an existing database.
- `BlockOnPossibleDataLoss=True` enables data-loss checks; it is not a backup.
- `DropObjectsNotInSource=False` preserves target objects absent from the model.

## 8. Query the deployed database

No separate Windows `sqlcmd` installation is required:

```powershell
$query = @'
SET NOCOUNT ON;
SELECT FullName, OrderCount, TotalOrderAmount
FROM dbo.CustomerOrderSummary
ORDER BY FullName;

DECLARE @CustomerId INT =
    (SELECT CustomerId FROM dbo.Customers WHERE Email = N'alex@example.com');
EXEC dbo.GetCustomerOrders @CustomerId = @CustomerId;
'@

$query | podman exec --interactive dacpac-learning-sql bash -c `
    'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b -d DacpacLearning'
if ($LASTEXITCODE -ne 0) { throw 'Verification query failed.' }
```

Verified results:

| Customer | Order count | Total |
| --- | ---: | ---: |
| Alex Sample | 2 | 74.95 |
| Jordan Demo | 1 | 99.00 |
| Taylor Example | 0 | 0.00 |

There are 3 customer rows and 3 order rows. The procedure returns Alex's two
orders. The aggregate view may emit SQL Server's informational "Null value is
eliminated by an aggregate" warning for the customer without orders; the zero
total is expected and was checked.

### Connect from VS Code

In the MSSQL extension, create a connection using:

- Server: `127.0.0.1,14333`
- Authentication: SQL Login
- User: `sa`
- Database: `DacpacLearning`
- Encrypt: enabled
- Trust server certificate: enabled for this local instance

Retrieve the generated password privately in your own terminal when entering
the connection credentials:

```powershell
podman exec dacpac-learning-sql printenv MSSQL_SA_PASSWORD
```

This command displays the password. Do not copy its output into source files,
screenshots, chat, or this guide.

## 9. Repeat deployment and test persistence

For a repeat deployment, rerun steps 4-8. Post-deployment scripts run every time.
The seed script inserts missing rows without overwriting existing demo rows.

**Verified:** a second Publish completed successfully and retained exactly
3 customers and 3 orders. Query assertions checked Alex's total, Taylor's
zero-order row, and the stored procedure before and after the second deployment.
This SqlPackage/server combination recreated `CK_Orders_Status` during the
second publish, so do not assume every repeated deployment produces zero DDL.
Review the generated plan.

The container was also restarted and the database queried again successfully:

```powershell
podman restart dacpac-learning-sql
if ($LASTEXITCODE -ne 0) { throw 'Container restart failed.' }
```

After restarting, repeat step 3 before step 8. The restart verification confirmed
that all 3 customers and 3 orders remained and the view returned the same totals.
The named volume persists independently of the container; it is not a backup.

## 10. Stop and resume when you finish learning

These commands affect only this learning container:

```powershell
podman stop dacpac-learning-sql
podman start dacpac-learning-sql
```

Run them separately when you want to stop or resume. After starting, wait for
readiness as in step 3. Do not stop or reset the entire Podman machine just to
stop this database.

The container has deliberately been left running for you. No automatic restart
policy was configured.

### Optional removal

Only when you no longer want the learning instance:

```powershell
podman stop dacpac-learning-sql
podman rm dacpac-learning-sql
```

This removes the container, not its named volume. Before removing the container,
securely retain the password if you intend to reuse the database files: supplying
a new startup password is not a password reset for an existing SQL Server volume.

The following separate command **permanently deletes the learning database files**.
Do not run it unless that is your intention:

```powershell
podman volume rm dacpac-learning-data
```

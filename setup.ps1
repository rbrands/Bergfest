[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$Secrets,
    [switch]$KeyVault,
    [switch]$Bicep,
    [switch]$GitHub,
    [switch]$Dependabot,
    [switch]$All
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = $PSScriptRoot
$configPath = Join-Path $root 'config.ps1'
if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
    throw 'Copy config.example.ps1 to config.ps1 and complete the selected settings.'
}

. $configPath
if ($config -isnot [System.Collections.IDictionary]) {
    throw 'config.ps1 must define a $config hashtable.'
}
if ($All) {
    $Secrets = $KeyVault = $Bicep = $GitHub = $true
}
if (-not ($Secrets -or $KeyVault -or $Bicep -or $GitHub -or $Dependabot)) {
    throw 'Select -Secrets, -KeyVault, -Bicep, -GitHub, -Dependabot, or -All.'
}

$infraKeys = @(
    'SubscriptionId', 'TenantId', 'CentralResourceGroupName', 'AppResourceGroupName',
    'Location', 'FunctionAppName', 'AppServicePlanName', 'KeyVaultName',
    'ApplicationInsightsName', 'CosmosDbDatabaseName', 'CosmosDbContainerName',
    'StravaAdminAthleteId', 'StravaClientId', 'StravaEventQueueName',
    'StravaSubscriptionId', 'SecretNamePrefix'
)
$runtimeKeys = @(
    'CosmosDbDatabaseName', 'CosmosDbContainerName', 'StravaAdminAthleteId',
    'StravaClientId', 'StravaClientSecret', 'StravaEventQueueName',
    'StravaSubscriptionId', 'AzureWebJobsStorageConnectionString',
    'CosmosDbConnectionString', 'StravaEventQueueStorageConnectionString'
)
$secretNames = @{
    AzureWebJobsStorageSecretName = "$($config.SecretNamePrefix)-azure-webjobs-storage"
    CosmosDbConnectionSecretName = "$($config.SecretNamePrefix)-cosmos-connection"
    StravaQueueStorageSecretName = "$($config.SecretNamePrefix)-queue-storage-connection"
    StravaClientSecretName = "$($config.SecretNamePrefix)-strava-client-secret"
}
$secretValues = [ordered]@{
    $secretNames.AzureWebJobsStorageSecretName = $config.AzureWebJobsStorageConnectionString
    $secretNames.CosmosDbConnectionSecretName = $config.CosmosDbConnectionString
    $secretNames.StravaQueueStorageSecretName = $config.StravaEventQueueStorageConnectionString
    $secretNames.StravaClientSecretName = $config.StravaClientSecret
}

$required = @()
if ($Secrets) {
    $required += $runtimeKeys
}
if ($KeyVault) {
    $required += @(
        'SubscriptionId', 'CentralResourceGroupName', 'KeyVaultName', 'SecretNamePrefix',
        'StravaClientSecret', 'AzureWebJobsStorageConnectionString',
        'CosmosDbConnectionString', 'StravaEventQueueStorageConnectionString'
    )
}
if ($Bicep -or $GitHub) {
    $required += $infraKeys
}
if ($GitHub) {
    $required += @('GitHubRepository', 'AzureDeploymentClientId')
}
if ($Dependabot) {
    $required += @('GitHubRepository', 'StaticWebAppDeploymentToken')
}
foreach ($key in ($required | Select-Object -Unique)) {
    $value = if ($config.Contains($key)) { [string]$config[$key] } else { '' }
    if ([string]::IsNullOrWhiteSpace($value) -or
        $value -match '__[A-Za-z0-9_]+__|<[^>]+>|\r|\n') {
        throw "Missing or placeholder configuration: $key"
    }
}

foreach ($key in @('SubscriptionId', 'TenantId', 'AzureDeploymentClientId')) {
    if ($required -contains $key) {
        $id = [guid]::Empty
        if (-not [guid]::TryParse([string]$config[$key], [ref]$id) -or $id -eq [guid]::Empty) {
            throw "Invalid GUID: $key"
        }
    }
}
if (($GitHub -or $Dependabot) -and [string]$config.GitHubRepository -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') {
    throw 'GitHubRepository must be owner/repository.'
}
if (($Bicep -or $GitHub) -and [string]$config.SecretNamePrefix -notmatch '^[a-z0-9][a-z0-9-]*[a-z0-9]$') {
    throw 'SecretNamePrefix must be a lowercase Key Vault-compatible prefix.'
}

$parameters = [ordered]@{
    location = $config.Location
    centralResourceGroupName = $config.CentralResourceGroupName
    appResourceGroupName = $config.AppResourceGroupName
    functionAppName = $config.FunctionAppName
    appServicePlanName = $config.AppServicePlanName
    keyVaultName = $config.KeyVaultName
    applicationInsightsName = $config.ApplicationInsightsName
    cosmosDbDatabaseName = $config.CosmosDbDatabaseName
    cosmosDbContainerName = $config.CosmosDbContainerName
    stravaAdminAthleteId = $config.StravaAdminAthleteId
    stravaClientId = $config.StravaClientId
    stravaEventQueueName = $config.StravaEventQueueName
    stravaSubscriptionId = $config.StravaSubscriptionId
    azureWebJobsStorageSecretName = $secretNames.AzureWebJobsStorageSecretName
    cosmosDbConnectionSecretName = $secretNames.CosmosDbConnectionSecretName
    stravaQueueStorageSecretName = $secretNames.StravaQueueStorageSecretName
    stravaClientSecretName = $secretNames.StravaClientSecretName
}

function Invoke-InputCommand {
    param([string]$Label, [string]$InputText, [string]$Executable, [string[]]$CommandArgs)
    try {
        $null = $InputText | & $Executable @CommandArgs 2>&1
    } catch {
        throw "$Label failed; no native output displayed."
    }
    if ($LASTEXITCODE -ne 0) {
        throw "$Label failed (exit $LASTEXITCODE); no native output displayed."
    }
}

function Invoke-QuietCommand {
    param([string]$Label, [string]$Executable, [string[]]$CommandArgs)
    try {
        $null = & $Executable @CommandArgs 2>&1
    } catch {
        throw "$Label failed; no native output displayed."
    }
    if ($LASTEXITCODE -ne 0) {
        throw "$Label failed (exit $LASTEXITCODE); no native output displayed."
    }
}

function Invoke-ReadJsonCommand {
    param([string]$Label, [string]$Executable, [string[]]$CommandArgs)
    try {
        $result = & $Executable @CommandArgs 2>&1
    } catch {
        throw "$Label failed; no native output displayed."
    }
    if ($LASTEXITCODE -ne 0) {
        throw "$Label failed (exit $LASTEXITCODE); no native output displayed."
    }
    try {
        return ($result | Out-String | ConvertFrom-Json)
    } catch {
        throw "$Label returned invalid output."
    }
}

$projectPath = Join-Path $root 'Bergfest-Webhook\Bergfest-Webhook.csproj'
if ($Secrets -and -not (Test-Path -LiteralPath $projectPath -PathType Leaf)) {
    throw 'The Bergfest-Webhook project was not found.'
}
foreach ($tool in @(
    @{ Selected = $Secrets; Name = 'dotnet' },
    @{ Selected = $KeyVault; Name = 'az' },
    @{ Selected = ($GitHub -or $Dependabot); Name = 'gh' }
)) {
    if ($tool.Selected -and -not (Get-Command $tool.Name -ErrorAction SilentlyContinue)) {
        throw "Required command not found: $($tool.Name)"
    }
}

if (-not $WhatIfPreference) {
    if ($KeyVault) {
        $vault = Invoke-ReadJsonCommand 'Key Vault target validation' 'az' @(
            'keyvault', 'show', '--subscription', $config.SubscriptionId,
            '--name', $config.KeyVaultName, '--output', 'json', '--only-show-errors'
        )
        $expectedId = "/subscriptions/$($config.SubscriptionId)/resourceGroups/$($config.CentralResourceGroupName)/providers/Microsoft.KeyVault/vaults/$($config.KeyVaultName)"
        if ([string]$vault.id -ine $expectedId) {
            throw 'Key Vault does not belong to the configured subscription and central resource group.'
        }
    }
    if ($GitHub -or $Dependabot) {
        $repository = Invoke-ReadJsonCommand 'GitHub target validation' 'gh' @(
            'repo', 'view', $config.GitHubRepository, '--json', 'nameWithOwner'
        )
        if ([string]$repository.nameWithOwner -ine [string]$config.GitHubRepository) {
            throw 'GitHub repository does not match the configured target.'
        }
    }
}

if ($Secrets -and $PSCmdlet.ShouldProcess('Bergfest-Webhook user secrets', 'Merge runtime configuration')) {
    $values = [ordered]@{
        AzureWebJobsStorage = $config.AzureWebJobsStorageConnectionString
        COSMOS_DB_CONNECTION_STRING = $config.CosmosDbConnectionString
        COSMOS_DB_DATABASE = $config.CosmosDbDatabaseName
        COSMOS_DB_CONTAINER = $config.CosmosDbContainerName
        STRAVA_ADMIN_ATHLETE_ID = $config.StravaAdminAthleteId
        STRAVA_CLIENT_ID = $config.StravaClientId
        STRAVA_CLIENT_SECRET = $config.StravaClientSecret
        STRAVA_EVENT_QUEUE = $config.StravaEventQueueName
        STRAVA_EVENT_QUEUE_ACCOUNT = $config.StravaEventQueueStorageConnectionString
        STRAVA_SUBSCRIPTION_ID = $config.StravaSubscriptionId
    }
    Invoke-InputCommand 'Setting webhook user secrets' ($values | ConvertTo-Json -Compress) 'dotnet' @(
        'user-secrets', 'set', '--project', $projectPath
    )
}

if ($KeyVault -and $PSCmdlet.ShouldProcess("vault $($config.KeyVaultName)", 'Set Bergfest runtime secrets')) {
    $directory = Join-Path $root ('.setup-secrets-' + [guid]::NewGuid().ToString('N'))
    try {
        $null = New-Item -ItemType Directory -Path $directory
        if ($env:OS -eq 'Windows_NT') {
            $acl = Get-Acl -LiteralPath $directory
            $acl.SetAccessRuleProtection($true, $false)
            $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
            $rule = New-Object System.Security.AccessControl.FileSystemAccessRule(
                $identity, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow'
            )
            $acl.SetAccessRule($rule)
            Set-Acl -LiteralPath $directory -AclObject $acl
        } else {
            Invoke-QuietCommand 'Protecting secret directory' 'chmod' @('700', $directory)
        }
        foreach ($entry in $secretValues.GetEnumerator()) {
            $file = Join-Path $directory 'value'
            [IO.File]::WriteAllText(
                $file, [string]$entry.Value, (New-Object System.Text.UTF8Encoding($false))
            )
            Invoke-QuietCommand "Setting Key Vault secret $($entry.Key)" 'az' @(
                'keyvault', 'secret', 'set', '--subscription', $config.SubscriptionId,
                '--vault-name', $config.KeyVaultName, '--name', $entry.Key,
                '--file', $file, '--encoding', 'utf-8', '--output', 'none', '--only-show-errors'
            )
            Remove-Item -LiteralPath $file -Force
        }
    } finally {
        if (Test-Path -LiteralPath $directory) {
            Remove-Item -LiteralPath $directory -Recurse -Force
        }
    }
}

if ($Bicep -and $PSCmdlet.ShouldProcess('infra/main.local.bicepparam', 'Generate local Bicep parameters')) {
    $lines = @("using './main.bicep'", '')
    foreach ($entry in $parameters.GetEnumerator()) {
        $value = "'" + ([string]$entry.Value).Replace('\', '\\').Replace("'", "\'") + "'"
        $lines += "param $($entry.Key) = $value"
    }
    [IO.File]::WriteAllLines(
        (Join-Path $root 'infra\main.local.bicepparam'),
        $lines,
        (New-Object System.Text.UTF8Encoding($false))
    )
}

if ($GitHub -and $PSCmdlet.ShouldProcess("repository $($config.GitHubRepository)", 'Set Actions OIDC and deployment configuration')) {
    $deploymentConfig = [ordered]@{
        subscriptionId = $config.SubscriptionId
        tenantId = $config.TenantId
        appResourceGroupName = $config.AppResourceGroupName
        functionAppName = $config.FunctionAppName
        parameters = $parameters
    }
    $githubValues = [ordered]@{
        BERGFEST_AZURE_CLIENT_ID = $config.AzureDeploymentClientId
        BERGFEST_AZURE_TENANT_ID = $config.TenantId
        BERGFEST_AZURE_SUBSCRIPTION_ID = $config.SubscriptionId
        BERGFEST_DEPLOYMENT_CONFIG = ($deploymentConfig | ConvertTo-Json -Depth 4 -Compress)
    }
    foreach ($entry in $githubValues.GetEnumerator()) {
        Invoke-InputCommand "Setting GitHub secret $($entry.Key)" ([string]$entry.Value) 'gh' @(
            'secret', 'set', $entry.Key, '--repo', $config.GitHubRepository, '--app', 'actions'
        )
    }
}

if ($Dependabot -and $PSCmdlet.ShouldProcess("repository $($config.GitHubRepository)", 'Allow Dependabot preview deployments')) {
    Invoke-InputCommand 'Setting Dependabot Static Web App deployment secret' ([string]$config.StaticWebAppDeploymentToken) 'gh' @(
        'secret', 'set', 'AZURE_STATIC_WEB_APPS_API_TOKEN_CALM_SEA_07C127C03',
        '--repo', $config.GitHubRepository, '--app', 'dependabot'
    )
}

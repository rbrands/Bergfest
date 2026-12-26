[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param()

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Set-StrictMode -Version Latest

$configPath = Join-Path $PSScriptRoot 'config.ps1'
if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
    throw 'Copy config.example.ps1 to config.ps1 and complete the Strava settings.'
}
. $configPath
if ($config -isnot [System.Collections.IDictionary]) {
    throw 'config.ps1 must define a $config hashtable.'
}
foreach ($key in @('SubscriptionId', 'AppResourceGroupName', 'FunctionAppName', 'StravaSubscriptionId', 'GitHubRepository')) {
    $value = if ($config.Contains($key)) { [string]$config[$key] } else { '' }
    if ([string]::IsNullOrWhiteSpace($value) -or
        $value -match '__[A-Za-z0-9_]+__|<[^>]+>|\r|\n') {
        throw "Missing or placeholder configuration: $key"
    }
}
if ([string]$config.StravaSubscriptionId -notmatch '^[1-9][0-9]*$' -or
    [string]$config.FunctionAppName -notmatch '^[A-Za-z0-9-]+$') {
    throw 'Invalid StravaSubscriptionId or FunctionAppName in config.ps1.'
}
foreach ($tool in @('az', 'gh')) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "Required command not found: $tool"
    }
}

$callback = "https://$($config.FunctionAppName).azurewebsites.net/api/StravaWebhook"
$existing = @(& (Join-Path $PSScriptRoot 'Get-StravaWebhookSubscriptions.ps1'))
if ($existing.Count -ne 1 -or [string]$existing[0].id -cne [string]$config.StravaSubscriptionId -or
    [string]$existing[0].callback_url -ine $callback) {
    throw 'The configured ID and production callback do not match the active Strava subscription; no settings were changed.'
}

function Invoke-AzCommand {
    param([string]$Label, [string[]]$CommandArgs)
    try {
        $null = & az @CommandArgs 2>&1
    } catch {
        throw "$Label failed. Check Azure login, permissions and the configured target."
    }
    if ($LASTEXITCODE -ne 0) {
        throw "$Label failed (exit $LASTEXITCODE). Check Azure login, permissions and the configured target."
    }
}

function Get-SubscriptionSetting {
    param([string]$Label, [string[]]$Target)
    try {
        $result = & az functionapp config appsettings list @Target `
            --query "[?name=='STRAVA_SUBSCRIPTION_ID'].{value:value,slotSetting:slotSetting} | [0]" `
            --output json --only-show-errors 2>&1
        if ($LASTEXITCODE -ne 0) {
            throw 'Azure CLI failed.'
        }
        $setting = ($result | Out-String | ConvertFrom-Json)
        if ($null -eq $setting -or $null -eq $setting.PSObject.Properties['value'] -or
            $null -eq $setting.PSObject.Properties['slotSetting']) {
            throw 'Setting not found.'
        }
        return $setting
    } catch {
        throw "$Label subscription setting could not be read. Check Azure login, permissions and the configured target."
    }
}

$target = @(
    '--subscription', [string]$config.SubscriptionId,
    '--resource-group', [string]$config.AppResourceGroupName,
    '--name', [string]$config.FunctionAppName
)
Invoke-AzCommand 'Production app validation' (@('functionapp', 'show') + $target + @('--output', 'none', '--only-show-errors'))
Invoke-AzCommand 'Staging app validation' (@('functionapp', 'show') + $target + @('--slot', 'staging', '--output', 'none', '--only-show-errors'))
$productionSetting = Get-SubscriptionSetting 'Production' $target
$stagingTarget = $target + @('--slot', 'staging')
$stagingSetting = Get-SubscriptionSetting 'Staging' $stagingTarget
if ($productionSetting.slotSetting -ne $false -or $stagingSetting.slotSetting -ne $false) {
    throw 'STRAVA_SUBSCRIPTION_ID is unexpectedly slot-sticky; no settings were changed.'
}
try {
    $repositoryJson = & gh repo view $config.GitHubRepository --json nameWithOwner 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw 'GitHub CLI failed.'
    }
    $repository = ($repositoryJson | Out-String | ConvertFrom-Json)
    if ([string]$repository.nameWithOwner -ine [string]$config.GitHubRepository) {
        throw 'Repository mismatch.'
    }
} catch {
    throw 'GitHub repository validation failed. Check GitHub login, permissions and GitHubRepository in config.ps1.'
}
& (Join-Path $PSScriptRoot 'setup.ps1') -GitHub -Bicep -WhatIf

if (-not $PSCmdlet.ShouldProcess(
    "$($config.FunctionAppName) production, staging and $($config.GitHubRepository)",
    "Set Strava subscription ID $($config.StravaSubscriptionId) and update deployment configuration")) {
    return
}

$setting = "STRAVA_SUBSCRIPTION_ID=$($config.StravaSubscriptionId)"
Invoke-AzCommand 'Production setting update' (@('functionapp', 'config', 'appsettings', 'set') + $target +
    @('--settings', $setting, '--output', 'none', '--only-show-errors'))
if ([string](Get-SubscriptionSetting 'Production' $target).value -cne [string]$config.StravaSubscriptionId) {
    throw 'Production subscription ID verification failed. Fix the issue and rerun this script.'
}
Write-Host 'Updated production subscription ID.'
Invoke-AzCommand 'Staging setting update' (@('functionapp', 'config', 'appsettings', 'set') + $target +
    @('--slot', 'staging', '--settings', $setting, '--output', 'none', '--only-show-errors'))
if ([string](Get-SubscriptionSetting 'Staging' $stagingTarget).value -cne [string]$config.StravaSubscriptionId) {
    throw 'Staging subscription ID verification failed. Fix the issue and rerun this script.'
}
Write-Host 'Updated staging subscription ID.'

& (Join-Path $PSScriptRoot 'setup.ps1') -GitHub -Bicep -Confirm:$false
Write-Host 'Updated GitHub deployment configuration and local Bicep parameters.'

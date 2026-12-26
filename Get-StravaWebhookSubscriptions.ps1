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
foreach ($key in @('StravaClientId', 'StravaClientSecret')) {
    $value = if ($config.Contains($key)) { [string]$config[$key] } else { '' }
    if ([string]::IsNullOrWhiteSpace($value) -or
        $value -match '__[A-Za-z0-9_]+__|<[^>]+>|\r|\n') {
        throw "Missing or placeholder configuration: $key"
    }
}

$client = [Uri]::EscapeDataString([string]$config.StravaClientId)
$secret = [Uri]::EscapeDataString([string]$config.StravaClientSecret)
$uri = 'https://www.strava.com/api/v3/push_subscriptions'

try {
    $subscriptions = Invoke-RestMethod -Uri "${uri}?client_id=$client&client_secret=$secret" `
        -TimeoutSec 30 -Verbose:$false -Debug:$false
} catch {
    $response = $_.Exception.PSObject.Properties['Response']
    if ($null -ne $response -and $null -ne $response.Value) {
        $status = $response.Value.PSObject.Properties['StatusCode']
        if ($null -ne $status -and $null -ne $status.Value) {
            throw "Strava subscription request failed (HTTP $([int]$status.Value)). Check the configured credentials."
        }
    }
    throw 'Strava subscription request failed. Check the connection and configuration; details are suppressed to protect credentials.'
}

if ($null -eq $subscriptions -or @($subscriptions).Count -eq 0) {
    Write-Host 'No Strava webhook subscriptions found for the configured application.'
    return
}

foreach ($subscription in $subscriptions) {
    if ($null -eq $subscription.PSObject.Properties['id'] -or
        $null -eq $subscription.PSObject.Properties['callback_url']) {
        throw 'Strava returned an unexpected subscription response.'
    }
    $subscription | Select-Object id, callback_url
}

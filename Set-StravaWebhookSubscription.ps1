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
foreach ($key in @('StravaClientId', 'StravaClientSecret', 'StravaSubscriptionId', 'FunctionAppName')) {
    $value = if ($config.Contains($key)) { [string]$config[$key] } else { '' }
    if ([string]::IsNullOrWhiteSpace($value) -or
        $value -match '__[A-Za-z0-9_]+__|<[^>]+>|\r|\n') {
        throw "Missing or placeholder configuration: $key"
    }
}
if ([string]$config.FunctionAppName -notmatch '^[A-Za-z0-9-]+$') {
    throw 'Invalid FunctionAppName in config.ps1.'
}

$constants = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'Bergfest-Webhook\Utils\Constants.cs')
$matches = [regex]::Matches($constants, '\bSTRAVA_WEBHOOK_VERIFY_TOKEN\s*=\s*"([^"\\]+)"\s*;')
if ($matches.Count -ne 1) {
    throw 'Could not identify the webhook verification token in Constants.cs.'
}
$verifyToken = $matches[0].Groups[1].Value
$callback = "https://$($config.FunctionAppName).azurewebsites.net/api/StravaWebhook"
$challenge = [guid]::NewGuid().ToString('N')
$tokenEncoded = [Uri]::EscapeDataString($verifyToken)
$validationUri = "${callback}?hub.mode=subscribe&hub.verify_token=$tokenEncoded&hub.challenge=$challenge"
try {
    $response = Invoke-WebRequest -Uri $validationUri -TimeoutSec 10 -UseBasicParsing `
        -Verbose:$false -Debug:$false
    $contentType = ([string]$response.Headers['Content-Type'] -split ';')[0].Trim()
    $body = $response.Content | ConvertFrom-Json
    $challengeProperty = $body.PSObject.Properties['hub.challenge']
    if ($response.StatusCode -ne 200 -or $contentType -ine 'application/json' -or
        $null -eq $challengeProperty -or [string]$challengeProperty.Value -cne $challenge) {
        throw 'Invalid validation response.'
    }
} catch {
    throw 'Production webhook validation failed. Check the deployed callback before changing the subscription.'
}

$existing = @(& (Join-Path $PSScriptRoot 'Get-StravaWebhookSubscriptions.ps1'))
if ($existing.Count -gt 1) {
    throw 'More than one subscription was returned; no changes were made.'
}
if ($existing.Count -eq 1) {
    $existingId = [string]$existing[0].id
    if ($existingId -notmatch '^[1-9][0-9]*$') {
        throw 'Strava returned an invalid subscription ID; no changes were made.'
    }
    if ([string]$existing[0].callback_url -ieq $callback) {
        Write-Host "The production callback is already registered with subscription ID $existingId."
        Write-Host 'Set StravaSubscriptionId in config.ps1 to this ID and run Update-StravaWebhookSettings.ps1.'
        return
    }
    if ($existingId -cne [string]$config.StravaSubscriptionId) {
        throw 'The existing subscription ID does not match config.ps1; no changes were made.'
    }
    $action = "Delete subscription $existingId and register $callback"
} else {
    $action = "Register $callback"
}

if (-not $PSCmdlet.ShouldProcess('Strava webhook subscription', $action)) {
    return
}

$uri = 'https://www.strava.com/api/v3/push_subscriptions'
$client = [Uri]::EscapeDataString([string]$config.StravaClientId)
$secret = [Uri]::EscapeDataString([string]$config.StravaClientSecret)
if ($existing.Count -eq 1) {
    try {
        $null = Invoke-RestMethod -Method Delete `
            -Uri "${uri}/${existingId}?client_id=$client&client_secret=$secret" `
            -TimeoutSec 30 -Verbose:$false -Debug:$false
    } catch {
        throw 'Deleting the old subscription failed or its outcome is unknown. Run Get-StravaWebhookSubscriptions.ps1 before retrying.'
    }
    Write-Host "Deleted subscription $existingId."
}

try {
    $created = Invoke-RestMethod -Method Post -Uri $uri -Body @{
        client_id = [string]$config.StravaClientId
        client_secret = [string]$config.StravaClientSecret
        callback_url = $callback
        verify_token = $verifyToken
    } -TimeoutSec 30 -Verbose:$false -Debug:$false
} catch {
    throw 'Registration failed or its outcome is unknown. Run Get-StravaWebhookSubscriptions.ps1 before retrying; events may not be delivered.'
}
if ($null -eq $created -or $null -eq $created.PSObject.Properties['id'] -or
    [string]$created.id -notmatch '^[1-9][0-9]*$') {
    throw 'Strava returned an unexpected registration response. Run Get-StravaWebhookSubscriptions.ps1 before retrying.'
}

Write-Host "Registered subscription ID $($created.id) for $callback."
Write-Host 'Set StravaSubscriptionId in config.ps1 to this ID and run Update-StravaWebhookSettings.ps1 immediately.'

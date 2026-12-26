$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$testDirectory = Join-Path ([IO.Path]::GetTempPath()) ('bergfest-setup-test-' + [guid]::NewGuid().ToString('N'))
$testState = [pscustomobject]@{
    Calls = [System.Collections.Generic.List[object]]::new()
    Input = ''
    ExitCode = 0
}

function gh {
    $testState.Calls.Add(@($args))
    if ($args[0] -eq 'repo') {
        $global:LASTEXITCODE = 0
        '{"nameWithOwner":"rbrands/Bergfest"}'
    } elseif ($args[0] -eq 'secret') {
        $testState.Input = ($input | Out-String).Trim()
        $global:LASTEXITCODE = $testState.ExitCode
    } else {
        throw 'Unexpected gh invocation.'
    }
}

try {
    $null = New-Item -ItemType Directory -Path $testDirectory
    Copy-Item -LiteralPath (Join-Path $root 'setup.ps1') -Destination $testDirectory
    $config = Get-Content -LiteralPath (Join-Path $root 'config.example.ps1') -Raw
    $config = $config.Replace('__STATIC_WEB_APP_DEPLOYMENT_TOKEN__', 'test-deployment-token')
    Set-Content -LiteralPath (Join-Path $testDirectory 'config.ps1') -Value $config
    $setup = Join-Path $testDirectory 'setup.ps1'

    $null = & $setup -Dependabot -WhatIf
    if ($testState.Calls.Count -ne 0) {
        throw 'WhatIf must not call gh.'
    }

    & $setup -Dependabot
    if ($testState.Calls.Count -ne 2 -or
        ($testState.Calls[1] -join ' ') -ne 'secret set AZURE_STATIC_WEB_APPS_API_TOKEN_CALM_SEA_07C127C03 --repo rbrands/Bergfest --app dependabot' -or
        $testState.Input -ne 'test-deployment-token') {
        throw 'Dependabot secret was not sent to the expected repository and application.'
    }

    $testState.ExitCode = 1
    $failed = $false
    try {
        & $setup -Dependabot
    } catch {
        $failed = $_.Exception.Message -match 'Setting Dependabot Static Web App deployment secret failed'
    }
    if (-not $failed) {
        throw 'A failed gh secret command must fail setup.'
    }

    $config = $config.Replace('test-deployment-token', '__STATIC_WEB_APP_DEPLOYMENT_TOKEN__')
    Set-Content -LiteralPath (Join-Path $testDirectory 'config.ps1') -Value $config
    $testState.Calls.Clear()
    $failed = $false
    try {
        & $setup -Dependabot -WhatIf
    } catch {
        $failed = $_.Exception.Message -match 'Missing or placeholder configuration: StaticWebAppDeploymentToken'
    }
    if (-not $failed -or $testState.Calls.Count -ne 0) {
        throw 'A missing token must fail validation before calling gh.'
    }
    Write-Output 'Dependabot setup tests passed.'
} finally {
    if (Test-Path -LiteralPath $testDirectory) {
        Remove-Item -LiteralPath $testDirectory -Recurse -Force
    }
}

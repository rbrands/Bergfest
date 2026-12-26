# Azure Deployment Plan

> **Status:** Deployed

Generated: 2026-12-12

## 1. Project Overview

**Goal:** Deploy only the Bergfest webhook infrastructure: a .NET 10 Linux
Function App and one `staging` slot on the existing shared App Service Plan,
plus managed-identity access to four existing Key Vault secrets.

**Path:** Modify existing project

## 2. Requirements

| Attribute | Value |
|-----------|-------|
| Classification | Production |
| Scale | Small, one Function App and one deployment slot |
| Budget | Cost-optimized by reusing the shared P1v4 App Service Plan |
| Subscription | `brands-advisory` (`0f519ca8-54a4-48dd-aed5-15ead4e378a1`) |
| Location | `germanywestcentral` |
| Application resource group | `rg-bergfest` |
| Central resource group | `rg-brands-advisory-central` |

The previously mismatched values were corrected to
`AppResourceGroupName = 'rg-bergfest'` and
`Location = 'germanywestcentral'` before validation. The user confirmed the
subscription and both corrections.

## 3. Components Detected

| Component | Type | Technology | Path |
|-----------|------|------------|------|
| Bergfest Webhook | Worker | .NET 10 isolated Azure Functions | `Bergfest-Webhook\` |
| Infrastructure | IaC | Bicep modules | `infra\main.bicep` |
| Runtime configuration | Configuration | PowerShell | `config.ps1`, `setup.ps1` |
| CI deployment | Workflow | GitHub Actions OIDC | `.github\workflows\bergfest-*.yml` |

## 4. Recipe Selection

**Selected:** Bicep

**Rationale:** The repository already contains standalone Bicep templates,
local parameter generation, validation commands, and a GitHub deployment
workflow. Direct `az deployment group` execution matches the existing design
without introducing AZD configuration.

## 5. Architecture

**Stack:** Azure Functions on an existing shared App Service Plan

### Service Mapping

| Component | Azure Service | SKU |
|-----------|---------------|-----|
| Webhook production site | Azure Function App on Linux | Existing P1v4 plan |
| Webhook staging site | App Service deployment slot `staging` | Inherited P1v4 |
| Runtime secrets | Existing Azure Key Vault | Existing |
| Monitoring | Existing Application Insights | Existing |

### Supporting Services

| Service | Purpose |
|---------|---------|
| Key Vault | Four runtime connection strings/secrets through Key Vault references |
| Managed Identity | Secret access for production and staging identities |
| Existing App Service Plan | Shared compute in `rg-brands-advisory-central` |
| Existing Application Insights | Centralized webhook telemetry |

The deployment does not create or modify the App Service Plan, Key Vault,
Application Insights, Cosmos DB, Storage Account, or Strava configuration.

### Role Assignment Verification

- Status: Verified
- Identities checked: Function App system-assigned identity and staging-slot
  system-assigned identity
- Roles confirmed: `Key Vault Secrets User` on each of the four
  Bergfest-specific secrets
- Least privilege: assignments are secret-scoped, not vault- or
  resource-group-scoped
- Issues: None. Cosmos DB, Queue Storage, and Functions storage are accessed
  through connection strings held in Key Vault, so no additional managed
  identity data-plane roles are required.

## 6. Provisioning Limit Checklist

Quota CLI does not expose Microsoft.Web limits, so App Service values below
come from the live resource inventory and the published Azure service limits.

| Resource Type | Number to Deploy | Total After Deployment | Limit/Quota | Notes |
|---------------|------------------|------------------------|-------------|-------|
| Microsoft.Web/sites | 1 | 1 on the plan | Unlimited for P1v4, subject to physical CPU/memory capacity | Live inventory found 0 existing apps on `plan-brands-advisory`; 1 worker currently configured |
| Microsoft.Web/sites/slots | 1 | 1 for this app | 20 staging slots per app on Premium v1-v4 | Target Function App does not exist yet; published App Service limit |
| Microsoft.Authorization/roleAssignments | 8 | 74 subscription-wide | 4,000 per subscription | 66 existing assignments verified live; 4 secrets for production plus 4 for staging |
| Microsoft.AppService/serverfarms | 0 | 1 existing plan reused | 100 Premium plans per resource group | Existing P1v4 plan is reused; no new plan is deployed |

**Status:** All planned resources are within documented service limits.

The signed-in deployer has Owner at subscription scope and Key Vault Secrets
Officer on the target vault. The GitHub OIDC service principal has Contributor
on both resource groups and User Access Administrator on `rg-bergfest`.
On the central Key Vault, it has conditional User Access Administrator
assignments on the four Bergfest secrets only. The conditions allow assigning
or removing only the `Key Vault Secrets User` role. Infrastructure deployment
with these narrowed assignments has not yet been verified.

## 7. Execution Checklist

### Phase 1: Planning

- [x] Analyze workspace
- [x] Gather requirements
- [x] Confirm live subscription context
- [x] Prepare resource inventory
- [x] Fetch quotas and validate capacity
- [x] Scan codebase
- [x] Select recipe
- [x] Plan architecture
- [x] User approved this plan and the two configuration corrections

### Phase 2: Execution

- [x] Correct `config.ps1` resource group and location
- [x] Generate local Bicep parameters with `.\setup.ps1 -Bicep`
- [x] Upload the four configured runtime secrets with `.\setup.ps1 -KeyVault`
- [x] Build and validate Bicep
- [x] Update plan status to **Ready for Validation**
- [x] Invoke azure-validate

### Phase 3: Validation

- [x] Plan status is Ready for Validation
- [x] `az bicep build` passes
- [x] Resource-group deployment validation passes
- [x] What-if output has been reviewed and contains no deletion; nested
  deployments are short-circuited until managed-identity outputs exist
- [x] Core Validation (CLI, auth, build, validate, what-if) passes with the
  shared `validate-deployment.ps1` helper
- [x] Bicep linting passes
- [x] Azure Policy validation passes; inherited policies use audit effects
- [x] Record validation proof
- [x] Update plan status to Validated

### Phase 4: Deployment

- [x] Invoke azure-deploy
- [x] Deploy `infra\main.bicep` to `rg-bergfest`
- [x] Verify Function App, staging slot, identities, and RBAC
- [x] Report deployed endpoint URLs
- [x] Update plan status to Deployed

Post-deployment correction: the initial successful deployment exposed an
incorrect `stagingUrl` output caused by the AVM slot module's internal
deployment name. `function-app.bicep` now derives the slot name from the live
slot resource ID. The correction was revalidated and successfully redeployed;
the final deployment output now reports the live staging hostname.

## 8. Validation Proof

| Check | Command Run | Result | Timestamp |
|-------|-------------|--------|-----------|
| Core deployment validation | `validate-deployment.ps1 -Scope group -ResourceGroup rg-bergfest -Template .\infra\main.bicep -Parameters .\infra\main.local.bicepparam -Subscription 0f519ca8-54a4-48dd-aed5-15ead4e378a1` | Pass: CLI, authentication, Bicep build, ARM validate, and what-if | 2026-12-12T21:39:52+01:00 |
| Bicep lint | `az bicep lint --file .\infra\main.bicep --only-show-errors` | Pass with no findings | 2026-12-12T21:39:52+01:00 |
| Structured what-if | `az deployment group what-if ... --result-format ResourceIdOnly --no-pretty-print --output json` | Pass; status Succeeded and no Delete change reported. Three nested deployments reported `NestedDeploymentShortCircuited` because principal IDs are unresolved until deployment. | 2026-12-12T21:39:52+01:00 |
| Azure Policy | `az policy assignment list` plus review of the inherited `SecurityCenterBuiltIn` initiative's Function App rules | Pass: no group-specific policy assignments; inherited App Service controls use Audit defaults, with no deployment-blocking Deny effect | 2026-12-12T21:39:52+01:00 |
| Webhook build and tests | `dotnet test .\Bergfest-Webhook.Tests\Bergfest-Webhook.Tests.csproj --configuration Release` | Pass: 5 tests; one existing NU1903 warning for `System.Text.Json` 6.0.7 | 2026-12-12T21:39:52+01:00 |
| Corrected staging URL validation | `validate-deployment.ps1 -Scope group -ResourceGroup rg-bergfest ...` and `az bicep lint --file .\infra\main.bicep --only-show-errors` | Pass: corrected output compiles, validates, what-ifs without deletes, and lints cleanly | 2026-12-12T22:00:22+01:00 |
| Post-correction webhook tests | `dotnet test .\Bergfest-Webhook.Tests\Bergfest-Webhook.Tests.csproj --configuration Release --no-restore` | Pass: 5 tests; existing NU1903 warning remains | 2026-12-12T22:00:22+01:00 |

## 9. Deployment Verification

- Deployment: `bergfest-webhook-infrastructure`
- Provisioning state: `Succeeded`
- Mode: Incremental
- Function App: Running on the shared
  `plan-brands-advisory` P1v4 plan
- Staging slot: Running
- Runtime: `DOTNET-ISOLATED|10.0`
- Security settings: HTTPS-only, TLS 1.2, FTPS disabled, system-assigned
  identity on both sites
- Key Vault references: four references configured on production and staging
- Endpoint check: HTTP 200 from both fully-qualified hosts

### Live Role Verification

- Command: `az role assignment list --assignee-object-id <principal-id> --all`
- Production identity `9ae4bd7b-fd54-4081-beac-dae359342325`:
  `Key Vault Secrets User` on all four Bergfest-specific secrets ✅
- Staging identity `fb1b9961-d118-4817-aa33-73d3f6620eda`:
  `Key Vault Secrets User` on all four Bergfest-specific secrets ✅
- Status: Pass

## 10. Files to Use

| File | Purpose | Status |
|------|---------|--------|
| `.azure\deployment-plan.md` | Deployment source of truth | Present |
| `config.ps1` | Local configuration source | Confirmed and corrected |
| `infra\main.bicep` | Infrastructure template | Present |
| `infra\modules\function-app.bicep` | Function App and staging slot | Present |
| `infra\modules\key-vault-rbac.bicep` | Secret-scoped managed identity RBAC | Present |
| `setup.ps1` | Secret and parameter generation | Present |

## 11. Next Steps

> Current: Infrastructure deployment complete.

1. Deploy the webhook application package to the `staging` slot through the
   existing GitHub Actions workflow.
2. Validate `/api/GetVersion` and `/api/StravaWebhook`, then promote after
   operational review.

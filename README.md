# Bergfest

Bergfest is a tool to analyze segments on [Strava](https://www.strava.com) for competetive riding. It uses the [Strava API](https://developers.strava.com/) and follows the [Strava API Agreement](https://www.strava.com/legal/api) and the [Strava Brand Guidelines](https://developers.strava.com/guidelines).

Bergfest is a [Azure Static Web App](https://learn.microsoft.com/en-us/azure/static-web-apps/overview) with [Blazor](https://blazor.net) as client technology. As starting point the [template](https://github.com/staticwebdev/blazor-starter) is used. 

## Architecture

The following diagram shows the overall architecture:

![Architecture](/docs/Bergfest.drawio.png)

## Solution Structure

- **Client**: The Blazor WebAssembly application
- **Api**: The C# Azure Functions API, which the Blazor application will call
- **Shared**: A C# class library with a shared data model between the Blazor and Functions application
- **Bergfest-Webhook**: A C# Azure Functions API, essentially with the Webhook to be called by Strava
- **BackenLibrary**: Repositories (like access to Cosmos DB) to be used by "Api" and "Bergfest-Webhook"

## Webhook development

The Blazor client, `BackendLibrary`, and both Azure Functions APIs target .NET 10. The APIs use the Azure Functions isolated worker model. `Shared` targets .NET Standard 2.0.

The Functions SDK generates a separate `WorkerExtensions` project targeting .NET 8 for the Functions host. Its target framework is controlled by the SDK and is independent of the .NET 10 application worker; do not override it.

For local Static Web App development, copy `Api/local.settings.example.json` to `Api/local.settings.json`, configure the application settings listed below, and use Azure Functions Core Tools v4 with `FUNCTIONS_WORKER_RUNTIME` set to `dotnet-isolated`. The Static Web Apps workflow publishes the client and API with the .NET 10 SDK before deploying them.

Use the .NET 10 SDK to build and test the webhook:

```powershell
dotnet test .\Bergfest-Webhook.Tests\Bergfest-Webhook.Tests.csproj
dotnet publish .\Bergfest-Webhook\Bergfest-Webhook.csproj --configuration Release --output .\publish\Bergfest-Webhook
```

For local execution, provide the same application settings as below and run the project with Azure Functions Core Tools. The worker runtime must be configured as `dotnet-isolated`.

The means to operate Bergfest you need: 
- Azure Static Web App - Free Tier is good enough.
- Cosmos DB - Free Tier is good enough.
- Azure Functions - To be checked: Fee tier (consumption based). Otherwise App Service based.
- Storage Account - Event Queue for Strava Webhook and blob storage for image upload.

## Deploy to Azure Static Web Apps and Azure Functions

This application can be deployed to [Azure Static Web Apps](https://docs.microsoft.com/azure/static-web-apps), to learn how, check out [our quickstart guide](https://aka.ms/blazor-swa/quickstart).
The following application settings have to be set (in Api and Bergfest-Webhook):
- **COSMOS_DB_CONNECTION_STRING**: Connection string to access Cosmos DB database
- **COSMOS_DB_CONTAINER**: Container to be used, e.g. "bergfest"
- **COSMOS_DB_DATABASE**: Database in Cosmos DB
- **STRAVA_ADMIN_ATHLETE_ID**: Strava ID of a athlete to be used for administrative tasks as creating segments
- **STRAVA_CLIENT_ID**: Strava client id for the application
- **STRAVA_CLIENT_SECRET**: Client secret
- **STRAVA_EVENT_QUEUE**: Name of event queue, e.g. "stravaeventqueue"
- **STRAVA_EVENT_QUEUE_ACCOUNT**: Connections string to access event queue

The following application settings are needed in addition to the settings above for the Static Web App.
- **BLOB_ACCOUNT**: Name of blob storage account to store uploaded images
- **BLOB_KEY**: Key to access blob account
- **BLOB_URI**: URI for storage account

The Webhook has to be installed as Azure Functions App.
The following application settings are needed for the WebHook Azure Function (in addition to the settings above)
- **STRAVA_SUBSCRIPTION_ID**: The id received if registering the webhook with Strava.
For Strava-Webhooks see: [Webhook Events API](https://developers.strava.com/docs/webhooks/).

To list the Strava application's current webhook subscriptions without changing
them, fill in `StravaClientId` and `StravaClientSecret` in the ignored
`config.ps1`, then run:

```powershell
.\Get-StravaWebhookSubscriptions.ps1
```

The script shows each subscription's ID and callback URL, or reports that no
subscriptions were found. Keep `config.ps1` private.

To move the subscription to the configured production Function App:

1. Deploy and swap the webhook first. Make sure `StravaSubscriptionId` in
   `config.ps1` is the currently active ID. Preview, then run:

   ```powershell
   .\Set-StravaWebhookSubscription.ps1 -WhatIf
   .\Set-StravaWebhookSubscription.ps1
   ```

   The script checks the production handshake, then asks for confirmation
   before deleting the old subscription and creating the new one. Strava
   permits one subscription per application, so events may be missed during
   the transition. A successful registration prints the new subscription ID.
2. Immediately set `StravaSubscriptionId` in the ignored `config.ps1` to the
   new ID. With Azure CLI and GitHub CLI authenticated and the remaining
   configuration complete, preview and run:

   ```powershell
   .\Update-StravaWebhookSettings.ps1 -WhatIf
   .\Update-StravaWebhookSettings.ps1
   ```

   This checks the active Strava subscription, updates and verifies both Azure
   slots, and runs `setup.ps1 -GitHub -Bicep` to update the GitHub Actions
   configuration and local Bicep parameters. Updating app settings restarts
   the slots. Do not run infrastructure deployment or a slot swap concurrently.

If either script fails, read its error and run
`.\Get-StravaWebhookSubscriptions.ps1` to check the current subscription
before retrying. The scripts can be rerun after correcting the problem;
registration does not replace an already-correct production callback.
Events can fail until the new ID is configured. Verify a real event before
deleting the old app.

## Webhook infrastructure

`infra/main.bicep` provisions the Bergfest webhook Function App and one `staging` slot on an existing Linux App Service Plan from the configured central resource group. The shared plan, Key Vault and Application Insights component are referenced and never recreated.

Copy `config.example.ps1` to the ignored `config.ps1` and complete all values there. `config.ps1` is the single source for:

- Azure subscription, tenant, central and application resource groups
- the existing App Service Plan, Key Vault and Application Insights names
- Cosmos, Queue Storage and Strava application settings
- Key Vault secret values
- GitHub OIDC deployment identity and repository configuration

Before running the GitHub setup, create the deployment service principal with
[`Create-ServicePrincipalForDeployment.ps1`](https://github.com/rbrands/cloud-admin-toolkit/blob/main/entra/Create-ServicePrincipalForDeployment.ps1)
from the [Cloud Admin Toolkit](https://github.com/rbrands/cloud-admin-toolkit).
Run the command from a toolkit checkout and assign `Contributor` on the
application resource group:

```powershell
.\entra\Create-ServicePrincipalForDeployment.ps1 `
    -AppRegistrationName 'sp-bergfest-github' `
    -SubscriptionId '<subscription-id>' `
    -ResourceGroupName '<application-resource-group>' `
    -Roles @('Contributor') `
    -ConnectGraph `
    -ConnectAzure
```

Then add the OIDC credentials with
[`Add-FederatedCredentialForGitHub.ps1`](https://github.com/rbrands/cloud-admin-toolkit/blob/main/entra/Add-FederatedCredentialForGitHub.ps1).
The infrastructure preview runs from `main`, its apply job uses the
`infrastructure` GitHub environment, application deployment uses `staging`,
and slot promotion uses `production`, so configure all four subjects:

```powershell
.\entra\Add-FederatedCredentialForGitHub.ps1 `
    -AppRegistrationName 'sp-bergfest-github' `
    -GitHubOrganization 'rbrands' `
    -GitHubRepository 'Bergfest' `
    -GitHubEntity branch `
    -GitHubEntityValue main `
    -ConnectGraph

.\entra\Add-FederatedCredentialForGitHub.ps1 `
    -AppRegistrationName 'sp-bergfest-github' `
    -GitHubOrganization 'rbrands' `
    -GitHubRepository 'Bergfest' `
    -GitHubEntity environment `
    -GitHubEntityValue infrastructure `
    -ConnectGraph

.\entra\Add-FederatedCredentialForGitHub.ps1 `
    -AppRegistrationName 'sp-bergfest-github' `
    -GitHubOrganization 'rbrands' `
    -GitHubRepository 'Bergfest' `
    -GitHubEntity environment `
    -GitHubEntityValue staging `
    -ConnectGraph

.\entra\Add-FederatedCredentialForGitHub.ps1 `
    -AppRegistrationName 'sp-bergfest-github' `
    -GitHubOrganization 'rbrands' `
    -GitHubRepository 'Bergfest' `
    -GitHubEntity environment `
    -GitHubEntityValue production `
    -ConnectGraph
```

Copy the client ID returned by the first command into
`AzureDeploymentClientId` in `config.ps1`. The identity must also be able to
read the shared resources in the central resource group and create role
assignments for the four application-specific Key Vault secrets. The existing
deployment identity has `Contributor` on the central resource group and
conditional `User Access Administrator` on each of those four secrets, limited
to assigning or removing the `Key Vault Secrets User` role. These role
assignments are managed separately from `setup.ps1`.

Run the setup helper in preview mode first:

```powershell
.\setup.ps1 -All -WhatIf
.\setup.ps1 -KeyVault
.\setup.ps1 -Bicep
.\setup.ps1 -GitHub
```

`-KeyVault` writes the four Bergfest-specific runtime secrets. `-Bicep` creates ignored `infra/main.local.bicepparam`. `-GitHub` writes the Actions OIDC identifiers and a non-secret deployment configuration. `-Secrets` optionally writes the same runtime configuration to local .NET user secrets.

To enable Static Web App preview deployments from Dependabot pull requests,
add the Static Web App deployment token as `StaticWebAppDeploymentToken` in
the ignored `config.ps1`, then run:

```powershell
.\setup.ps1 -Dependabot -WhatIf
.\setup.ps1 -Dependabot
```

This grants Dependabot workflows access to the deployment token. The preview
uses the configured production data, so enable this only if that access is
acceptable. `-Dependabot` is deliberately not included in `-All`.

The **Bergfest infrastructure** workflow is manual and must run from `main`.
Its default run only validates and previews Bicep. With `apply=true`, the apply
job waits after the preview for a required reviewer of the `infrastructure`
GitHub environment. Review the run's **Preview infrastructure** log before
approving the pending deployment in GitHub Actions. The environment is
restricted to `main`, requires `rbrands` as a reviewer, permits self-approval,
and does not permit administrator bypass. Repositories using this workflow must
configure those environment protection rules before running it.

The apply job rebuilds the template and parameters and compares their hashes
with the reviewed preview; if either differs, it fails and requires a new run.
This does not prevent Azure resources from changing between preview and apply.
The deployment identity and anyone with equivalent Azure access can still make
changes outside this approval-gated job. The same preview operations can be run
locally:

```powershell
az bicep build --file .\infra\main.bicep --outfile .\infra\main.json
az deployment group validate --resource-group <application-resource-group> --template-file .\infra\main.bicep --parameters .\infra\main.local.bicepparam
az deployment group what-if --resource-group <application-resource-group> --template-file .\infra\main.bicep --parameters .\infra\main.local.bicepparam
```

The application workflow uses the same GitHub OIDC identity and deploys only
`main` to the `staging` slot, whether triggered by a push or manually. The
`staging` GitHub environment is also restricted to the `main` branch.

Before the first apply, confirm that the shared plan supports Linux .NET 10 Functions and has at least one free deployment slot. The central Key Vault must use Azure RBAC, and the deployment identity must be allowed to create secret-scoped role assignments there. The application resource group and all external dependencies must already exist.

## Webhook deployment

The Function App uses one deployment slot named `staging`. Pull requests build and test the webhook and verify the uploaded package. A push to `main`, or a manual workflow run on `main`, publishes the .NET 10 isolated-worker package to `staging`; there is no separate `dev` or `release` deployment.

`StravaEventTrigger` is disabled in staging and enabled in production using the slot-sticky `AzureWebJobs.StravaEventTrigger.Disabled` setting. The staging HTTP webhook still writes to the production queue, so use only a GET handshake for staging validation.

To promote staging, open **Actions > Bergfest Webhook production swap**, run it
from `main`, enter `SWAP`, and approve the `production` environment. That
environment is restricted to `main`, requires `rbrands` as reviewer, permits
self-approval, and disallows administrator bypass. Configure these rules before
using this workflow in another repository.

The workflow checks both slots' trigger settings, verifies that the active
staging deployment metadata matches the current `main` revision, and checks
the staging HTTP endpoints. It then temporarily disables the production queue
trigger, swaps the slots, checks the production HTTP endpoints, and restores
the trigger's previous state. If `main` changed without deploying staging,
manually run the webhook staging deployment from `main` first. Staging
deployments, infrastructure apply, and swaps in these workflows use a shared
concurrency group; operations started elsewhere are not covered by it.
Running the swap again exchanges the slots again: inspect staging before every
run. The workflow does not change the Strava subscription.

If a swap fails or is cancelled, it may already have completed and the
production trigger may remain disabled. Inspect both slots and the
`AzureWebJobs.StravaEventTrigger.Disabled` setting before retrying or restoring
the previous production setting manually. A runner termination can prevent
failure messages from appearing, so perform the same checks after an interrupted
run.

Before the workflow can deploy, run `.\setup.ps1 -GitHub` to configure the GitHub Actions OIDC identity and non-secret `BERGFEST_DEPLOYMENT_CONFIG`. The app uses the settings provisioned by Bicep, including:

- `FUNCTIONS_WORKER_RUNTIME=dotnet-isolated`
- a .NET 10-compatible runtime
- the application settings documented above

Validate the staged `/api/GetVersion` and `/api/StravaWebhook` GET endpoints before swapping. Validate a queue event after promotion.


@description('Azure region for the Function App.')
param location string

@description('Function App name.')
param functionAppName string

@description('Resource ID of the existing App Service Plan.')
param appServicePlanResourceId string

@description('Resource ID of the existing Application Insights component.')
param applicationInsightsResourceId string

@secure()
@description('Connection string of the existing Application Insights component.')
param applicationInsightsConnectionString string

@description('URI of the existing Key Vault.')
param keyVaultUri string

@description('Cosmos DB database name.')
param cosmosDbDatabaseName string

@description('Cosmos DB container name.')
param cosmosDbContainerName string

@description('Strava administrator athlete ID.')
param stravaAdminAthleteId string

@description('Strava client ID.')
param stravaClientId string

@description('Strava event queue name.')
param stravaEventQueueName string

@description('Strava subscription ID.')
param stravaSubscriptionId string

@description('Key Vault secret name for the Functions storage connection.')
param azureWebJobsStorageSecretName string

@description('Key Vault secret name for the Cosmos DB connection.')
param cosmosDbConnectionSecretName string

@description('Key Vault secret name for the Strava queue storage connection.')
param stravaQueueStorageSecretName string

@description('Key Vault secret name for the Strava client secret.')
param stravaClientSecretName string

@description('Tags applied to the Function App and slot.')
param tags object

var azureWebJobsStorageReference = '@Microsoft.KeyVault(SecretUri=${keyVaultUri}secrets/${azureWebJobsStorageSecretName})'
var cosmosDbConnectionReference = '@Microsoft.KeyVault(SecretUri=${keyVaultUri}secrets/${cosmosDbConnectionSecretName})'
var stravaQueueStorageReference = '@Microsoft.KeyVault(SecretUri=${keyVaultUri}secrets/${stravaQueueStorageSecretName})'
var stravaClientSecretReference = '@Microsoft.KeyVault(SecretUri=${keyVaultUri}secrets/${stravaClientSecretName})'

var commonSettings = {
  AzureWebJobsStorage: azureWebJobsStorageReference
  APPLICATIONINSIGHTS_CONNECTION_STRING: applicationInsightsConnectionString
  COSMOS_DB_CONNECTION_STRING: cosmosDbConnectionReference
  COSMOS_DB_CONTAINER: cosmosDbContainerName
  COSMOS_DB_DATABASE: cosmosDbDatabaseName
  FUNCTIONS_EXTENSION_VERSION: '~4'
  FUNCTIONS_WORKER_RUNTIME: 'dotnet-isolated'
  STRAVA_ADMIN_ATHLETE_ID: stravaAdminAthleteId
  STRAVA_CLIENT_ID: stravaClientId
  STRAVA_CLIENT_SECRET: stravaClientSecretReference
  STRAVA_EVENT_QUEUE: stravaEventQueueName
  STRAVA_EVENT_QUEUE_ACCOUNT: stravaQueueStorageReference
  STRAVA_SUBSCRIPTION_ID: stravaSubscriptionId
  WEBSITE_RUN_FROM_PACKAGE: '1'
}

var siteConfig = {
  alwaysOn: true
  ftpsState: 'Disabled'
  http20Enabled: true
  linuxFxVersion: 'DOTNET-ISOLATED|10.0'
  minTlsVersion: '1.2'
  use32BitWorkerProcess: false
}

var queueTriggerDisabledSetting = 'AzureWebJobs.StravaEventTrigger.Disabled'

module site 'br/public:avm/res/web/site:0.24.1' = {
  name: 'bergfest-webhook-site'
  params: {
    name: functionAppName
    location: location
    kind: 'functionapp,linux'
    serverFarmResourceId: appServicePlanResourceId
    httpsOnly: true
    clientAffinityEnabled: false
    managedIdentities: {
      systemAssigned: true
    }
    publicNetworkAccess: 'Enabled'
    basicPublishingCredentialsPolicies: [
      {
        name: 'ftp'
        allow: false
      }
      {
        name: 'scm'
        allow: false
      }
    ]
    siteConfig: siteConfig
    configs: [
      {
        name: 'appsettings'
        properties: union(commonSettings, { '${queueTriggerDisabledSetting}': 'false' })
      }
      {
        name: 'slotConfigNames'
        properties: {
          appSettingNames: [
            queueTriggerDisabledSetting
          ]
        }
      }
    ]
    slots: [
      {
        name: 'staging'
        httpsOnly: true
        clientAffinityEnabled: false
        managedIdentities: {
          systemAssigned: true
        }
        publicNetworkAccess: 'Enabled'
        siteConfig: siteConfig
        configs: [
          {
            name: 'appsettings'
            properties: union(commonSettings, { '${queueTriggerDisabledSetting}': 'true' })
          }
        ]
        tags: union(tags, { environment: 'staging' })
      }
    ]
    tags: union(tags, {
      'hidden-link: /app-insights-resource-id': applicationInsightsResourceId
      environment: 'prod'
    })
  }
}

output productionUrl string = 'https://${site.outputs.defaultHostname}'
output stagingUrl string = 'https://${functionAppName}-${last(split(site.outputs.slots[0].resourceId, '/'))}.azurewebsites.net'
output productionPrincipalId string = site.outputs.systemAssignedMIPrincipalId!
output stagingPrincipalId string = site.outputs.slots[0].systemAssignedMIPrincipalId!

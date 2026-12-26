targetScope = 'resourceGroup'

@description('Azure region. It must match the existing central App Service Plan.')
param location string

@description('Resource group containing the shared App Service Plan, Key Vault and Application Insights.')
param centralResourceGroupName string

@description('Resource group receiving the new Function App and staging slot. It must be the deployment resource group.')
param appResourceGroupName string

@description('Globally unique name for the Bergfest webhook Function App.')
param functionAppName string

@description('Name of the existing shared Linux App Service Plan.')
param appServicePlanName string

@description('Name of the existing central Key Vault. The vault must use Azure RBAC.')
param keyVaultName string

@description('Name of the existing central Application Insights component.')
param applicationInsightsName string

@description('Existing Cosmos DB database used by Bergfest.')
param cosmosDbDatabaseName string

@description('Existing Cosmos DB container used by Bergfest.')
param cosmosDbContainerName string

@description('Existing Strava administrator athlete ID.')
param stravaAdminAthleteId string

@description('Strava application client ID.')
param stravaClientId string

@description('Queue consumed by the Strava event trigger.')
param stravaEventQueueName string

@description('Strava webhook subscription ID.')
param stravaSubscriptionId string

@description('Key Vault secret containing the Functions host storage connection string.')
param azureWebJobsStorageSecretName string

@description('Key Vault secret containing the Cosmos DB connection string.')
param cosmosDbConnectionSecretName string

@description('Key Vault secret containing the queue storage connection string.')
param stravaQueueStorageSecretName string

@description('Key Vault secret containing the Strava client secret.')
param stravaClientSecretName string

@description('Deployment tags applied to the Function App and staging slot.')
param tags object = {
  environment: 'prod'
  'managed-by': 'bergfest-webhook-bicep'
  project: 'bergfest'
  tier: 'application'
}

assert correctResourceGroup = resourceGroup().name == appResourceGroupName

resource appServicePlan 'Microsoft.Web/serverfarms@2023-12-01' existing = {
  name: appServicePlanName
  scope: resourceGroup(centralResourceGroupName)
}

resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' existing = {
  name: keyVaultName
  scope: resourceGroup(centralResourceGroupName)
}

resource applicationInsights 'Microsoft.Insights/components@2020-02-02' existing = {
  name: applicationInsightsName
  scope: resourceGroup(centralResourceGroupName)
}

module functionApp 'modules/function-app.bicep' = {
  name: 'bergfest-webhook-app'
  params: {
    location: location
    functionAppName: functionAppName
    appServicePlanResourceId: appServicePlan.id
    applicationInsightsResourceId: applicationInsights.id
    applicationInsightsConnectionString: applicationInsights.properties.ConnectionString
    keyVaultUri: keyVault.properties.vaultUri
    cosmosDbDatabaseName: cosmosDbDatabaseName
    cosmosDbContainerName: cosmosDbContainerName
    stravaAdminAthleteId: stravaAdminAthleteId
    stravaClientId: stravaClientId
    stravaEventQueueName: stravaEventQueueName
    stravaSubscriptionId: stravaSubscriptionId
    azureWebJobsStorageSecretName: azureWebJobsStorageSecretName
    cosmosDbConnectionSecretName: cosmosDbConnectionSecretName
    stravaQueueStorageSecretName: stravaQueueStorageSecretName
    stravaClientSecretName: stravaClientSecretName
    tags: union(tags, { 'managed-by': 'bergfest-webhook-bicep' })
  }
}

module productionKeyVaultRoles 'modules/key-vault-rbac.bicep' = {
  name: 'bergfest-webhook-production-key-vault-roles'
  scope: resourceGroup(centralResourceGroupName)
  params: {
    keyVaultName: keyVaultName
    principalId: functionApp.outputs.productionPrincipalId
    secretNames: [
      azureWebJobsStorageSecretName
      cosmosDbConnectionSecretName
      stravaQueueStorageSecretName
      stravaClientSecretName
    ]
  }
}

module stagingKeyVaultRoles 'modules/key-vault-rbac.bicep' = {
  name: 'bergfest-webhook-staging-key-vault-roles'
  scope: resourceGroup(centralResourceGroupName)
  params: {
    keyVaultName: keyVaultName
    principalId: functionApp.outputs.stagingPrincipalId
    secretNames: [
      azureWebJobsStorageSecretName
      cosmosDbConnectionSecretName
      stravaQueueStorageSecretName
      stravaClientSecretName
    ]
  }
}

output productionUrl string = functionApp.outputs.productionUrl
output stagingUrl string = functionApp.outputs.stagingUrl
output productionPrincipalId string = functionApp.outputs.productionPrincipalId
output stagingPrincipalId string = functionApp.outputs.stagingPrincipalId

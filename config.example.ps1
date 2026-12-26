# Copy to config.ps1, fill in values, and never commit that file.
$config = @{
    SubscriptionId                          = '__TARGET_SUBSCRIPTION_ID__'
    TenantId                                = '__TARGET_TENANT_ID__'
    CentralResourceGroupName                = '__CENTRAL_RESOURCE_GROUP__'
    AppResourceGroupName                    = '__BERGFEST_RESOURCE_GROUP__'
    Location                                = '__AZURE_REGION__'
    FunctionAppName                         = '__BERGFEST_FUNCTION_APP_NAME__'
    AppServicePlanName                      = '__EXISTING_LINUX_APP_SERVICE_PLAN__'
    KeyVaultName                            = '__EXISTING_KEY_VAULT__'
    ApplicationInsightsName                 = '__EXISTING_APPLICATION_INSIGHTS__'

    CosmosDbDatabaseName                    = '__COSMOS_DATABASE_NAME__'
    CosmosDbContainerName                   = '__COSMOS_CONTAINER_NAME__'
    StravaAdminAthleteId                    = '__STRAVA_ADMIN_ATHLETE_ID__'
    StravaClientId                          = '__STRAVA_CLIENT_ID__'
    StravaClientSecret                      = '__STRAVA_CLIENT_SECRET__'
    StravaEventQueueName                    = 'stravaeventqueue'
    StravaSubscriptionId                    = '__STRAVA_SUBSCRIPTION_ID__'
    AzureWebJobsStorageConnectionString     = '__FUNCTIONS_STORAGE_CONNECTION_STRING__'
    CosmosDbConnectionString                = '__COSMOS_CONNECTION_STRING__'
    StravaEventQueueStorageConnectionString = '__QUEUE_STORAGE_CONNECTION_STRING__'

    SecretNamePrefix                        = 'bergfest-webhook'
    GitHubRepository                        = 'rbrands/Bergfest'
    AzureDeploymentClientId                 = '__GITHUB_OIDC_DEPLOYMENT_CLIENT_ID__'
    StaticWebAppDeploymentToken             = '__STATIC_WEB_APP_DEPLOYMENT_TOKEN__'
}

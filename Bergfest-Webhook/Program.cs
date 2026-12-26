using BackendLibrary;
using BlazorApp.Shared;
using Flurl.Http.Configuration;
using Microsoft.Azure.Cosmos;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using System.Reflection;

var host = new HostBuilder()
    .ConfigureFunctionsWebApplication()
    .ConfigureAppConfiguration(configuration =>
    {
        configuration
            .AddUserSecrets(Assembly.GetExecutingAssembly(), optional: true, reloadOnChange: true)
            .AddEnvironmentVariables();
    })
    .ConfigureServices((context, services) =>
    {
        services.AddApplicationInsightsTelemetryWorkerService();
        services.ConfigureFunctionsApplicationInsights();

        var cosmosClient = new CosmosClient(context.Configuration["COSMOS_DB_CONNECTION_STRING"]);
        services.AddSingleton(cosmosClient);
        services.AddSingleton<IFlurlClientFactory, PerBaseUrlFlurlClientFactory>();
        services.AddSingleton<StravaRepository>();
        services.AddSingleton<CosmosDBRepository<StravaSegmentEffort>>();
        services.AddSingleton<CosmosDBRepository<StravaSegment>>();
        services.AddSingleton<QueueStorageRepository>();
        services.AddSingleton<CosmosDBRepository<StravaSegmentChallenge>>();
        services.AddSingleton<ChallengeRepository>();
    })
    .Build();

host.Run();

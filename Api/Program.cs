using System.Reflection;
using BackendLibrary;
using BlazorApp.Shared;
using Flurl.Http.Configuration;
using Microsoft.Azure.Cosmos;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;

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
        services.AddSingleton(new CosmosClient(context.Configuration["COSMOS_DB_CONNECTION_STRING"]));
        services.AddSingleton<IFlurlClientFactory, PerBaseUrlFlurlClientFactory>();
        services.AddSingleton<StravaRepository>();
        services.AddSingleton<QueueStorageRepository>();
        services.AddSingleton<CosmosDBRepository<Article>>();
        services.AddSingleton<CosmosDBRepository<InfoItem>>();
        services.AddSingleton<CosmosDBRepository<StravaSegment>>();
        services.AddSingleton<CosmosDBRepository<StravaSegmentEffort>>();
        services.AddSingleton<CosmosDBRepository<StravaSegmentChallenge>>();
        services.AddSingleton<ChallengeRepository>();
        services.AddSingleton<BlobStorageRepository>();
    })
    .Build();

host.Run();

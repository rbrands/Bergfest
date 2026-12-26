using BackendLibrary;
using BlazorApp.Shared;
using Microsoft.Azure.Cosmos;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace Api.Tests;

public class BackendConfigurationTests
{
    [Theory]
    [InlineData("BLOB_ACCOUNT")]
    [InlineData("BLOB_KEY")]
    [InlineData("BLOB_URI")]
    public void BlobUpload_ReportsMissingConfiguration(string missingSetting)
    {
        var settings = new Dictionary<string, string?>
        {
            ["BLOB_ACCOUNT"] = "account",
            ["BLOB_KEY"] = Convert.ToBase64String(new byte[32]),
            ["BLOB_URI"] = "https://account.blob.core.windows.net/"
        };
        settings.Remove(missingSetting);
        var repository = new BlobStorageRepository(CreateConfiguration(settings));

        var exception = Assert.Throws<InvalidOperationException>(
            () => repository.GetBlobAccessSignatureForUpload("images/test.png", "test.png"));

        Assert.Contains(missingSetting, exception.Message);
    }

    [Fact]
    public void BlobFileUri_DoesNotRequireStorageCredentials()
    {
        var configuration = CreateConfiguration(new Dictionary<string, string?>
        {
            ["BLOB_URI"] = "https://account.blob.core.windows.net/"
        });
        var repository = new BlobStorageRepository(configuration);

        Assert.Equal("https://account.blob.core.windows.net/bergfest/images/test.png",
            repository.GetUriOfFile("images", "test.png").AbsoluteUri);
    }

    [Fact]
    public void BlobUpload_WithConfiguration_CreatesSignedUri()
    {
        var configuration = CreateConfiguration(new Dictionary<string, string?>
        {
            ["BLOB_ACCOUNT"] = "account",
            ["BLOB_KEY"] = Convert.ToBase64String(new byte[32]),
            ["BLOB_URI"] = "https://account.blob.core.windows.net/"
        });
        var repository = new BlobStorageRepository(configuration);

        var result = repository.GetBlobAccessSignatureForUpload("images/test.png", "test.png");

        Assert.Equal("https://account.blob.core.windows.net/bergfest/images/test.png", result.PublicLink);
        Assert.Contains("sig=", result.Sas.Query);
    }

    [Fact]
    public void CosmosSettings_CanBeProvidedAfterConstruction()
    {
        var repository = new CosmosDBRepository<Article>(CreateConfiguration(), null!);

        Assert.Contains("COSMOS_DB_DATABASE", Assert.Throws<InvalidOperationException>(
            () => repository.CosmosDbDatabase).Message);
        Assert.Contains("COSMOS_DB_CONTAINER", Assert.Throws<InvalidOperationException>(
            () => repository.CosmosDbContainer).Message);

        repository.CosmosDbDatabase = "database";
        repository.CosmosDbContainer = "container";
        Assert.Equal("database", repository.CosmosDbDatabase);
        Assert.Equal("container", repository.CosmosDbContainer);
    }

    [Theory]
    [InlineData(null, "container", "COSMOS_DB_DATABASE")]
    [InlineData("database", null, "COSMOS_DB_CONTAINER")]
    [InlineData("", "container", "COSMOS_DB_DATABASE")]
    [InlineData("database", "", "COSMOS_DB_CONTAINER")]
    public async Task CosmosQuery_ReportsMissingConfiguration(string? database, string? container, string missingSetting)
    {
        var configuration = CreateConfiguration(new Dictionary<string, string?>
        {
            ["COSMOS_DB_DATABASE"] = database,
            ["COSMOS_DB_CONTAINER"] = container
        });
        using var client = new CosmosClient("https://localhost:8081", Convert.ToBase64String(new byte[64]));
        var repository = new CosmosDBRepository<Article>(configuration, client);

        var exception = await Assert.ThrowsAsync<InvalidOperationException>(() => repository.GetItems());

        Assert.Contains(missingSetting, exception.Message);
    }

    [Fact]
    public void CosmosSettings_RejectEmptyValuesAssignedAfterConstruction()
    {
        var repository = new CosmosDBRepository<Article>(CreateConfiguration(), null!);
        repository.CosmosDbDatabase = "";
        repository.CosmosDbContainer = "";

        Assert.Contains("COSMOS_DB_DATABASE", Assert.Throws<InvalidOperationException>(
            () => repository.CosmosDbDatabase).Message);
        Assert.Contains("COSMOS_DB_CONTAINER", Assert.Throws<InvalidOperationException>(
            () => repository.CosmosDbContainer).Message);
    }

    [Theory]
    [InlineData(null, null, "STRAVA_EVENT_QUEUE_ACCOUNT")]
    [InlineData("connection", null, "STRAVA_EVENT_QUEUE")]
    [InlineData("", "queue", "STRAVA_EVENT_QUEUE_ACCOUNT")]
    [InlineData("connection", "", "STRAVA_EVENT_QUEUE")]
    public void Queue_ReportsMissingConfiguration(string? connection, string? queue, string missingSetting)
    {
        var configuration = CreateConfiguration(new Dictionary<string, string?>
        {
            ["STRAVA_EVENT_QUEUE_ACCOUNT"] = connection,
            ["STRAVA_EVENT_QUEUE"] = queue
        });

        var exception = Assert.Throws<Exception>(
            () => new QueueStorageRepository(configuration, NullLogger<QueueStorageRepository>.Instance));

        Assert.Contains(missingSetting, exception.Message);
    }

    private static IConfiguration CreateConfiguration(Dictionary<string, string?>? values = null)
    {
        return new ConfigurationBuilder().AddInMemoryCollection(values ?? []).Build();
    }
}

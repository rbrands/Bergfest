using System.Reflection;
using System.Text.Json;
using Bergfest_Webhook.Utils;
using BlazorApp.Api;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Abstractions;
using Microsoft.AspNetCore.Routing;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;

namespace Bergfest_Webhook.Tests;

public class StravaWebhookTests
{
    [Theory]
    [InlineData(null)]
    [InlineData("*/*")]
    [InlineData("application/json")]
    public async Task ValidationRequestReturnsJsonObject(string? accept)
    {
        var request = CreateRequest("Bergfest-Webhook", "challenge-123");
        if (accept is not null)
        {
            request.Headers.Accept = accept;
        }
        using var services = new ServiceCollection().AddLogging().AddMvcCore().Services.BuildServiceProvider();
        using var responseBody = new MemoryStream();
        request.HttpContext.RequestServices = services;
        request.HttpContext.Response.Body = responseBody;

        var result = await CreateWebhook().Run(request);
        await result.ExecuteResultAsync(new ActionContext(request.HttpContext, new RouteData(), new ActionDescriptor()));

        Assert.Equal(StatusCodes.Status200OK, request.HttpContext.Response.StatusCode);
        Assert.StartsWith("application/json", request.HttpContext.Response.ContentType);
        responseBody.Position = 0;
        using var document = await JsonDocument.ParseAsync(responseBody);
        Assert.Equal(JsonValueKind.Object, document.RootElement.ValueKind);
        Assert.Equal("challenge-123", document.RootElement.GetProperty("hub.challenge").GetString());
    }

    [Fact]
    public async Task ValidationRequestRejectsWrongVerifyToken()
    {
        var request = CreateRequest("wrong-token", "challenge-123");

        var result = await CreateWebhook().Run(request);

        Assert.IsType<BadRequestObjectResult>(result);
    }

    [Fact]
    public void HttpTriggerRetainsPublicContract()
    {
        var method = typeof(StravaWebhook).GetMethod(nameof(StravaWebhook.Run));
        Assert.NotNull(method);

        var function = Assert.Single(method.GetCustomAttributes<FunctionAttribute>());
        Assert.Equal("StravaWebhook", function.Name);

        var trigger = Assert.Single(method.GetParameters()[0].GetCustomAttributes<HttpTriggerAttribute>());
        Assert.Equal(AuthorizationLevel.Anonymous, trigger.AuthLevel);
        Assert.Equal(["get", "post"], Assert.IsType<string[]>(trigger.Methods));
        Assert.Equal("StravaWebhook", trigger.Route);
    }

    [Fact]
    public async Task VersionEndpointReturnsVersion()
    {
        var method = typeof(GetVersion).GetMethod(nameof(GetVersion.Run));
        Assert.NotNull(method);
        Assert.Equal("GetVersion", Assert.Single(method.GetCustomAttributes<FunctionAttribute>()).Name);
        var parameter = Assert.Single(method.GetParameters());
        var trigger = Assert.Single(parameter.GetCustomAttributes<HttpTriggerAttribute>());
        Assert.Equal(AuthorizationLevel.Anonymous, trigger.AuthLevel);
        Assert.Equal(["get"], Assert.IsType<string[]>(trigger.Methods));

        var result = await new GetVersion(NullLogger<GetVersion>.Instance).Run(new DefaultHttpContext().Request);

        Assert.Equal(Constants.VERSION, Assert.IsType<OkObjectResult>(result).Value);
    }

    [Fact]
    public void QueueTriggerRetainsQueueContract()
    {
        var method = typeof(StravaEventTrigger).GetMethod(nameof(StravaEventTrigger.Run));
        Assert.NotNull(method);

        var function = Assert.Single(method.GetCustomAttributes<FunctionAttribute>());
        Assert.Equal("StravaEventTrigger", function.Name);

        var trigger = Assert.Single(method.GetParameters()[0].GetCustomAttributes<QueueTriggerAttribute>());
        Assert.Equal("%STRAVA_EVENT_QUEUE%", trigger.QueueName);
        Assert.Equal("STRAVA_EVENT_QUEUE_ACCOUNT", trigger.Connection);
    }

    [Fact]
    public void ApplicationInsightsServicesCanBeConfigured()
    {
        var services = new ServiceCollection();

        services.AddApplicationInsightsTelemetryWorkerService();
        services.ConfigureFunctionsApplicationInsights();

        Assert.NotEmpty(services);
    }

    private static StravaWebhook CreateWebhook()
    {
        var configuration = new ConfigurationBuilder().Build();
        return new StravaWebhook(
            NullLogger<StravaWebhook>.Instance,
            configuration,
            null!,
            null!);
    }

    private static HttpRequest CreateRequest(string verifyToken, string challenge)
    {
        var context = new DefaultHttpContext();
        context.Request.Method = HttpMethods.Get;
        context.Request.QueryString = QueryString.Create(
        new KeyValuePair<string, string?>[]
        {
            new("hub.verify_token", verifyToken),
            new("hub.challenge", challenge)
        });
        return context.Request;
    }
}

using System.Text;
using System.Text.Json;
using BlazorApp.Api;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace Api.Tests;

public class HttpFunctionTests
{
    [Fact]
    public async Task GetVersion_ReturnsVersion()
    {
        var function = new GetVersion(NullLogger<GetVersion>.Instance);
        var result = await function.Run(new DefaultHttpContext().Request);

        var ok = Assert.IsType<OkObjectResult>(result);
        Assert.False(string.IsNullOrWhiteSpace(Assert.IsType<string>(ok.Value)));
    }

    [Fact]
    public async Task DeleteSegment_WithoutId_ReturnsCompatibleJsonError()
    {
        var function = new DeleteSegment(NullLogger<DeleteSegment>.Instance, null!, null!);
        var request = new DefaultHttpContext().Request;
        request.Body = new MemoryStream(Encoding.UTF8.GetBytes("{}"));

        var result = await function.Run(request);

        var badRequest = Assert.IsType<BadRequestErrorMessageResult>(result);
        Assert.Equal(StatusCodes.Status400BadRequest, badRequest.StatusCode);
        var json = JsonSerializer.Serialize(badRequest.Value, JsonSerializerOptions.Web);
        Assert.Equal("{\"Message\":\"Id of StravaSegment to be deleted is missing.\"}", json);
    }
}

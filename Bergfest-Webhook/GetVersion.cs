using System;
using System.IO;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Http;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Extensions.Logging;
using Bergfest_Webhook.Utils;

namespace BlazorApp.Api
{
    public class GetVersion
    {
        const string functionsVersion = Constants.VERSION;
        private readonly ILogger<GetVersion> _logger;

        public GetVersion(ILogger<GetVersion> logger)
        {
            _logger = logger;
        }

        [Function("GetVersion")]
        public async Task<IActionResult> Run(
            [HttpTrigger(AuthorizationLevel.Anonymous, "get", Route = null)] HttpRequest req)
        {
            _logger.LogInformation("C# HTTP trigger function processed a request.");

            string name = req.Query["name"];

            string requestBody = await new StreamReader(req.Body).ReadToEndAsync();
            string responseMessage = functionsVersion;

            return new OkObjectResult(responseMessage);
        }
    }
}

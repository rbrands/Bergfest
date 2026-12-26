using System;
using System.Threading.Tasks;
using System.Linq;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Azure.Functions.Worker;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Configuration;
using BlazorApp.Shared;
using System.Collections.Generic;
using BackendLibrary;


namespace BlazorApp.Api
{
    public class GetSegmentsEfforts
    {
        private readonly ILogger _logger;
        private readonly IConfiguration _config;
        private CosmosDBRepository<StravaSegmentEffort> _cosmosRepository;
        public GetSegmentsEfforts(ILogger<GetSegmentsEfforts> logger,
                        IConfiguration config,
                        CosmosDBRepository<StravaSegmentEffort> cosmosRepository
        )
        {
            _logger = logger;
            _config = config;
            _cosmosRepository = cosmosRepository;
        }

        [Function(nameof(GetSegmentsEfforts))]
        public async Task<IActionResult> Run(
            [HttpTrigger(AuthorizationLevel.Anonymous, "get", Route = "GetSegmentsEfforts")] HttpRequest req)
        {
            try
            {
                _logger.LogInformation("GetSegmentsEfforts()");
                IEnumerable<StravaSegmentEffort> segmentEfforts = await _cosmosRepository.GetItems();
                List<StravaSegmentEffort> orderedList = new List<StravaSegmentEffort>(segmentEfforts);
                return new OkObjectResult(orderedList.OrderByDescending(s => s.StartDateLocal));
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "GetSegmentsEfforts failed.");
                return new BadRequestErrorMessageResult(ex.Message);
            }
        }
    }
}

using System.Collections.Generic;
using Microsoft.AspNetCore.Mvc;

namespace BlazorApp.Api
{
    public class BadRequestErrorMessageResult : BadRequestObjectResult
    {
        public BadRequestErrorMessageResult(string message)
            : base(new Dictionary<string, string> { ["Message"] = message })
        {
        }
    }
}

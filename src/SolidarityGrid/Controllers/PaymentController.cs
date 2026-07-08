using Microsoft.AspNetCore.Mvc;
using SolidarityGrid.Models;
using SolidarityGrid.Services;

namespace SolidarityGrid.Controllers
{
    [ApiController]
    [Route("api/[controller]")]
    public class PaymentController : ControllerBase
    {
        private readonly PaymentProcessor _processor;
        private readonly NodeRegistry _nodeRegistry;
        private readonly ILogger<PaymentController> _logger;

        public PaymentController(
            PaymentProcessor processor,
            NodeRegistry nodeRegistry,
            ILogger<PaymentController> logger)
        {
            _processor = processor;
            _nodeRegistry = nodeRegistry;
            _logger = logger;
        }

        [HttpPost("pay")]
        public async Task<ActionResult<PaymentRequest>> ProcessPayment([FromBody] PaymentRequest request)
        {
            _logger.LogInformation($"📨 Received payment request: {request.TransactionId}");

            var result = await _processor.ProcessPaymentAsync(request);

            return Ok(result);
        }

        [HttpPost("recover")]
        public async Task<ActionResult<PaymentRequest>> RecoverTransaction([FromBody] RecoveryRequest request)
        {
            _logger.LogInformation($"📨 Received recovery request for: {request.TransactionId}");

            var result = await _processor.RecoverTransactionAsync(request.TransactionId);

            return Ok(result);
        }

        [HttpGet("health")]
        public IActionResult Health()
        {
            var nodeId = Environment.GetEnvironmentVariable("NODE_ID") ?? "unknown";
            return Ok(new { Node = nodeId, Status = "Healthy", Timestamp = DateTime.UtcNow });
        }

        [HttpGet("status")]
        public IActionResult GetStatus()
        {
            var nodeId = Environment.GetEnvironmentVariable("NODE_ID") ?? "unknown";
            var nodes = _nodeRegistry.GetAllNodes();

            return Ok(new
            {
                NodeId = nodeId,
                ActiveNodes = nodes.Where(n => n.IsActive && !n.IsFailed).Count(),
                TotalNodes = nodes.Count(),
                Nodes = nodes.Select(n => new
                {
                    n.Id,
                    n.IsActive,
                    n.IsFailed,
                    LastHeartbeat = n.LastHeartbeat,
                    n.Address
                })
            });
        }
    }

    public class RecoveryRequest
    {
        public string TransactionId { get; set; } = string.Empty;
    }
}
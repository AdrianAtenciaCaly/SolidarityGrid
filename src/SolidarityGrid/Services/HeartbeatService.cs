using SolidarityGrid.Models;
using System.Collections.Concurrent;

namespace SolidarityGrid.Services
{
    public class HeartbeatService : BackgroundService
    {
        private readonly ILogger<HeartbeatService> _logger;
        private readonly HttpClient _httpClient;
        private readonly NodeRegistry _nodeRegistry;
        private readonly string _nodeId;
        private readonly TimeSpan _heartbeatInterval = TimeSpan.FromSeconds(3);
        private readonly TimeSpan _failureTimeout = TimeSpan.FromSeconds(10);

        public HeartbeatService(
            ILogger<HeartbeatService> logger,
            NodeRegistry nodeRegistry,
            IHttpClientFactory httpClientFactory)
        {
            _logger = logger;
            _nodeRegistry = nodeRegistry;
            _httpClient = httpClientFactory.CreateClient();
            _httpClient.Timeout = TimeSpan.FromSeconds(5);
            _nodeId = Environment.GetEnvironmentVariable("NODE_ID") ??
                      $"node-{Guid.NewGuid():N}".Substring(0, 8);
        }

        protected override async Task ExecuteAsync(CancellationToken stoppingToken)
        {
            _logger.LogInformation($"❤️ Heartbeat service iniciado en {_nodeId}");

            while (!stoppingToken.IsCancellationRequested)
            {
                try
                {
                    // 1. Actualizar mi propio heartbeat
                    _nodeRegistry.UpdateHeartbeat(_nodeId);
                    _logger.LogDebug($"💓 Heartbeat enviado desde {_nodeId}");

                    // 2. Verificar salud de otros nodos
                    await CheckPeerHealth();

                    // 3. Intentar sincronizar con nodos activos
                    await SyncWithActivePeers();
                }
                catch (Exception ex)
                {
                    _logger.LogError(ex, $"❌ Error en heartbeat service: {ex.Message}");
                }

                await Task.Delay(_heartbeatInterval, stoppingToken);
            }
        }

        private async Task CheckPeerHealth()
        {
            var nodes = _nodeRegistry.GetAllNodes();
            var now = DateTime.UtcNow;

            foreach (var node in nodes.Where(n => n.Id != _nodeId))
            {
                var lastHeartbeat = _nodeRegistry.GetLastHeartbeat(node.Id);

                // Si el nodo está marcado como inactivo, intentamos reactivarlo
                if (!node.IsActive || node.IsFailed)
                {
                    _logger.LogInformation($"🔄 Intentando reactivar nodo {node.Id}");
                    try
                    {
                        var response = await _httpClient.GetAsync($"{node.Address}/health");
                        if (response.IsSuccessStatusCode)
                        {
                            node.IsActive = true;
                            node.IsFailed = false;
                            node.LastHeartbeat = DateTime.UtcNow;
                            _logger.LogInformation($"✅ Nodo {node.Id} reactivado");
                        }
                    }
                    catch
                    {
                        // Si no responde, mantenemos como inactivo
                    }
                    continue;
                }

                // Verificar si el heartbeat ha expirado
                if (lastHeartbeat.HasValue && (now - lastHeartbeat.Value) > _failureTimeout)
                {
                    _logger.LogWarning($"⚠️ Nodo {node.Id} NO RESPONDE! Último heartbeat: {lastHeartbeat.Value}");

                    // Verificar si realmente está caído haciendo una petición HTTP
                    try
                    {
                        var response = await _httpClient.GetAsync($"{node.Address}/health");
                        if (response.IsSuccessStatusCode)
                        {
                            // Si responde, actualizar heartbeat
                            _nodeRegistry.UpdateHeartbeat(node.Id);
                            _logger.LogInformation($"✅ Nodo {node.Id} responde, heartbeat actualizado");
                            continue;
                        }
                    }
                    catch
                    {
                        // No responde, marcarlo como fallido
                    }

                    _nodeRegistry.MarkNodeAsFailed(node.Id);
                    await HandleNodeFailure(node.Id);
                }
            }
        }

        private async Task SyncWithActivePeers()
        {
            var nodes = _nodeRegistry.GetAllNodes()
                .Where(n => n.Id != _nodeId && n.IsActive && !n.IsFailed);

            foreach (var node in nodes)
            {
                try
                {
                    var response = await _httpClient.GetAsync($"{node.Address}/api/payment/status");
                    if (response.IsSuccessStatusCode)
                    {
                        _nodeRegistry.UpdateHeartbeat(node.Id);
                        _logger.LogDebug($"🔄 Sincronizado con {node.Id}");
                    }
                }
                catch (Exception ex)
                {
                    _logger.LogDebug($"⚠️ No se pudo sincronizar con {node.Id}: {ex.Message}");
                }
            }
        }

        private async Task HandleNodeFailure(string failedNodeId)
        {
            _logger.LogInformation($"🔄 Manejando fallo del nodo {failedNodeId}");
            var pendingTx = _nodeRegistry.GetPendingTransactionsForNode(failedNodeId);

            if (pendingTx.Any())
            {
                _logger.LogInformation($"📋 Reasignando {pendingTx.Count} transacción(es) del nodo fallido");
            }

            foreach (var txId in pendingTx)
            {
                _logger.LogInformation($"📋 Reasignando transacción {txId} del nodo fallido");

                var payment = _nodeRegistry.GetTransaction(txId);
                if (payment != null && payment.Status != PaymentStatus.Completed)
                {
                    // Liberar el lock del nodo fallido y asignar al actual
                    payment.ProcessingNode = _nodeId;
                    payment.Status = PaymentStatus.Processing;
                    payment.StartedAt = DateTime.UtcNow;
                    _logger.LogInformation($"🔄 Transacción {txId} reasignada a {_nodeId}");

                    try
                    {
                        // Procesar la transacción reasignada
                        int processingTime = new Random().Next(3000, 6000);
                        await Task.Delay(processingTime);
                        payment.Status = PaymentStatus.Completed;
                        payment.CompletedAt = DateTime.UtcNow;
                        _logger.LogInformation($"✅ TX {txId} RECUPERADA exitosamente en {_nodeId}");
                    }
                    catch (Exception ex)
                    {
                        _logger.LogError(ex, $"❌ Falló recuperación de TX {txId} en {_nodeId}");
                        payment.Status = PaymentStatus.Failed;
                    }
                }
            }
        }
    }
}
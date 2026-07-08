using SolidarityGrid.Models;
using System.Collections.Concurrent;

namespace SolidarityGrid.Services
{
    public class PaymentProcessor
    {
        private readonly ILogger<PaymentProcessor> _logger;
        private readonly NodeRegistry _nodeRegistry;
        private readonly string _nodeId;
        private readonly HttpClient _httpClient;
        private readonly Random _random = new();
        private static readonly ConcurrentDictionary<string, object> _processingLocks = new();

        public PaymentProcessor(
            ILogger<PaymentProcessor> logger,
            NodeRegistry nodeRegistry,
            IHttpClientFactory httpClientFactory)
        {
            _logger = logger;
            _nodeRegistry = nodeRegistry;
            _httpClient = httpClientFactory.CreateClient();
            _httpClient.Timeout = TimeSpan.FromSeconds(10);
            _nodeId = Environment.GetEnvironmentVariable("NODE_ID") ??
                      $"node-{Guid.NewGuid():N}".Substring(0, 8);
        }

        public async Task<PaymentRequest> ProcessPaymentAsync(PaymentRequest payment)
        {
            payment.TransactionId = payment.TransactionId ?? Guid.NewGuid().ToString();
            var txId = payment.TransactionId;

            _logger.LogInformation($"📨 Procesando TX {txId}");

            // ============================================
            // 1. VERIFICAR SI YA ESTÁ COMPLETADA
            // ============================================
            var existing = _nodeRegistry.GetTransaction(txId);
            if (existing != null && existing.Status == PaymentStatus.Completed)
            {
                _logger.LogInformation($"✅ TX {txId} ya completada");
                return existing;
            }

            // ============================================
            // 2. REGISTRAR TRANSACCIÓN (SI NO EXISTE)
            // ============================================
            if (existing == null)
            {
                var newPayment = new PaymentRequest
                {
                    TransactionId = txId,
                    Amount = payment.Amount,
                    FromAccount = payment.FromAccount,
                    ToAccount = payment.ToAccount,
                    Timestamp = DateTime.UtcNow,
                    Status = PaymentStatus.Pending
                };
                _nodeRegistry.RegisterTransaction(newPayment);
                _logger.LogInformation($"📝 TX {txId} registrada");
                payment = newPayment;
            }

            // ============================================
            // 3. USAR LOCK POR TRANSACTION ID
            // ============================================
            var lockObject = _processingLocks.GetOrAdd(txId, new object());

            lock (lockObject)
            {
                // Verificar nuevamente si ya está completada
                var currentCheck = _nodeRegistry.GetTransaction(txId);
                if (currentCheck != null && currentCheck.Status == PaymentStatus.Completed)
                {
                    _logger.LogInformation($"✅ TX {txId} ya completada (verificado en lock)");
                    return Task.FromResult(currentCheck).Result;
                }

                // Verificar quién tiene el lock
                var current = _nodeRegistry.GetTransaction(txId);
                if (current != null && !string.IsNullOrEmpty(current.ProcessingNode))
                {
                    if (current.ProcessingNode != _nodeId)
                    {
                        _logger.LogWarning($"⚠️ TX {txId} bloqueada por {current.ProcessingNode}");
                        // Esperar y devolver el estado actual
                        return Task.FromResult(current).Result;
                    }
                }
                else
                {
                    // Intentar obtener el lock
                    if (!_nodeRegistry.TryLockTransaction(txId, _nodeId))
                    {
                        _logger.LogWarning($"⚠️ No se pudo obtener lock para TX {txId}");
                        var final = _nodeRegistry.GetTransaction(txId);
                        return Task.FromResult(final ?? payment).Result;
                    }
                    _logger.LogInformation($"🔒 TX {txId} bloqueada por {_nodeId}");
                }
            }

            // ============================================
            // 4. PROCESAR TRANSACCIÓN
            // ============================================
            _logger.LogInformation($"🚀 Procesando TX {txId} en {_nodeId}");

            try
            {
                int processingTime = _random.Next(5000, 8000);
                _logger.LogInformation($"⏳ TX {txId} tomará {processingTime / 1000}s");

                // Procesar en pasos para mejor observabilidad
                int steps = 5;
                int stepTime = processingTime / steps;
                for (int i = 1; i <= steps; i++)
                {
                    await Task.Delay(stepTime);
                    _logger.LogDebug($"   Paso {i}/{steps} para TX {txId}");
                }

                // COMPLETAR
                payment.Status = PaymentStatus.Completed;
                payment.CompletedAt = DateTime.UtcNow;
                payment.ProcessingNode = _nodeId;

                _logger.LogInformation($"✅ TX {txId} COMPLETADA en {_nodeId}");

                // Limpiar el lock después de completar
                _processingLocks.TryRemove(txId, out _);

                return payment;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, $"❌ Falló TX {txId} en {_nodeId}");
                payment.Status = PaymentStatus.Failed;
                _processingLocks.TryRemove(txId, out _);
                await AttemptRecovery(payment);
                return payment;
            }
        }

        private async Task AttemptRecovery(PaymentRequest payment)
        {
            var txId = payment.TransactionId;
            _logger.LogInformation($"🔄 Intentando recuperar TX {txId}");

            var availableNodes = _nodeRegistry.GetAllNodes()
                .Where(n => n.Id != _nodeId && n.IsActive && !n.IsFailed)
                .ToList();

            foreach (var node in availableNodes)
            {
                try
                {
                    _logger.LogInformation($"🔀 Intentando recuperar TX {txId} en {node.Id}");
                    var response = await _httpClient.PostAsJsonAsync(
                        $"{node.Address}/api/payment/recover",
                        new { TransactionId = txId });

                    if (response.IsSuccessStatusCode)
                    {
                        var recovered = await response.Content.ReadFromJsonAsync<PaymentRequest>();
                        if (recovered?.Status == PaymentStatus.Completed)
                        {
                            _logger.LogInformation($"✅ TX {txId} RECUPERADA en {node.Id}");
                            var localTx = _nodeRegistry.GetTransaction(txId);
                            if (localTx != null)
                            {
                                localTx.Status = PaymentStatus.Completed;
                                localTx.CompletedAt = DateTime.UtcNow;
                                localTx.ProcessingNode = node.Id;
                            }
                            return;
                        }
                    }
                }
                catch (Exception ex)
                {
                    _logger.LogWarning($"⚠️ No se pudo recuperar en {node.Id}: {ex.Message}");
                }
            }
            _logger.LogError($"💀 No se pudo recuperar TX {txId}");
        }

        public async Task<PaymentRequest> RecoverTransactionAsync(string transactionId)
        {
            _logger.LogInformation($"🔄 Recuperando TX {transactionId} en {_nodeId}");

            var payment = _nodeRegistry.GetTransaction(transactionId);
            if (payment == null)
            {
                _logger.LogWarning($"⚠️ TX {transactionId} no encontrada");
                return new PaymentRequest { TransactionId = transactionId, Status = PaymentStatus.Failed };
            }

            if (payment.Status == PaymentStatus.Completed)
            {
                _logger.LogInformation($"✅ TX {transactionId} ya completada");
                return payment;
            }

            if (!_nodeRegistry.TryLockTransaction(transactionId, _nodeId))
            {
                _logger.LogWarning($"⚠️ TX {transactionId} bloqueada por {payment.ProcessingNode}");
                return payment;
            }

            _logger.LogInformation($"🔧 Procesando recuperación de TX {transactionId}");

            try
            {
                await Task.Delay(_random.Next(3000, 6000));
                payment.Status = PaymentStatus.Completed;
                payment.CompletedAt = DateTime.UtcNow;
                payment.ProcessingNode = _nodeId;

                _logger.LogInformation($"✅ TX {transactionId} RECUPERADA en {_nodeId}");
                return payment;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, $"❌ Recuperación de TX {transactionId} falló");
                payment.Status = PaymentStatus.Failed;
                return payment;
            }
        }
    }
}
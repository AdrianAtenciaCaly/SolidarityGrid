using SolidarityGrid.Models;
using System.Collections.Concurrent;

namespace SolidarityGrid.Services
{
    public class NodeRegistry
    {
        private readonly ConcurrentDictionary<string, NodeInfo> _nodes = new();
        private readonly ConcurrentDictionary<string, PaymentRequest> _transactions = new();
        private readonly ILogger<NodeRegistry> _logger;
        private readonly HttpClient _httpClient;
        private readonly string _nodeId;
        private readonly string _nodeAddress;

        public NodeRegistry(ILogger<NodeRegistry> logger, IHttpClientFactory httpClientFactory)
        {
            _logger = logger;
            _httpClient = httpClientFactory.CreateClient();
            _nodeId = Environment.GetEnvironmentVariable("NODE_ID") ??
                      $"node-{Guid.NewGuid():N}".Substring(0, 8);
            _nodeAddress = Environment.GetEnvironmentVariable("NODE_ADDRESS") ??
                           $"http://{_nodeId}:8080";

            _logger.LogInformation($"🚀 Inicializando NodeRegistry para {_nodeId}");

            RegisterNode(_nodeId);
            RegisterAllNodes();
        }

        private void RegisterAllNodes()
        {
            var allNodes = new Dictionary<string, string>
            {
                { "node1", "http://node1:8080" },
                { "node2", "http://node2:8080" },
                { "node3", "http://node3:8080" }
            };

            foreach (var node in allNodes)
            {
                if (node.Key == _nodeId) continue;

                _nodes.TryAdd(node.Key, new NodeInfo
                {
                    Id = node.Key,
                    IsActive = true,
                    IsFailed = false,
                    LastHeartbeat = DateTime.UtcNow,
                    Address = node.Value
                });
                _logger.LogInformation($"✅ Nodo {node.Key} registrado en {node.Value}");
            }

            _logger.LogInformation($"📊 Total nodos en cluster: {_nodes.Count}");
        }

        public void RegisterNode(string nodeId)
        {
            _nodes.TryAdd(nodeId, new NodeInfo
            {
                Id = nodeId,
                IsActive = true,
                IsFailed = false,
                LastHeartbeat = DateTime.UtcNow,
                Address = _nodeAddress
            });
            _logger.LogInformation($"✅ Nodo {nodeId} registrado en {_nodeAddress}");
        }

        public void UpdateHeartbeat(string nodeId)
        {
            if (_nodes.TryGetValue(nodeId, out var node))
            {
                node.LastHeartbeat = DateTime.UtcNow;
                node.IsFailed = false;
                node.IsActive = true;
                _logger.LogDebug($"💓 Heartbeat actualizado para {nodeId}");
            }
        }

        public void MarkNodeAsFailed(string nodeId)
        {
            if (_nodes.TryGetValue(nodeId, out var node))
            {
                node.IsFailed = true;
                node.IsActive = false;
                _logger.LogWarning($"⚠️ Nodo {nodeId} marcado como FALLIDO");
            }
        }

        public NodeInfo? GetNode(string nodeId)
        {
            return _nodes.TryGetValue(nodeId, out var node) ? node : null;
        }

        public IEnumerable<NodeInfo> GetAllNodes() => _nodes.Values;

        public DateTime? GetLastHeartbeat(string nodeId)
        {
            return _nodes.TryGetValue(nodeId, out var node) ? node.LastHeartbeat : null;
        }

        public void RegisterTransaction(PaymentRequest payment)
        {
            if (!_transactions.ContainsKey(payment.TransactionId))
            {
                _transactions.TryAdd(payment.TransactionId, payment);
                _logger.LogInformation($"💰 Transacción {payment.TransactionId} registrada");
            }
            else
            {
                _logger.LogDebug($"📝 Transacción {payment.TransactionId} ya registrada");
            }
        }

        public PaymentRequest? GetTransaction(string transactionId)
        {
            return _transactions.TryGetValue(transactionId, out var tx) ? tx : null;
        }

        public bool TryLockTransaction(string transactionId, string nodeId)
        {
            if (_transactions.TryGetValue(transactionId, out var tx))
            {
                lock (tx)
                {
                    // Si ya está completada, no se puede bloquear
                    if (tx.Status == PaymentStatus.Completed)
                    {
                        return false;
                    }

                    // Si el nodo actual ya tiene el lock, permitir
                    if (tx.ProcessingNode == nodeId)
                    {
                        _logger.LogDebug($"🔓 TX {transactionId} ya tiene lock de {nodeId}");
                        return true;
                    }

                    // Si está vacío, asignar
                    if (string.IsNullOrEmpty(tx.ProcessingNode))
                    {
                        tx.ProcessingNode = nodeId;
                        tx.Status = PaymentStatus.Processing;
                        tx.StartedAt = DateTime.UtcNow;
                        _logger.LogDebug($"🔒 TX {transactionId} bloqueada por {nodeId}");
                        return true;
                    }

                    // Verificar si el nodo que tiene el lock está fallido
                    var currentNode = GetNode(tx.ProcessingNode);
                    if (currentNode != null && currentNode.IsFailed)
                    {
                        _logger.LogWarning($"⚠️ Nodo {tx.ProcessingNode} está fallido, reasignando TX {transactionId} a {nodeId}");
                        tx.ProcessingNode = nodeId;
                        tx.Status = PaymentStatus.Processing;
                        tx.StartedAt = DateTime.UtcNow;
                        return true;
                    }

                    // El lock está ocupado por otro nodo activo
                    _logger.LogDebug($"🔒 TX {transactionId} bloqueada por {tx.ProcessingNode}");
                    return false;
                }
            }

            // Si no existe la transacción, crearla con lock
            var newTx = new PaymentRequest
            {
                TransactionId = transactionId,
                ProcessingNode = nodeId,
                Status = PaymentStatus.Processing,
                StartedAt = DateTime.UtcNow
            };
            _transactions.TryAdd(transactionId, newTx);
            _logger.LogDebug($"🔒 TX {transactionId} creada y bloqueada por {nodeId}");
            return true;
        }
        public List<string> GetPendingTransactionsForNode(string nodeId)
        {
            return _transactions.Values
                .Where(tx => tx.ProcessingNode == nodeId &&
                             tx.Status == PaymentStatus.Processing)
                .Select(tx => tx.TransactionId)
                .ToList();
        }
    }

    public class NodeInfo
    {
        public string Id { get; set; } = string.Empty;
        public bool IsActive { get; set; }
        public bool IsFailed { get; set; }
        public DateTime LastHeartbeat { get; set; }
        public string Address { get; set; } = string.Empty;
    }
}
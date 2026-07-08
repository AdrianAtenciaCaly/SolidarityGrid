# test-simulation.ps1
Write-Host "🧪 Iniciando Simulación de SolidarityGrid" -ForegroundColor Green

# Obtener el primer nodo
$NODE1 = "http://localhost:8081/api/payment"

Write-Host "`n📤 Enviando pago al nodo1..." -ForegroundColor Yellow

# Enviar un pago
$paymentBody = @{
    amount = 100.50
    fromAccount = "ACC-001"
    toAccount = "ACC-002"
} | ConvertTo-Json

try {
    $response = Invoke-RestMethod -Uri "$NODE1/pay" -Method Post -Body $paymentBody -ContentType "application/json"
    $transactionId = $response.transactionId
    Write-Host "✅ Pago enviado! TX: $transactionId" -ForegroundColor Green
    
    Write-Host "`n⏳ Esperando 3 segundos antes de matar node1..." -ForegroundColor Yellow
    Start-Sleep -Seconds 3
    
    Write-Host "`n💥 Matando contenedor node1..." -ForegroundColor Red
    docker stop solidarity-node1
    
    Write-Host "`n⏳ Esperando recuperación (15 segundos)..." -ForegroundColor Yellow
    Start-Sleep -Seconds 15
    
    Write-Host "`n🔍 Verificando estado de la transacción..." -ForegroundColor Yellow
    
    # Verificar estado en node2
    $statusNode2 = Invoke-RestMethod -Uri "http://localhost:8082/api/payment/status" -Method Get
    Write-Host "`n📊 Estado del Node2:" -ForegroundColor Cyan
    $statusNode2 | ConvertTo-Json -Depth 3
    
    # Verificar estado en node3
    $statusNode3 = Invoke-RestMethod -Uri "http://localhost:8083/api/payment/status" -Method Get
    Write-Host "`n📊 Estado del Node3:" -ForegroundColor Cyan
    $statusNode3 | ConvertTo-Json -Depth 3
    
    Write-Host "`n✅ Simulación completada!" -ForegroundColor Green
} catch {
    Write-Host "❌ Error: $_" -ForegroundColor Red
}
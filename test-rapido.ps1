# test-rapido.ps1
Clear-Host
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  PRUEBA RÁPIDA - IDEMPOTENCIA" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "Enviando pago..." -ForegroundColor Yellow

$payment = @{
    amount = 100.50
    fromAccount = "ACC-001"
    toAccount = "ACC-002"
} | ConvertTo-Json

try {
    $response = Invoke-RestMethod -Uri "http://localhost:8081/api/payment/pay" -Method Post -Body $payment -ContentType "application/json" -TimeoutSec 60
    $txId = $response.transactionId
    Write-Host "[OK] TX: $txId" -ForegroundColor Green
    Write-Host "[OK] Estado: $($response.status)" -ForegroundColor Green
    Write-Host "[OK] Procesado por: $($response.processingNode)" -ForegroundColor Green
} catch {
    Write-Host "[ERROR] Error: $($_.Exception.Message)" -ForegroundColor Red
    exit
}

Write-Host ""
Write-Host "Verificando ocurrencias en logs..." -ForegroundColor Yellow
Start-Sleep -Seconds 2

$count1 = (docker logs solidarity-node1 2>$null | Select-String -Pattern $txId).Count
$count2 = (docker logs solidarity-node2 | Select-String -Pattern $txId).Count
$count3 = (docker logs solidarity-node3 | Select-String -Pattern $txId).Count

Write-Host "Node1: $count1 ocurrencia(s)" -ForegroundColor Cyan
Write-Host "Node2: $count2 ocurrencia(s)" -ForegroundColor Cyan
Write-Host "Node3: $count3 ocurrencia(s)" -ForegroundColor Cyan

if ($count1 -eq 1 -and $count2 -eq 0 -and $count3 -eq 0) {
    Write-Host ""
    Write-Host "[OK]  IDEMPOTENCIA: La transacción aparece UNA SOLA VEZ" -ForegroundColor Green
} elseif ($count1 -le 2 -and $count2 -le 1 -and $count3 -eq 0) {
    Write-Host ""
    Write-Host "[OK]  IDEMPOTENCIA: Transacción procesada correctamente" -ForegroundColor Green
    Write-Host "   (Node1: $count1, Node2: $count2, Node3: $count3)" -ForegroundColor Gray
} else {
    Write-Host ""
    Write-Host "[WARNING]  Posible doble procesamiento:" -ForegroundColor Yellow
    Write-Host "   Node1: $count1, Node2: $count2, Node3: $count3" -ForegroundColor Yellow
}

Read-Host "`nPresiona Enter para salir"
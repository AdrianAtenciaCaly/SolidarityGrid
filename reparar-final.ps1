# reparar-completo.ps1
Clear-Host
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  REPARACION COMPLETA - SOLIDARITYGRID" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

Write-Host " Asegúrate de haber actualizado:" -ForegroundColor Yellow
Write-Host "  1. HeartbeatService.cs" -ForegroundColor Yellow
Write-Host "  2. NodeRegistry.cs" -ForegroundColor Yellow
Write-Host "  3. PaymentProcessor.cs" -ForegroundColor Yellow
Write-Host ""

Read-Host "¿Ya actualizaste los archivos? Presiona Enter para continuar"

Write-Host ""
Write-Host "[1] Deteniendo contenedores..." -ForegroundColor Yellow
docker-compose down -v

Write-Host ""
Write-Host "[2] Reconstruyendo imágenes..." -ForegroundColor Yellow
docker-compose build --no-cache

Write-Host ""
Write-Host "[3] Levantando los 3 nodos..." -ForegroundColor Yellow
docker-compose up -d

Write-Host ""
Write-Host "[4] Esperando 20 segundos..." -ForegroundColor Yellow
Start-Sleep -Seconds 20

Write-Host ""
Write-Host "[5] Verificando contenedores:" -ForegroundColor Cyan
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

Write-Host ""
Write-Host "[6] Verificando estado del cluster:" -ForegroundColor Cyan
try {
    $status = Invoke-RestMethod -Uri http://localhost:8081/api/payment/status -ErrorAction Stop -TimeoutSec 15
    Write-Host "[OK] Nodos activos: $($status.activeNodes)/$($status.totalNodes)" -ForegroundColor Green
    Write-Host ""
    foreach ($node in $status.nodes) {
        $estado = if ($node.isActive) { "[ACTIVO]" } else { "[INACTIVO]" }
        $fallo = if ($node.isFailed) { "[FALLIDO]" } else { "[OK]" }
        Write-Host "   $($node.id): $estado - $fallo" -ForegroundColor White
        Write-Host "      Dirección: $($node.address)" -ForegroundColor Gray
        Write-Host "      Heartbeat: $($node.lastHeartbeat)" -ForegroundColor Gray
    }
} catch {
    Write-Host "[ERROR] No se pudo obtener el estado: $($_.Exception.Message)" -ForegroundColor Red
}

Write-Host ""
if ($status.activeNodes -eq 3) {
    Write-Host "========================================" -ForegroundColor Green
    Write-Host "  REPARACION COMPLETADA EXITOSAMENTE" -ForegroundColor Green
    Write-Host "   LOS 3 NODOS ESTAN ACTIVOS" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    Write-Host ""
    Write-Host "Ahora ejecuta: .\validar.ps1" -ForegroundColor Yellow
} else {
    Write-Host "========================================" -ForegroundColor Red
    Write-Host "   REPARACION INCOMPLETA" -ForegroundColor Red
    Write-Host "   SOLO HAY $($status.activeNodes) NODO(S) ACTIVO(S)" -ForegroundColor Red
    Write-Host "========================================" -ForegroundColor Red
    Write-Host ""
    Write-Host "=== LOGS DE TODOS LOS NODOS ===" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "--- NODE1 ---" -ForegroundColor Yellow
    docker logs solidarity-node1 --tail 10
    Write-Host ""
    Write-Host "--- NODE2 ---" -ForegroundColor Yellow
    docker logs solidarity-node2 --tail 10
    Write-Host ""
    Write-Host "--- NODE3 ---" -ForegroundColor Yellow
    docker logs solidarity-node3 --tail 10
}

Read-Host "`nPresiona Enter para salir"
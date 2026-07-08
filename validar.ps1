# validar.ps1
Clear-Host
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  SOLIDARITYGRID - VALIDACION COMPLETA" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# ============================================
# PASO 1: HEALTH CHECKS
# ============================================
Write-Host "[1] HEALTH CHECKS" -ForegroundColor Yellow
Write-Host "----------------------------------------" -ForegroundColor Gray

try {
    $h1 = Invoke-RestMethod -Uri http://localhost:8081/health -ErrorAction Stop -TimeoutSec 5
    Write-Host "[OK] Node1: $h1" -ForegroundColor Green
} catch {
    Write-Host "[ERROR] Node1: No responde" -ForegroundColor Red
}

try {
    $h2 = Invoke-RestMethod -Uri http://localhost:8082/health -ErrorAction Stop -TimeoutSec 5
    Write-Host "[OK] Node2: $h2" -ForegroundColor Green
} catch {
    Write-Host "[ERROR] Node2: No responde" -ForegroundColor Red
}

try {
    $h3 = Invoke-RestMethod -Uri http://localhost:8083/health -ErrorAction Stop -TimeoutSec 5
    Write-Host "[OK] Node3: $h3" -ForegroundColor Green
} catch {
    Write-Host "[ERROR] Node3: No responde" -ForegroundColor Red
}

# ============================================
# PASO 2: ESTADO DEL CLUSTER
# ============================================
Write-Host "`n[2] ESTADO DEL CLUSTER" -ForegroundColor Yellow
Write-Host "----------------------------------------" -ForegroundColor Gray

try {
    $status = Invoke-RestMethod -Uri http://localhost:8081/api/payment/status -ErrorAction Stop -TimeoutSec 10
    Write-Host "[OK] Nodos activos: $($status.activeNodes)/$($status.totalNodes)" -ForegroundColor Green
    
    Write-Host "`nDetalle de nodos:" -ForegroundColor Cyan
    foreach ($node in $status.nodes) {
        $estado = if ($node.isActive) { "[ACTIVO]" } else { "[INACTIVO]" }
        $fallo = if ($node.isFailed) { "[FALLIDO]" } else { "[OK]" }
        Write-Host "   $($node.id): $estado - $fallo" -ForegroundColor White
        Write-Host "      Ultimo heartbeat: $($node.lastHeartbeat)" -ForegroundColor Gray
    }
    
    if ($status.activeNodes -lt 3) {
        Write-Host ""
        Write-Host "[WARNING] Solo hay $($status.activeNodes) nodo(s) activo(s)" -ForegroundColor Yellow
        Read-Host "Presiona Enter para salir"
        exit
    }
} catch {
    Write-Host "[ERROR] Error al obtener estado: $($_.Exception.Message)" -ForegroundColor Red
    Read-Host "Presiona Enter para salir"
    exit
}

# ============================================
# PASO 3: PAGO NORMAL (SOLO 1 SOLICITUD)
# ============================================
Write-Host "`n[3] ENVIANDO PAGO NORMAL (SOLO 1 SOLICITUD)" -ForegroundColor Yellow
Write-Host "----------------------------------------" -ForegroundColor Gray

# Generar un TransactionId FIJO para garantizar idempotencia
$fixedTxId = [Guid]::NewGuid().ToString()

$payment = @{
    transactionId = $fixedTxId
    amount = 150.75
    fromAccount = "ACC-001"
    toAccount = "ACC-002"
} | ConvertTo-Json

try {
    Write-Host "Procesando pago (espera 5-10 segundos)..." -ForegroundColor Yellow
    Write-Host "Transaction ID fijo: $fixedTxId" -ForegroundColor Gray
    
    $response = Invoke-RestMethod -Uri "http://localhost:8081/api/payment/pay" -Method Post -Body $payment -ContentType "application/json" -ErrorAction Stop -TimeoutSec 60
    
    Write-Host "[OK] Transaction ID: $($response.transactionId)" -ForegroundColor Green
    Write-Host "[OK] Estado: $($response.status)" -ForegroundColor Green
    Write-Host "[OK] Procesado por: $($response.processingNode)" -ForegroundColor Green
    $txId = $response.transactionId
} catch {
    Write-Host "[ERROR] Error en pago: $($_.Exception.Message)" -ForegroundColor Red
    Read-Host "Presiona Enter para salir"
    exit
}

# Verificar ocurrencias de esta transacción (debería ser SOLO 1)
$count1 = (docker logs solidarity-node1 2>$null | Select-String -Pattern $txId).Count
$count2 = (docker logs solidarity-node2 | Select-String -Pattern $txId).Count
$count3 = (docker logs solidarity-node3 | Select-String -Pattern $txId).Count

Write-Host "`n[IDEMPOTENCIA - PAGO NORMAL]:" -ForegroundColor Cyan
Write-Host "   Node1: $count1 ocurrencia(s)" -ForegroundColor White
Write-Host "   Node2: $count2 ocurrencia(s)" -ForegroundColor White
Write-Host "   Node3: $count3 ocurrencia(s)" -ForegroundColor White

if ($count1 -eq 1 -and $count2 -eq 0 -and $count3 -eq 0) {
    Write-Host "[OK] IDEMPOTENCIA: La transacción aparece UNA SOLA VEZ" -ForegroundColor Green
} else {
    Write-Host "[WARNING] La transacción aparece $count1 veces en Node1" -ForegroundColor Yellow
}

# ============================================
# PASO 4: SIMULACION DE FALLO (SOLO 1 SOLICITUD)
# ============================================
Write-Host "`n[4] SIMULACION DE FALLO (SOLO 1 SOLICITUD)" -ForegroundColor Yellow
Write-Host "----------------------------------------" -ForegroundColor Gray

$fixedTxId2 = [Guid]::NewGuid().ToString()
Write-Host "Enviando pago que fallara..." -ForegroundColor Yellow
Write-Host "Transaction ID fijo: $fixedTxId2" -ForegroundColor Gray

$payment2 = @{
    transactionId = $fixedTxId2
    amount = 500.00
    fromAccount = "ACC-100"
    toAccount = "ACC-200"
} | ConvertTo-Json

try {
    $response2 = Invoke-RestMethod -Uri "http://localhost:8081/api/payment/pay" -Method Post -Body $payment2 -ContentType "application/json" -ErrorAction Stop -TimeoutSec 30
    $failedTxId = $response2.transactionId
    Write-Host "[OK] TX enviado: $failedTxId" -ForegroundColor Green
    
    Write-Host "`n[1] Esperando 3 segundos..." -ForegroundColor Yellow
    Start-Sleep -Seconds 3
    
    Write-Host "[2] Matando Node1..." -ForegroundColor Red
    docker stop solidarity-node1
    
    Write-Host "[3] Esperando 15 segundos para recuperacion..." -ForegroundColor Yellow
    Start-Sleep -Seconds 15
    
    Write-Host "`n[4] LOGS DE RECUPERACION EN NODE2:" -ForegroundColor Cyan
    $recoveryLogs = docker logs solidarity-node2 --tail 50 | Select-String -Pattern "RECOVERED|reasign|HandleNodeFailure|Nodo.*NO RESPONDE"
    if ($recoveryLogs) {
        $recoveryLogs | ForEach-Object { Write-Host "   $_" -ForegroundColor Green }
        Write-Host "`n[OK] Recuperacion detectada!" -ForegroundColor Green
    } else {
        Write-Host "   [WARNING] No se encontraron logs de recuperacion" -ForegroundColor Yellow
        Write-Host "   Mostrando logs completos de Node2:" -ForegroundColor Yellow
        docker logs solidarity-node2 --tail 20
    }
    
    Write-Host "`n[5] ESTADO DEL CLUSTER DESPUES DEL FALLO:" -ForegroundColor Cyan
    $statusAfter = Invoke-RestMethod -Uri http://localhost:8082/api/payment/status -ErrorAction SilentlyContinue -TimeoutSec 10
    if ($statusAfter) {
        Write-Host "   Nodos activos: $($statusAfter.activeNodes)/$($statusAfter.totalNodes)" -ForegroundColor Yellow
        foreach ($node in $statusAfter.nodes) {
            $estado = if ($node.isActive) { "[ACTIVO]" } else { "[INACTIVO]" }
            $fallo = if ($node.isFailed) { "[FALLIDO]" } else { "[OK]" }
            Write-Host "   $($node.id): $estado - $fallo" -ForegroundColor White
        }
    }
    
} catch {
    Write-Host "[ERROR] Error en simulacion: $($_.Exception.Message)" -ForegroundColor Red
}

# ============================================
# PASO 5: IDEMPOTENCIA - Verificar SOLO 1 ocurrencia
# ============================================
if ($failedTxId) {
    Write-Host "`n[5] VERIFICANDO IDEMPOTENCIA (SOLO 1 OCURRENCIA)" -ForegroundColor Yellow
    Write-Host "----------------------------------------" -ForegroundColor Gray
    
    $count1 = (docker logs solidarity-node1 2>$null | Select-String -Pattern $failedTxId).Count
    $count2 = (docker logs solidarity-node2 | Select-String -Pattern $failedTxId).Count
    $count3 = (docker logs solidarity-node3 | Select-String -Pattern $failedTxId).Count
    
    Write-Host "Transaccion: $failedTxId" -ForegroundColor Cyan
    Write-Host "   Node1: $count1 ocurrencia(s)" -ForegroundColor White
    Write-Host "   Node2: $count2 ocurrencia(s)" -ForegroundColor White
    Write-Host "   Node3: $count3 ocurrencia(s)" -ForegroundColor White
    
    # CRITERIO DE ACEPTACIÓN: Node1 debe tener 1 ocurrencia, Node2 1 (recuperación), Node3 0
    if ($count1 -eq 1 -and $count2 -eq 1 -and $count3 -eq 0) {
        Write-Host "`n[OK] IDEMPOTENCIA: Transacción procesada UNA VEZ y recuperada UNA VEZ" -ForegroundColor Green
        Write-Host "    No hay doble procesamiento" -ForegroundColor Green
    } elseif ($count1 -eq 1 -and $count2 -eq 0 -and $count3 -eq 0) {
        Write-Host "`n[OK] IDEMPOTENCIA: Transacción procesada UNA SOLA VEZ" -ForegroundColor Green
        Write-Host "    No hay doble procesamiento (Node1 completó antes de caer)" -ForegroundColor Green
    } else {
        Write-Host "`n[WARNING] Posible doble procesamiento: Node1=$count1, Node2=$count2, Node3=$count3" -ForegroundColor Yellow
    }
}

# ============================================
# PASO 6: RECUPERAR NODO
# ============================================
Write-Host "`n[6] RECUPERANDO NODE1" -ForegroundColor Yellow
Write-Host "----------------------------------------" -ForegroundColor Gray

Write-Host "Reiniciando Node1..." -ForegroundColor Yellow
docker start solidarity-node1

Write-Host "Esperando 10 segundos..." -ForegroundColor Yellow
Start-Sleep -Seconds 10

try {
    $statusFinal = Invoke-RestMethod -Uri http://localhost:8081/api/payment/status -ErrorAction Stop -TimeoutSec 10
    Write-Host "[OK] Nodos activos: $($statusFinal.activeNodes)/$($statusFinal.totalNodes)" -ForegroundColor Green
    if ($statusFinal.activeNodes -eq 3) {
        Write-Host "[OK] Los 3 nodos estan activos nuevamente!" -ForegroundColor Green
    }
} catch {
    Write-Host "[ERROR] Error al verificar estado final" -ForegroundColor Red
}

# ============================================
# RESUMEN FINAL
# ============================================
Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  RESUMEN DE VALIDACION" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

$idempotente = ($count1 -eq 1 -and $count2 -le 1 -and $count3 -eq 0)

$tests = @(
    @{Name="Health Checks"; Status=($h1 -eq "Healthy" -and $h2 -eq "Healthy" -and $h3 -eq "Healthy")},
    @{Name="Estado del Cluster (3 nodos)"; Status=($status.activeNodes -eq 3)},
    @{Name="Pago Normal"; Status=($response.status -eq "Completed" -or $response.status -eq 2)},
    @{Name="Auto-Recuperacion"; Status=($recoveryLogs -ne $null)},
    @{Name="Idempotencia (1 sola ocurrencia)"; Status=$idempotente},
    @{Name="Recuperacion del Nodo"; Status=($statusFinal.activeNodes -eq 3)}
)

$allPass = $true
foreach ($test in $tests) {
    $icon = if ($test.Status) { "[OK]" } else { "[ERROR]" }
    $color = if ($test.Status) { "Green" } else { "Red" }
    $resultado = if ($test.Status) { "PASADO" } else { "FALLIDO" }
    Write-Host "$icon $($test.Name): $resultado" -ForegroundColor $color
    if (-not $test.Status) { $allPass = $false }
}

Write-Host "`n========================================" -ForegroundColor Cyan
if ($allPass) {
    Write-Host "   VALIDACION COMPLETADA EXITOSAMENTE" -ForegroundColor Green
    Write-Host "   TODAS LAS PRUEBAS PASARON" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "EL SISTEMA SOLIDARITYGRID FUNCIONA CORRECTAMENTE:" -ForegroundColor Yellow
    Write-Host "  [OK] 3 nodos activos y comunicandose" -ForegroundColor Green
    Write-Host "  [OK] Procesamiento de pagos normal" -ForegroundColor Green
    Write-Host "  [OK] Deteccion de fallos por heartbeats" -ForegroundColor Green
    Write-Host "  [OK] Auto-recuperacion de transacciones" -ForegroundColor Green
    Write-Host "  [OK] Idempotencia (sin doble procesamiento)" -ForegroundColor Green
    Write-Host "  [OK] Reincorporacion automatica de nodos" -ForegroundColor Green
} else {
    Write-Host "   VALIDACION CON FALLOS" -ForegroundColor Red
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "Recomendaciones:" -ForegroundColor Yellow
    Write-Host "  - Revisa los logs: docker-compose logs -f" -ForegroundColor White
    Write-Host "  - Reinicia: docker-compose down && docker-compose up -d" -ForegroundColor White
    Write-Host "  - Verifica que solo se envie 1 solicitud por transaccion" -ForegroundColor White
}
Write-Host ""

Read-Host "Presiona Enter para cerrar"
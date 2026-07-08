# clean-rebuild.ps1
Write-Host "=========================================" -ForegroundColor Cyan
Write-Host "  LIMPIEZA Y RECONSTRUCCIÓN TOTAL" -ForegroundColor Cyan
Write-Host "=========================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "[1/5] Deteniendo todos los contenedores..." -ForegroundColor Yellow
docker-compose down -v

Write-Host ""
Write-Host "[2/5] Eliminando imágenes viejas..." -ForegroundColor Yellow
docker rmi solidaritygrid-node1 solidaritygrid-node2 solidaritygrid-node3 -f 2>$null

Write-Host ""
Write-Host "[3/5] Limpiando caché de Docker..." -ForegroundColor Yellow
docker system prune -af

Write-Host ""
Write-Host "[4/5] Compilando localmente con Main explícito..." -ForegroundColor Yellow
Set-Location src\SolidarityGrid
dotnet clean
dotnet restore
dotnet build -c Release --no-restore

if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ Error en compilación local. Verifica Program.cs" -ForegroundColor Red
    Set-Location ..\..
    exit 1
}

Write-Host "✅ Compilación local exitosa!" -ForegroundColor Green
Set-Location ..\..

Write-Host ""
Write-Host "[5/5] Construyendo contenedores desde cero..." -ForegroundColor Yellow
docker-compose build --no-cache
docker-compose up -d

Write-Host ""
Write-Host "Esperando 10 segundos para que los nodos inicien..." -ForegroundColor Yellow
Start-Sleep -Seconds 10

Write-Host ""
Write-Host "Verificando estado..." -ForegroundColor Green
$nodes = @(
    @{Name="Node1"; Port=8081},
    @{Name="Node2"; Port=8082},
    @{Name="Node3"; Port=8083}
)

foreach ($node in $nodes) {
    try {
        $response = Invoke-WebRequest -Uri "http://localhost:$($node.Port)/health" -UseBasicParsing -TimeoutSec 5
        if ($response.StatusCode -eq 200) {
            Write-Host "✅ $($node.Name): Healthy" -ForegroundColor Green
        }
    } catch {
        Write-Host "❌ $($node.Name): No responde" -ForegroundColor Red
        Write-Host "   Ver logs: docker logs solidarity-node$($node.Name.ToLower().Replace('node',''))" -ForegroundColor Yellow
    }
}

Write-Host ""
Write-Host "=========================================" -ForegroundColor Cyan
Write-Host "✅ Proceso completado!" -ForegroundColor Green
Write-Host "=========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Para ver logs: docker-compose logs -f" -ForegroundColor Yellow
Write-Host "Para probar: .\test-simulation.ps1" -ForegroundColor Yellow
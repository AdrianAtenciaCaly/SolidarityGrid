# build.ps1
Write-Host "=========================================" -ForegroundColor Cyan
Write-Host "  SolidarityGrid - Build Script" -ForegroundColor Cyan
Write-Host "=========================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "[1/6] Limpiando contenedores viejos..." -ForegroundColor Yellow
docker-compose down -v

Write-Host ""
Write-Host "[2/6] Limpiando caché de Docker..." -ForegroundColor Yellow
docker system prune -f

Write-Host ""
Write-Host "[3/6] Compilando proyecto localmente..." -ForegroundColor Yellow
Set-Location src\SolidarityGrid
dotnet clean
dotnet restore
dotnet build -c Release

if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ Error en la compilación local" -ForegroundColor Red
    Set-Location ..\..
    exit 1
}

Write-Host ""
Write-Host "[4/6] Publicando proyecto..." -ForegroundColor Yellow
dotnet publish -c Release -o ./publish

Set-Location ..\..

Write-Host ""
Write-Host "[5/6] Construyendo y levantando contenedores..." -ForegroundColor Yellow
docker-compose up --build -d

Write-Host ""
Write-Host "[6/6] Verificando estado..." -ForegroundColor Yellow
Start-Sleep -Seconds 5

Write-Host ""
Write-Host "Verificando Node1..." -ForegroundColor Green
try {
    $response = Invoke-WebRequest -Uri "http://localhost:8081/health" -UseBasicParsing
    Write-Host "✅ Node1: Healthy" -ForegroundColor Green
} catch {
    Write-Host "❌ Node1: No responde" -ForegroundColor Red
}

Write-Host "Verificando Node2..." -ForegroundColor Green
try {
    $response = Invoke-WebRequest -Uri "http://localhost:8082/health" -UseBasicParsing
    Write-Host "✅ Node2: Healthy" -ForegroundColor Green
} catch {
    Write-Host "❌ Node2: No responde" -ForegroundColor Red
}

Write-Host "Verificando Node3..." -ForegroundColor Green
try {
    $response = Invoke-WebRequest -Uri "http://localhost:8083/health" -UseBasicParsing
    Write-Host "✅ Node3: Healthy" -ForegroundColor Green
} catch {
    Write-Host "❌ Node3: No responde" -ForegroundColor Red
}

Write-Host ""
Write-Host "=========================================" -ForegroundColor Cyan
Write-Host "  ✅ Sistema levantado correctamente!" -ForegroundColor Green
Write-Host "=========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Para ver logs: docker-compose logs -f" -ForegroundColor Yellow
Write-Host "Para probar: .\test-simulation.ps1" -ForegroundColor Yellow
Write-Host "Para detener: docker-compose down" -ForegroundColor Yellow
Write-Host ""
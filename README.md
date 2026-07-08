# SolidarityGrid - Sistema de Pagos Distribuido Auto-Curativo

[![.NET](https://img.shields.io/badge/.NET-8.0-512BD4)](https://dotnet.microsoft.com/) [![Docker](https://img.shields.io/badge/Docker-Compose-2496ED)](https://www.docker.com/) [![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

---

## 📖 Descripción

SolidarityGrid es una red de procesamiento de pagos distribuida diseñada bajo una filosofía de **cooperación y supervivencia colectiva**. Los nodos se monitorean mutuamente y asumen la responsabilidad de las transacciones cuando un compañero falla. **Filosofía:** *"Los nodos no son simples trabajadores aislados; son compañeros que vigilan la salud de sus pares."*

---

## 🎯 Contexto del Negocio

**El Problema:** En un ecosistema financiero tradicional, confiamos en un servidor central (Broker) para orquestar las transacciones. Pero en entornos inestables o descentralizados, depender de un solo líder es un riesgo fatal. **La Solución:** SolidarityGrid elimina este punto único de fallo mediante una red de nodos cooperativos donde: ✅ Cada nodo vigila la salud de sus pares ✅ Si un nodo cae, otro asume su carga automáticamente ✅ El usuario final nunca pierde su dinero ni su tiempo ✅ No hay un único punto de fallo en el sistema

---

## 🏗️ Arquitectura del Sistema

### Diagrama de Arquitectura General



### Componentes Principales

| Componente | Descripción | Responsabilidad |
|------------|-------------|-----------------|
| **NodeRegistry** | Registro de nodos y transacciones | Mantiene el estado del cluster |
| **HeartbeatService** | Monitoreo continuo de nodos | Detecta nodos caídos (cada 3s) |
| **PaymentProcessor** | Procesamiento y recuperación | Gestiona pagos y recuperaciones |
| **PaymentController** | API REST | Recibe solicitudes de clientes |

### Flujo de Procesamiento de un Pago

CLIENTE → NODO 1 → Genera TransactionId → Registra transacción → Intenta bloquear → ¿Se pudo bloquear? → SÍ → Procesa (5-10s) → Completa → CLIENTE (Respuesta)


### Flujo de Recuperación (Chaos Engineering)
CLIENTE → NODO 1 (Procesando) → docker stop solidarity-node1 → NODO 2 detecta caída → NODO 2 busca transacciones pendientes → NODO 2 asume la transacción → NODO 2 completa → CLIENTE (Respuesta)

---

## 🔧 Estrategias de Consenso y Comunicación

### 1. Heartbeats (Detección de Fallos)
- **Frecuencia:** Cada 3 segundos
- **Timeout:** 10 segundos sin heartbeat = nodo caído
- **Reactivación:** El nodo se reincorpora automáticamente al reiniciar
- **Verificación:** HTTP check adicional antes de marcar como fallido

### 2. Bloqueo Distribuido (Idempotencia)
- **Lock por TransactionId:** Cada transacción tiene un dueño (ProcessingNode)
- **Verificación previa:** Se verifica si ya está completada antes de procesar
- **Cache local:** Transacciones completadas se guardan en memoria
- **Evita Double Spending:** Una transacción solo se procesa una vez

### 3. Recuperación Automática
- **Detección:** Heartbeats detectan nodos caídos
- **Reasignación:** Transacciones pendientes se reasignan a nodos activos
- **Completado:** La transacción se marca como "Completada" una sola vez
- **Tiempo:** Recuperación en ~15 segundos

### 4. Estados de una Transacción
PENDING → (TryLockTransaction) → PROCESSING → (Process 5-10s) → COMPLETED → (Cache) → CACHE
↑
Si Nodo Dueño falla
│
Nodo vecino lo toma


---

## 📁 Estructura del Proyecto
SolidarityGrid/
├── 📄 docker-compose.yml # Orquestación de contenedores
├── 📄 README.md # Este archivo
├── 📄 LICENSE # Licencia MIT
├── 📂 src/
│ └── 📂 SolidarityGrid/
│ ├── 📄 Dockerfile # Dockerfile del nodo
│ ├── 📄 Program.cs # Punto de entrada (Main)
│ ├── 📄 SolidarityGrid.csproj # Proyecto .NET 8
│ ├── 📂 Models/
│ │ ├── 📄 PaymentRequest.cs # Modelo de solicitud de pago
│ │ └── 📄 PaymentTransaction.cs # Modelo de transacción
│ ├── 📂 Services/
│ │ ├── 📄 NodeRegistry.cs # Registro de nodos y transacciones
│ │ ├── 📄 HeartbeatService.cs # Heartbeats (BackgroundService)
│ │ └── 📄 PaymentProcessor.cs # Procesamiento de pagos
│ └── 📂 Controllers/
│ └── 📄 PaymentController.cs # API REST (Controllers)
├── 📂 Scripts/
│ ├── 📄 validar.ps1 # Validación completa (todas las pruebas)
│ └── 
└── 


---

## 🚀 GUÍA COMPLETA DE INSTALACIÓN Y PRUEBAS

### Prerrequisitos

| Requisito | Versión | Verificación |
|-----------|---------|--------------|
| **Docker** | 24.x.x o superior | `docker --version` |
| **Docker Compose** | v2.x.x o superior | `docker-compose --version` |
| **.NET SDK** | 8.0.x (opcional) | `dotnet --version` |
| **PowerShell** | 5.1 o superior | `$PSVersionTable.PSVersion` |

---

### 📦 PASO 1: LEVANTAR EL SISTEMA

```bash
# Navegar al proyecto
cd SolidarityGrid

# Construir y levantar los 3 nodos
docker-compose up --build -d

# Verificar que los contenedores están corriendo
docker ps

# Verificar que los 3 nodos responden
curl http://localhost:8081/health
curl http://localhost:8082/health
curl http://localhost:8083/health

Salida esperada:

CONTAINER ID   IMAGE                    STATUS          PORTS
xxxxxxxxxxxx   solidaritygrid-node1     Up 5 seconds    0.0.0.0:8081->8080/tcp
xxxxxxxxxxxx   solidaritygrid-node2     Up 5 seconds    0.0.0.0:8082->8080/tcp
xxxxxxxxxxxx   solidaritygrid-node3     Up 5 seconds    0.0.0.0:8083->8080/tcp

Healthy
Healthy
Healthy

Si hay cambios y necesitas reconstruir:

docker-compose down -v
docker-compose build --no-cache
docker-compose up -d


🧪 PASO 2: VERIFICAR QUE TODO FUNCIONA

# Verificar estado del cluster (PowerShell)
Invoke-RestMethod -Uri http://localhost:8081/api/payment/status | ConvertTo-Json -Depth 3

# O usando curl (CMD)
curl http://localhost:8081/api/payment/status

Salida esperada:

{
  "nodeId": "node1",
  "activeNodes": 3,
  "totalNodes": 3,
  "nodes": [
    {"id": "node1", "isActive": true, "isFailed": false},
    {"id": "node2", "isActive": true, "isFailed": false},
    {"id": "node3", "isActive": true, "isFailed": false}
  ]
}

💰 PASO 3: PROBAR PAGO NORMAL
PowerShell:

$payment = @{ amount = 150.75; fromAccount = "ACC-001"; toAccount = "ACC-002" } | ConvertTo-Json
Invoke-RestMethod -Uri "http://localhost:8081/api/payment/pay" -Method Post -Body $payment -ContentType "application/json" | ConvertTo-Json -Depth 3

Salida esperada:

{
  "transactionId": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "amount": 150.75,
  "status": "Completed",
  "processingNode": "node1",
  "startedAt": "2026-07-08T14:00:00Z",
  "completedAt": "2026-07-08T14:00:07Z"
}

💥 PASO 4: SIMULAR FALLO (EL RETO PRINCIPAL)
Opción A: Script automático (Recomendado)

powershell
.\test-simulation.ps1
Opción B: Manual paso a paso

Terminal 1 - Ver logs:

bash
docker-compose logs -f
Terminal 2 - Ejecutar simulación:

powershell
# 1. Enviar pago
$payment = @{ amount = 500.00; fromAccount = "ACC-100"; toAccount = "ACC-200" } | ConvertTo-Json
$response = Invoke-RestMethod -Uri "http://localhost:8081/api/payment/pay" -Method Post -Body $payment -ContentType "application/json"
$txId = $response.transactionId
Write-Host "✅ TX: $txId"

# 2. Esperar 3 segundos
Start-Sleep -Seconds 3

# 3. Matar Node1 (simular fallo)
docker stop solidarity-node1

# 4. Esperar 15 segundos para recuperación
Start-Sleep -Seconds 15

# 5. Verificar logs de recuperación
docker logs solidarity-node2 --tail 30 | Select-String -Pattern "RECOVERED|failure|DOWN"
Salida esperada en logs:

text
[Node 2]: ⚠️ Nodo node1 NO RESPONDE! Último heartbeat: 2026-07-08T14:23:45Z
[Node 2]: 🔄 Manejando fallo del nodo node1
[Node 2]: 📋 Reasignando transacción a1b2c3d4... del nodo fallido
[Node 2]: ✅ TX a1b2c3d4... RECUPERADA exitosamente en node2
📊 PASO 5: VALIDACIÓN COMPLETA
powershell
# Ejecutar todas las pruebas automáticas
.\validar.ps1
Pruebas que ejecuta:

#	Prueba	Descripción
1	Health Checks	Verifica los 3 nodos responden
2	Estado del Cluster	Verifica 3 nodos activos
3	Pago Normal	Procesa un pago exitosamente
4	Simulación de Fallo	Auto-recuperación
5	Idempotencia	Sin doble procesamiento
6	Recuperación del Nodo	Nodo se reincorpora
Salida esperada:

text
========================================
  RESUMEN DE VALIDACION
========================================
[OK] Health Checks: PASADO
[OK] Estado del Cluster (3 nodos): PASADO
[OK] Pago Normal: PASADO
[OK] Auto-Recuperacion: PASADO
[OK] Idempotencia: PASADO
[OK] Recuperacion del Nodo: PASADO
========================================
  ✅ VALIDACION COMPLETADA EXITOSAMENTE
  ✅ TODAS LAS PRUEBAS PASARON
========================================
📋 PASO 6: COMANDOS ÚTILES PARA EL DÍA A DÍA
Gestión de Contenedores:

bash
# Ver contenedores activos
docker ps

# Ver logs en tiempo real de todos los nodos
docker-compose logs -f

# Ver logs de un nodo específico
docker logs -f solidarity-node1
docker logs -f solidarity-node2
docker logs -f solidarity-node3

# Ver logs de los últimos 20 registros
docker logs solidarity-node1 --tail 20

# Ver logs con grep (solo recuperaciones)
docker logs solidarity-node2 | Select-String "RECOVERED"
Operaciones del Cluster:

bash
# Ver estado del cluster
Invoke-RestMethod http://localhost:8081/api/payment/status | ConvertTo-Json -Depth 3

# Enviar un pago rápido
$payment = @{amount=100; fromAccount="A"; toAccount="B"} | ConvertTo-Json
Invoke-RestMethod -Uri "http://localhost:8081/api/payment/pay" -Method Post -Body $payment -ContentType "application/json"

# Simular fallo (matar nodo)
docker stop solidarity-node1

# Reiniciar nodo caído
docker start solidarity-node1

# Verificar que el nodo se reincorporó
Invoke-RestMethod http://localhost:8081/api/payment/status | ConvertTo-Json -Depth 3
Mantenimiento:

bash
# Detener todo
docker-compose down

# Detener y eliminar volúmenes
docker-compose down -v

# Reconstruir y levantar todo
docker-compose up --build -d

# Ver estadísticas de transacciones
docker logs solidarity-node1 | Select-String "COMPLETED" | Measure-Object
docker logs solidarity-node2 | Select-String "RECOVERED" | Measure-Object
🐛 Solución de Problemas Comunes
Problema	Solución
No se puede conectar a localhost:8081	docker-compose up -d y esperar 10 segundos
Solo hay 1 nodo activo	docker-compose down -v y docker-compose up --build -d
El pago da timeout	Aumentar timeout: -TimeoutSec 60 en PowerShell
No se detecta recuperación	Verificar logs: docker logs solidarity-node2 --tail 50
Error de compilación	docker-compose build --no-cache
📊 Criterios de Evaluación Cumplidos
Criterio	Implementación	Evidencia
Resiliencia	Heartbeats + Timeout	Logs muestran detección de caída
Ayuda Mutua	Recuperación automática	Logs muestran reasignación
Consistencia	Lock distribuido	Transacción se completa UNA vez
Simplicidad	Sin brokers externos	Solo HTTP + Docker
Observabilidad	Logs narrativos	Logs cuentan la historia completa
🔧 Mejoras Futuras
Persistencia de Datos: Agregar base de datos compartida (SQLite, PostgreSQL)

Elección de Líder: Implementar Bully Algorithm o Raft

Confirmación de Recuperación: Agregar confirmación entre nodos

Backoff Exponencial: Reintentos con backoff exponencial

Health Checks Avanzados: Métricas de CPU, memoria, etc.

📄 Licencia
MIT

👥 Autor
Tu Nombre

🙏 Agradecimientos
Proyecto desarrollado como solución al reto de arquitectura resiliente en sistemas distribuidos.

Hecho con ❤️ para la comunidad

🚀 RESUMEN RÁPIDO DE COMANDOS
bash
# Iniciar el sistema
docker-compose up --build -d

# Verificar estado
Invoke-RestMethod http://localhost:8081/api/payment/status

# Ejecutar pruebas completas
.\validar.ps1
# SolidarityGrid - Sistema de Pagos Distribuido Auto-Curativo

[![.NET](https://img.shields.io/badge/.NET-8.0-512BD4)](https://dotnet.microsoft.com/) [![Docker](https://img.shields.io/badge/Docker-Compose-2496ED)](https://www.docker.com/) [![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

---

##  Descripción

SolidarityGrid es una red de procesamiento de pagos distribuida diseñada bajo una filosofía de **cooperación y supervivencia colectiva**. Los nodos se monitorean mutuamente y asumen la responsabilidad de las transacciones cuando un compañero falla. **Filosofía:** *"Los nodos no son simples trabajadores aislados; son compañeros que vigilan la salud de sus pares."*

---

## Contexto del Negocio

**El Problema:** En un ecosistema financiero tradicional, confiamos en un servidor central (Broker) para orquestar las transacciones. Pero en entornos inestables o descentralizados, depender de un solo líder es un riesgo fatal. **La Solución:** SolidarityGrid elimina este punto único de fallo mediante una red de nodos cooperativos donde: ada nodo vigila la salud de sus pares Si un nodo cae, otro asume su carga automáticamente EL usuario final nunca pierde su dinero ni su tiempo No hay un único punto de fallo en el sistema

---

##  Arquitectura del Sistema

### Diagrama de Arquitectura General



### Componentes Principales

| Componente | Descripción | Responsabilidad |
|------------|-------------|-----------------|
| **NodeRegistry** | Registro de nodos y transacciones | Mantiene el estado del cluster |
| **HeartbeatService** | Monitoreo continuo de nodos | Detecta nodos caídos (cada 3s) |
| **PaymentProcessor** | Procesamiento y recuperación | Gestiona pagos y recuperaciones |
| **PaymentController** | API REST | Recibe solicitudes de clientes |

### Flujo de Procesamiento de un Pago

CLIENTE → NODO 1 → Genera TransactionId → Registra transacción → Intenta bloquear → ¿Se pudo bloquear? → SÍ → Procesa (5-10s) → Completa → CLIENTE (Respuesta)


### Flujo de Recuperación (Chaos Engineering)
CLIENTE → NODO 1 (Procesando) → docker stop solidarity-node1 → NODO 2 detecta caída → NODO 2 busca transacciones pendientes → NODO 2 asume la transacción → NODO 2 completa → CLIENTE (Respuesta)

---

##  Estrategias de Consenso y Comunicación

### 1. Heartbeats (Detección de Fallos)
- **Frecuencia:** Cada 3 segundos
- **Timeout:** 10 segundos sin heartbeat = nodo caído
- **Reactivación:** El nodo se reincorpora automáticamente al reiniciar
- **Verificación:** HTTP check adicional antes de marcar como fallido

### 2. Bloqueo Distribuido (Idempotencia)
- **Lock por TransactionId:** Cada transacción tiene un dueño (ProcessingNode)
- **Verificación previa:** Se verifica si ya está completada antes de procesar
- **Cache local:** Transacciones completadas se guardan en memoria
- **Evita Double Spending:** Una transacción solo se procesa una vez

### 3. Recuperación Automática
- **Detección:** Heartbeats detectan nodos caídos
- **Reasignación:** Transacciones pendientes se reasignan a nodos activos
- **Completado:** La transacción se marca como "Completada" una sola vez
- **Tiempo:** Recuperación en ~15 segundos

### 4. Estados de una Transacción
PENDING → (TryLockTransaction) → PROCESSING → (Process 5-10s) → COMPLETED → (Cache) → CACHE
↑
Si Nodo Dueño falla
│
Nodo vecino lo toma


---

## Estructura del Proyecto
SolidarityGrid/
├── 📄 docker-compose.yml # Orquestación de contenedores
├── 📄 README.md # Este archivo
├── 📂 src/
│ └── 📂 SolidarityGrid/
│ ├── 📄 Dockerfile # Dockerfile del nodo
│ ├── 📄 Program.cs # Punto de entrada (Main)
│ ├── 📄 SolidarityGrid.csproj # Proyecto .NET 8
│ ├── 📂 Models/
│ │ ├── 📄 PaymentRequest.cs # Modelo de solicitud de pago
│ │ └── 📄 PaymentTransaction.cs # Modelo de transacción
│ ├── 📂 Services/
│ │ ├── 📄 NodeRegistry.cs # Registro de nodos y transacciones
│ │ ├── 📄 HeartbeatService.cs # Heartbeats (BackgroundService)
│ │ └── 📄 PaymentProcessor.cs # Procesamiento de pagos
│ └── 📂 Controllers/
│ └── 📄 PaymentController.cs # API REST (Controllers)
├── 📂 Scripts/
│ ├── 📄 validar.ps1 # Validación completa (todas las pruebas)
│ └── 
└── 


---

## GUÍA COMPLETA DE INSTALACIÓN Y PRUEBAS

### Prerrequisitos

| Requisito | Versión | Verificación |
|-----------|---------|--------------|
| **Docker** | 24.x.x o superior | `docker --version` |
| **Docker Compose** | v2.x.x o superior | `docker-compose --version` |
| **.NET SDK** | 8.0.x (opcional) | `dotnet --version` |
| **PowerShell** | 5.1 o superior | `$PSVersionTable.PSVersion` |

---

### PASO 1: LEVANTAR EL SISTEMA

```bash
# Navegar al proyecto
cd SolidarityGrid

# Construir y levantar los 3 nodos
docker-compose up --build -d

# Verificar que los contenedores están corriendo
docker ps

# Verificar que los 3 nodos responden
curl http://localhost:8081/health
curl http://localhost:8082/health
curl http://localhost:8083/health

Salida esperada:

CONTAINER ID   IMAGE                    STATUS          PORTS
xxxxxxxxxxxx   solidaritygrid-node1     Up 5 seconds    0.0.0.0:8081->8080/tcp
xxxxxxxxxxxx   solidaritygrid-node2     Up 5 seconds    0.0.0.0:8082->8080/tcp
xxxxxxxxxxxx   solidaritygrid-node3     Up 5 seconds    0.0.0.0:8083->8080/tcp

Healthy
Healthy
Healthy

Si hay cambios y necesitas reconstruir:

docker-compose down -v
docker-compose build --no-cache
docker-compose up -d


PASO 2: VERIFICAR QUE TODO FUNCIONA

# Verificar estado del cluster (PowerShell)
Invoke-RestMethod -Uri http://localhost:8081/api/payment/status | ConvertTo-Json -Depth 3

# O usando curl (CMD)
curl http://localhost:8081/api/payment/status

Salida esperada:

{
  "nodeId": "node1",
  "activeNodes": 3,
  "totalNodes": 3,
  "nodes": [
    {"id": "node1", "isActive": true, "isFailed": false},
    {"id": "node2", "isActive": true, "isFailed": false},
    {"id": "node3", "isActive": true, "isFailed": false}
  ]
}

PASO 3: PROBAR PAGO NORMAL

PowerShell:
$payment = @{ amount = 150.75; fromAccount = "ACC-001"; toAccount = "ACC-002" } | ConvertTo-Json
Invoke-RestMethod -Uri "http://localhost:8081/api/payment/pay" -Method Post -Body $payment -ContentType "application/json" | ConvertTo-Json -Depth 3

Salida esperada:

{
  "transactionId": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "amount": 150.75,
  "status": "Completed",
  "processingNode": "node1",
  "startedAt": "2026-07-08T14:00:00Z",
  "completedAt": "2026-07-08T14:00:07Z"
}

PASO 4: SIMULAR FALLO (EL RETO PRINCIPAL)
Opción A: Script automático (Recomendado)

powershell
.\test-simulation.ps1
Opción B: Manual paso a paso

Terminal 1 - Ver logs:

bash
docker-compose logs -f
Terminal 2 - Ejecutar simulación:

powershell
# 1. Enviar pago
$payment = @{ amount = 500.00; fromAccount = "ACC-100"; toAccount = "ACC-200" } | ConvertTo-Json
$response = Invoke-RestMethod -Uri "http://localhost:8081/api/payment/pay" -Method Post -Body $payment -ContentType "application/json"
$txId = $response.transactionId
Write-Host "TX: $txId"

# 2. Esperar 3 segundos
Start-Sleep -Seconds 3

# 3. Matar Node1 (simular fallo)
docker stop solidarity-node1

# 4. Esperar 15 segundos para recuperación
Start-Sleep -Seconds 15

# 5. Verificar logs de recuperación
docker logs solidarity-node2 --tail 30 | Select-String -Pattern "RECOVERED|failure|DOWN"
Salida esperada en logs:

text
[Node 2]: Nodo node1 NO RESPONDE! Último heartbeat: 2026-07-08T14:23:45Z
[Node 2]: Manejando fallo del nodo node1
[Node 2]: Reasignando transacción a1b2c3d4... del nodo fallido
[Node 2]: TX a1b2c3d4... RECUPERADA exitosamente en node2

PASO 5: VALIDACIÓN COMPLETA
powershell
# Ejecutar todas las pruebas automáticas
.\validar.ps1
Pruebas que ejecuta:

#	Prueba	Descripción
1	Health Checks	Verifica los 3 nodos responden
2	Estado del Cluster	Verifica 3 nodos activos
3	Pago Normal	Procesa un pago exitosamente
4	Simulación de Fallo	Auto-recuperación
5	Idempotencia	Sin doble procesamiento
6	Recuperación del Nodo	Nodo se reincorpora
Salida esperada:

text
========================================
  RESUMEN DE VALIDACION
========================================
[OK] Health Checks: PASADO
[OK] Estado del Cluster (3 nodos): PASADO
[OK] Pago Normal: PASADO
[OK] Auto-Recuperacion: PASADO
[OK] Idempotencia: PASADO
[OK] Recuperacion del Nodo: PASADO
========================================
  VALIDACION COMPLETADA EXITOSAMENTE
  TODAS LAS PRUEBAS PASARON
========================================
 PASO 6: COMANDOS ÚTILES PARA EL DÍA A DÍA
Gestión de Contenedores:

bash
# Ver contenedores activos
docker ps

# Ver logs en tiempo real de todos los nodos
docker-compose logs -f

# Ver logs de un nodo específico
docker logs -f solidarity-node1
docker logs -f solidarity-node2
docker logs -f solidarity-node3

# Ver logs de los últimos 20 registros
docker logs solidarity-node1 --tail 20

# Ver logs con grep (solo recuperaciones)
docker logs solidarity-node2 | Select-String "RECOVERED"
Operaciones del Cluster:

bash
# Ver estado del cluster
Invoke-RestMethod http://localhost:8081/api/payment/status | ConvertTo-Json -Depth 3

# Enviar un pago rápido
$payment = @{amount=100; fromAccount="A"; toAccount="B"} | ConvertTo-Json
Invoke-RestMethod -Uri "http://localhost:8081/api/payment/pay" -Method Post -Body $payment -ContentType "application/json"

# Simular fallo (matar nodo)
docker stop solidarity-node1

# Reiniciar nodo caído
docker start solidarity-node1

# Verificar que el nodo se reincorporó
Invoke-RestMethod http://localhost:8081/api/payment/status | ConvertTo-Json -Depth 3
Mantenimiento:

bash
# Detener todo
docker-compose down

# Detener y eliminar volúmenes
docker-compose down -v

# Reconstruir y levantar todo
docker-compose up --build -d

# Ver estadísticas de transacciones
docker logs solidarity-node1 | Select-String "COMPLETED" | Measure-Object
docker logs solidarity-node2 | Select-String "RECOVERED" | Measure-Object
 Solución de Problemas Comunes
Problema	Solución
No se puede conectar a localhost:8081	docker-compose up -d y esperar 10 segundos
Solo hay 1 nodo activo	docker-compose down -v y docker-compose up --build -d
El pago da timeout	Aumentar timeout: -TimeoutSec 60 en PowerShell
No se detecta recuperación	Verificar logs: docker logs solidarity-node2 --tail 50
Error de compilación	docker-compose build --no-cache
 Criterios de Evaluación Cumplidos
Criterio	Implementación	Evidencia
Resiliencia	Heartbeats + Timeout	Logs muestran detección de caída
Ayuda Mutua	Recuperación automática	Logs muestran reasignación
Consistencia	Lock distribuido	Transacción se completa UNA vez
Simplicidad	Sin brokers externos	Solo HTTP + Docker
Observabilidad	Logs narrativos	Logs cuentan la historia completa
🔧 Mejoras Futuras
Persistencia de Datos: Agregar base de datos compartida (SQLite, PostgreSQL)

Elección de Líder: Implementar Bully Algorithm o Raft

Confirmación de Recuperación: Agregar confirmación entre nodos

Backoff Exponencial: Reintentos con backoff exponencial

Health Checks Avanzados: Métricas de CPU, memoria, etc.



RESUMEN RÁPIDO DE COMANDOS
bash
# Iniciar el sistema
docker-compose up --build -d

# Verificar estado
Invoke-RestMethod http://localhost:8081/api/payment/status

# Ejecutar pruebas completas
.\validar.ps1

# Simular fallo
docker stop solidarity-node1

# Ver logs
docker-compose logs -f

# Detener todo
docker-compose down
Sistema listo para probar!



# Simular fallo
docker stop solidarity-node1

# Ver logs
docker-compose logs -f

# Detener todo
docker-compose down
¡Sistema listo para probar!

text

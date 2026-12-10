$ErrorActionPreference = "Stop"

# Moverse SIEMPRE a la carpeta donde esta este script
Set-Location -Path $PSScriptRoot

# 1. Cargar el archivo .env
if (Test-Path ".\.env") {
    Get-Content ".\.env" | ForEach-Object {
        if ($_ -match '^\s*([^#][^=]*)=(.*)$') {
            [Environment]::SetEnvironmentVariable($matches[1].Trim(), $matches[2].Trim(), "Process")
        }
    }
} else {
    Write-Host "Error: No se encontro el archivo .env"
    exit
}

# 2. Entrar a la carpeta oltp
if (-not (Test-Path ".\oltp")) {
    Write-Host "Error: No se encuentra la carpeta oltp"
    exit
}
Set-Location ".\oltp"

$log = "ejecucion_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"
Write-Host "Conectando a: $env:PGHOST:$env:PGPORT"
Write-Host "Usuario: $env:PGUSER"
Write-Host "Base de datos: $env:PGDATABASE"
Write-Host ""

# 3. Crear la base de datos si no existe
Write-Host "Verificando si la base de datos existe..."
$existe = & psql -h $env:PGHOST -p $env:PGPORT -U $env:PGUSER -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$env:PGDATABASE'"

if ($existe -ne "1") {
    Write-Host "Creando base $env:PGDATABASE ..."
    & psql -h $env:PGHOST -p $env:PGPORT -U $env:PGUSER -d postgres -c "CREATE DATABASE ""$env:PGDATABASE"";"
} else {
    Write-Host "La base $env:PGDATABASE ya existe."
}

# 4. Ejecutar el script SQL
Write-Host ""
Write-Host "Ejecutando ejecutar_oltp.sql ... (esto puede tardar)"
& psql -h $env:PGHOST -p $env:PGPORT -U $env:PGUSER -d $env:PGDATABASE -v ON_ERROR_STOP=1 -f ejecutar_oltp.sql 2>&1 | Tee-Object -FilePath $log

Write-Host ""
Write-Host "Proceso terminado. El log se guardo en oltp\$log"
Set-Location ..
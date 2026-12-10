@echo off
chcp 65001 >nul
color 0A
echo ===================================================
echo INICIANDO CREACION Y POBLADO DE LA BASE DE DATOS
echo ===================================================
echo.

cd /d "%~dp0"

set PGHOST=localhost
set PGPORT=5432
set PGUSER=postgres
set PGPASSWORD=marcoantonio1825
set PGDATABASE=devotion_v7

:: FORZAR CODIFICACION UTF8
set PGCLIENTENCODING=UTF8

set PSQL_EXE="C:\Program Files\PostgreSQL\19\bin\psql.exe"

echo 1. Verificando si la base de datos "%PGDATABASE%" existe...
%PSQL_EXE% -h %PGHOST% -p %PGPORT% -U %PGUSER% -d postgres -c "CREATE DATABASE %PGDATABASE%;" 2>nul

echo.
echo 2. Ejecutando ejecutar_oltp.sql...
echo    (Esto puede tardar un poco, por favor espera)
echo.

%PSQL_EXE% -h %PGHOST% -p %PGPORT% -U %PGUSER% -d %PGDATABASE% -v ON_ERROR_STOP=1 -f ejecutar_oltp.sql

if %ERRORLEVEL% NEQ 0 (
    echo.
    echo ===================================================
    echo ERROR: Hubo un problema al ejecutar el script SQL.
    echo Revisa los mensajes de arriba.
    echo ===================================================
) else (
    echo.
    echo ===================================================
    echo PROCESO TERMINADO CON EXITO.
    echo ===================================================
)

pause
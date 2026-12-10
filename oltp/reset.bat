@echo off
chcp 65001 >nul
color 0C
echo ===================================================
echo BORRANDO BASE DE DATOS Y EMPEZANDO DE CERO
echo ===================================================
echo.

cd /d "%~dp0"

set PGHOST=localhost
set PGPORT=5432
set PGUSER=postgres
set PGPASSWORD=marcoantonio1825
set PGDATABASE=devotion_v7

:: Auto-detectar psql
set PSQL_EXE=""
if exist "C:\Program Files\PostgreSQL\16\bin\psql.exe" set PSQL_EXE="C:\Program Files\PostgreSQL\16\bin\psql.exe"
if exist "C:\Program Files\PostgreSQL\15\bin\psql.exe" set PSQL_EXE="C:\Program Files\PostgreSQL\15\bin\psql.exe"
if exist "C:\Program Files\PostgreSQL\17\bin\psql.exe" set PSQL_EXE="C:\Program Files\PostgreSQL\17\bin\psql.exe"
if exist "C:\Program Files\PostgreSQL\19\bin\psql.exe" set PSQL_EXE="C:\Program Files\PostgreSQL\19\bin\psql.exe"

if %PSQL_EXE%=="" (
    echo ERROR: No se encontro psql.exe en tu PC.
    pause
    exit /b
)

echo Borrando la base de datos %PGDATABASE%...
:: Se conecta a la base 'postgres' para poder borrar la otra
%PSQL_EXE% -h %PGHOST% -p %PGPORT% -U %PGUSER% -d postgres -c "DROP DATABASE IF EXISTS %PGDATABASE% WITH (FORCE);"

echo Base de datos borrada con exito.
pause
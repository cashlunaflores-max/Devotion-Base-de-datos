-- Ejecutar desde la carpeta oltp/:  psql -d <base> -f ejecutar_oltp.sql
-- Requiere una base NUEVA / vacía (00_estructuras.sql crea las tablas). Para empezar de cero usa reiniciar_bd.bat
\set ON_ERROR_STOP on
\encoding UTF8

\echo '=================================================='
\echo 'INICIANDO ESTRUCTURAS Y LIMPIEZA'
\echo '=================================================='
\ir 00_estructuras.sql
\ir 01_limpieza_obsoletos.sql

\echo '=================================================='
\echo 'CARPETA 02_comun'
\echo '=================================================='
\ir 02_comun/funciones.sql
\ir 02_comun/datos_iniciales.sql

\echo '=================================================='
\echo 'CARPETA 03_maestros'
\echo '=================================================='
\ir 03_maestros/funciones.sql
\ir 03_maestros/procedimientos.sql

\echo '=================================================='
\echo 'CARPETA 04_compras'
\echo '=================================================='
\ir 04_compras/funciones.sql
\ir 04_compras/procedimientos.sql
\ir 04_compras/triggers.sql

\echo '=================================================='
\echo 'CARPETA 05_recepcion_almacen'
\echo '=================================================='
\ir 05_recepcion_almacen/funciones.sql
\ir 05_recepcion_almacen/procedimientos.sql
\ir 05_recepcion_almacen/triggers.sql

\echo '=================================================='
\echo 'CARPETA 06_reclamos'
\echo '=================================================='
\ir 06_reclamos/funciones.sql
\ir 06_reclamos/procedimientos.sql
\ir 06_reclamos/triggers.sql

\echo '=================================================='
\echo 'CARPETA 07_traslados'
\echo '=================================================='
\ir 07_traslados/funciones.sql
\ir 07_traslados/triggers.sql

\echo '=================================================='
\echo 'CARPETA 08_costeo'
\echo '=================================================='
\ir 08_costeo/funciones.sql
\ir 08_costeo/procedimientos.sql

\echo '=================================================='
\echo 'CARPETA 09_precios'
\echo '=================================================='
\ir 09_precios/funciones.sql
\ir 09_precios/procedimientos.sql
\ir 09_precios/triggers.sql

\echo '=================================================='
\echo 'CARPETA 10_recepcion_tienda'
\echo '=================================================='
\ir 10_recepcion_tienda/funciones.sql
\ir 10_recepcion_tienda/procedimientos.sql

\echo '=================================================='
\echo 'CARPETA 11_inventario'
\echo '=================================================='
\ir 11_inventario/funciones.sql
\ir 11_inventario/procedimientos.sql
\ir 11_inventario/triggers.sql

\echo '=================================================='
\echo 'CARPETA 12_reservacion'
\echo '=================================================='
\ir 12_reservacion/funciones.sql
\ir 12_reservacion/procedimientos.sql
\ir 12_reservacion/triggers.sql

\echo '=================================================='
\echo 'CARPETA 13_ventas'
\echo '=================================================='
\ir 13_ventas/funciones.sql
\ir 13_ventas/triggers.sql

\echo '=================================================='
\echo 'CARPETA 14_usuarios_acceso'
\echo '=================================================='
\ir 14_usuarios_acceso/funciones.sql
\ir 14_usuarios_acceso/procedimientos.sql

\echo '=================================================='
\echo 'CARPETA 15_monedas'
\echo '=================================================='
\ir 15_monedas/funciones.sql

\echo '=================================================='
\echo 'CARPETA 16_productos'
\echo '=================================================='
\ir 16_productos/funciones.sql

\echo '=================================================='
\echo 'CARPETA 17_provedores_agentes'
\echo '=================================================='
\ir 17_provedores_agentes/funciones.sql

\echo '=================================================='
\echo '🎉 ¡TODAS LAS CARPETAS SE EJECUTARON CORRECTAMENTE! 🎉'
\echo '=================================================='

-- Opcional (solo comentarios/ayuda): 99_ajustes_datos_prueba.sql
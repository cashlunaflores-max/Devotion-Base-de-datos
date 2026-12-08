-- Ejecutar desde la carpeta oltp/:  psql -d <base> -f ejecutar_oltp.sql
\set ON_ERROR_STOP on
\ir 00_estructuras.sql
\ir 01_limpieza_obsoletos.sql
-- 02_comun: Funciones auxiliares compartidas
\ir 02_comun/funciones.sql
-- 03_maestros: Maestros: monedas, tipo de cambio, marcas, categorías, roles, sedes y usuarios
\ir 03_maestros/funciones.sql
\ir 03_maestros/procedimientos.sql
-- 04_compras: Compras: proveedores, agentes, pedidos, detalle, flete/honorarios y aprobación
\ir 04_compras/funciones.sql
\ir 04_compras/procedimientos.sql
\ir 04_compras/triggers.sql
-- 05_recepcion_almacen: Recepción en almacén: apertura, registro de ítems y cierre automático
\ir 05_recepcion_almacen/funciones.sql
\ir 05_recepcion_almacen/procedimientos.sql
\ir 05_recepcion_almacen/triggers.sql
-- 06_reclamos: Reclamos y su historial (máquina de estados)
\ir 06_reclamos/funciones.sql
\ir 06_reclamos/procedimientos.sql
\ir 06_reclamos/triggers.sql
-- 07_traslados: Traslado almacén -> tienda
\ir 07_traslados/funciones.sql
-- 08_costeo: Costeo landed (arancel, IVA, costo por producto)
\ir 08_costeo/funciones.sql
\ir 08_costeo/procedimientos.sql
-- 09_precios: Precios sugeridos y precio de venta
\ir 09_precios/funciones.sql
\ir 09_precios/procedimientos.sql
\ir 09_precios/triggers.sql
-- 10_recepcion_tienda: Recepción en tienda
\ir 10_recepcion_tienda/funciones.sql
\ir 10_recepcion_tienda/procedimientos.sql
-- 11_inventario: Stock disponible y alertas de stock mínimo
\ir 11_inventario/funciones.sql
-- 12_reservacion: Reservas de ítems
\ir 12_reservacion/funciones.sql
\ir 12_reservacion/procedimientos.sql
\ir 12_reservacion/triggers.sql
-- 13_ventas: Ventas: precios, descuentos y registro de la venta
\ir 13_ventas/funciones.sql
\ir 13_ventas/triggers.sql
-- Opcional (solo comentarios/ayuda): 99_ajustes_datos_prueba.sql

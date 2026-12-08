/* Limpieza de objetos reemplazados (v5 -> v6).
   Se ejecuta ANTES de crear los módulos. Es idempotente (IF EXISTS).
   Orden original respetado: primero el trigger, luego su función. */

-- Reemplazado por fn_iniciar_recepcion_compra + p_registrar_producto_recepcion_almacen
-- (módulo 05_recepcion_almacen)
drop procedure if exists p_registrar_ingreso_almacen(int, int, int, varchar);

-- (módulo 05_recepcion_almacen)
drop function if exists fn_registrar_item(int, int, varchar, int);

-- (módulo 05_recepcion_almacen)
drop procedure if exists p_registrar_item(int, int, varchar);

-- (módulo 06_reclamos)
drop procedure if exists p_crear_reclamo(int, int, int, varchar, varchar, int, numeric, text, int);

-- (módulo 07_traslados)
drop procedure if exists p_crear_traslado(int, int, int, text, varchar[], varchar, int);

-- (módulo 09_precios)
drop function if exists fn_calcular_precio_mayor(int, numeric, numeric);

-- (módulo 09_precios)
drop procedure if exists p_actualizar_precio_venta(int, numeric);

-- Reemplazados: el trigger anterior marcaba TODO como Disponible sin mirar lo contado
-- (módulo 10_recepcion_tienda)
drop trigger if exists trg_procesar_ingreso_movimiento on recepcion_movimiento;

-- (módulo 10_recepcion_tienda)
drop function if exists fn_trg_procesar_ingreso_movimiento();

-- (módulo 10_recepcion_tienda)
drop procedure if exists registrar_ingreso_tienda(int, int, int);

-- (módulo 12_reservacion)
drop procedure if exists p_crear_reserva(int, int, varchar[], int, int);

-- (módulo 13_ventas)
drop function if exists fn_calcular_subtotal_venta(varchar[], int);

-- (módulo 13_ventas)
drop procedure if exists p_registrar_venta(int, int, varchar, varchar, varchar, varchar[]);

-- (módulo 13_ventas)
drop procedure if exists p_registrar_venta(int, int, varchar, varchar, varchar[], boolean, varchar, int);

# OLTP – PostgreSQL

## Ejecución desde cero
```bash
createdb nombre_bd
cd oltp
psql -d nombre_bd -f ejecutar_oltp.sql
```
`ejecutar_oltp.sql` llama a los archivos en este orden: estructuras → limpieza de obsoletos → módulos 02…13.

## Organización
- `00_estructuras.sql`: todas las tablas (DDL).
- `01_limpieza_obsoletos.sql`: `DROP ... IF EXISTS` de objetos v5 reemplazados (se ejecuta antes de crear los módulos).
- `02_…` a `13_…`: un módulo por carpeta, en el orden del flujo de negocio. Cada carpeta puede tener:
  `funciones.sql`, `procedimientos.sql`, `triggers.sql` (función disparadora + `CREATE TRIGGER`).
- `99_ajustes_datos_prueba.sql`: notas de ajustes para datos de prueba (todo comentado).

Dentro de cada archivo se respeta el orden y el contenido del script original (`Procedimientos_V6`).

## Pendiente: triggers que el código da por existentes pero no estaban en los archivos
- `fn_trg_actualizar_compra_recibida` (compra → 'Recibido')
- `fn_trg_validar_transicion_estado_item`
- `t_actualizar_estado_item_movimiento` (ítems Disponible → En Tránsito al crear un traslado)

Deben agregarse (por ejemplo en `05_recepcion_almacen/triggers.sql` y `07_traslados/triggers.sql`).

## Cambios al código original
- `00_estructuras.sql`, tabla `detalle_venta`: `decimal((10,2)` → `decimal(10,2)` (único error de sintaxis).

## Cabecera y convenciones del script original
```
/* =====================================================================
   PARTE 2 - FLUJO v6 (beta)
   ===================================================================== */

/* =====================================================================
   FLUJO: RECEPCIÓN EN ALMACÉN  →  TRASLADO  →  RECEPCIÓN EN TIENDA  →  VENTA
   Modelo relacional: Tablas_actualizadas_v5 (sin cambios de estructura).
   Todo lo que NO aparece aquí (maestros, p_crear_*, fn_crear_pedido,
   p_crear_detalle_pedido, p_registrar_datos_fisicos_detalle, funciones de
   flete, y los triggers fn_validar_transicion_estado_pedido,
   fn_trg_actualizar_compra_recibida, fn_trg_validar_transicion_estado_item y
   t_actualizar_estado_item_movimiento) se mantiene tal como está.
   Convenciones fijadas:
   - Tasa de cambio = unidades de la moneda por 1 USD  ->  USD = monto / tasa.
   - Todo se calcula y guarda en USD. Solo costo_logistico_bolivia lleva
     además el equivalente en bolivianos (USD * tasa BOB).
   - Estados de ítem se buscan SIEMPRE por nombre (nunca por id fijo).
   - Estados de recepción: Incompleto / Completo.
   - Estados de movimiento: En tránsito / Finalizado / Incompleto.
   - Sin parámetros INOUT: las operaciones que crean registros devuelven su id
     mediante funciones (fn_crear_reclamo, fn_crear_traslado, fn_crear_reserva,
     fn_registrar_venta, fn_iniciar_recepcion_*), igual que fn_crear_pedido.
   - Cambio de modelo: item.id_compra (not null). Cada ítem sabe de qué compra
     proviene, por lo que el costeo usa la compra real de cada ítem.
   ===================================================================== */

/* =====================================================================
   SCRIPT UNIFICADO: PARTE 1 (COMPRAS / v5)  ->  PARTE 2 (FLUJO v6 beta)
   Ejecutar completo, de arriba hacia abajo.
   ===================================================================== */
```

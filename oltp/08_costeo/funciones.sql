/* Módulo: Costeo landed (arancel, IVA, costo por producto)
   Archivo: FUNCIONES */

-- 3.2 Funciones puras de costo (valores USD). Se mantienen las fórmulas del código:
--     CAU  = (CFMU + precio de fábrica) * gravamen
--     CIIU = (CAU + CFMU) * 0.1494
--     (el nombre del parámetro p_costo_origen se conserva, pero ahora recibe USD)
create or replace function fn_calcular_arancel(p_cfmu numeric, p_costo_origen numeric, p_tasa_arancel numeric)
returns numeric
language sql
as $$
    select (p_cfmu + p_costo_origen) * p_tasa_arancel;
$$;

create or replace function fn_calcular_iva(p_cau numeric, p_cfmu numeric)
returns numeric
language sql
as $$
    select (p_cau + p_cfmu) * 0.1494;
$$;
-- fn_listar_costos_movimiento  (costo final por producto de un traslado)
create or replace function fn_listar_costos_movimiento(
    p_id_movimiento int
)
returns table (
    id_costo_producto int,
    id_movimiento int,
    id_producto int,
    nombre_producto varchar,
    unidades int,
    costo_flete_terrestre_unitario_usd numeric,
    costo_arancel_unitario_usd numeric,
    costo_iva_unitario_usd numeric,
    costo_producto_final_usd numeric
)
language sql
stable
as $$
    select cp.id_costo_producto, cp.id_movimiento, cp.id_producto, p.nombre_producto,
           (select count(*)::int
            from detalle_movimiento dm join item i on i.id_item = dm.id_item
            where dm.id_movimiento = cp.id_movimiento and i.id_producto = cp.id_producto),
           cp.costo_flete_terrestre_unitario_usd, cp.costo_arancel_unitario_usd,
           cp.costo_iva_unitario_usd, cp.costo_producto_final_usd
    from costo_producto cp
    join producto p on p.id_producto = cp.id_producto
    where cp.id_movimiento = p_id_movimiento
    order by cp.id_producto;
$$;
 
-- fn_obtener_costo_logistico_movimiento  (totales del traslado, en USD y en la moneda local)
create or replace function fn_obtener_costo_logistico_movimiento(
    p_id_movimiento int
)
returns table (
    id_costo_logistico int,
    id_movimiento int,
    id_moneda int,
    codigo_iso varchar,
    tasa_cambio numeric,
    costo_flete_terrestre_origen numeric,
    aranceles_aduaneros_origen numeric,
    costo_iva_importacion_origen numeric,
    costo_flete_terrestre_usd numeric,
    aranceles_aduaneros_usd numeric,
    costo_iva_importacion_usd numeric
)
language sql
stable
as $$
    select c.id_costo_logistico, c.id_movimiento, c.id_moneda, m.codigo_iso, c.tasa_cambio,
           c.costo_flete_terrestre_origen, c.aranceles_aduaneros_origen, c.costo_iva_importacion_origen,
           c.costo_flete_terrestre_usd, c.aranceles_aduaneros_usd, c.costo_iva_importacion_usd
    from costo_logistico_bolivia c
    join moneda m on m.id_moneda = c.id_moneda
    where c.id_movimiento = p_id_movimiento;
$$;
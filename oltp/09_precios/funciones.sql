/* Módulo: Precios sugeridos y precio de venta
   Archivo: FUNCIONES */

-- 3.4 Precios sugeridos (RN-05 y RN-06)
create or replace function fn_calcular_precio_ultimo(p_id_producto int, p_costo_producto numeric)
returns decimal(9,2)
language plpgsql
as $$
declare
    v_margen decimal(5,4);
begin
    select coalesce(c.porcentaje_margen_ganancia, 0.3000) into v_margen
    from producto p join categoria c on c.id_categoria = p.id_categoria
    where p.id_producto = p_id_producto;
    return round(p_costo_producto * (1 + v_margen), 2);
end;
$$;

-- Precio por mayor (RN-06): igual que el precio último, pero con la mitad del margen:
--   costo_producto_final * (1 + margen / 2)
create or replace function fn_calcular_precio_mayor(p_id_producto int, p_costo_producto numeric)
returns decimal(9,2)
language plpgsql
as $$
declare
    v_margen decimal(5,4);
begin
    select coalesce(c.porcentaje_margen_ganancia, 0.3000) into v_margen
    from producto p join categoria c on c.id_categoria = p.id_categoria
    where p.id_producto = p_id_producto;
    return round(p_costo_producto * (1 + v_margen / 2), 2);
end;
$$;

-- Promedio ponderado móvil (RN-05, segundo precio sugerido):
--   (stock_antes * promedio_anterior + unidades_lote * precio_nuevo) / (stock_antes + unidades_lote)
-- stock_antes = ítems Disponibles del producto en la sede destino (el lote aún está En Tránsito).
create or replace function fn_calcular_precio_promedio_lote(
    p_id_producto int,
    p_id_sede int,
    p_id_movimiento int,
    p_precio_nuevo decimal(9,2)
)
returns decimal(9,2)
language plpgsql
as $$
declare
    v_prom_anterior decimal(9,2);
    v_stock_anterior int;
    v_stock_lote int;
begin
    select coalesce(precio_recomendado_promedio_usd, precio_recomendado_ultimo_registro_usd)
    into v_prom_anterior
    from precio_producto_sede
    where id_producto = p_id_producto and id_sede = p_id_sede and activo = true
    order by id_precio_producto_sede desc
    limit 1;
    if v_prom_anterior is null then
        return p_precio_nuevo;
    end if;
    select count(*) into v_stock_anterior
    from item
    where id_producto = p_id_producto and id_sede = p_id_sede
      and id_estado = fn_id_estado_item('Disponible');
    select count(*) into v_stock_lote
    from detalle_movimiento dm join item i on i.id_item = dm.id_item
    where dm.id_movimiento = p_id_movimiento and i.id_producto = p_id_producto;
    if v_stock_lote = 0 then
        return p_precio_nuevo;
    end if;
    return round(((v_stock_anterior * v_prom_anterior) + (v_stock_lote * p_precio_nuevo))
                 / (v_stock_anterior + v_stock_lote), 2);
end;
$$;

-- fn_listar_precios  (precios sugeridos y precio de venta por producto y sede)
create or replace function fn_listar_precios(
    p_id_sede int default null,
    p_id_producto int default null,
    p_incluir_inactivos boolean default false
)
returns table (
    id_precio_producto_sede int,
    id_producto int,
    nombre_producto varchar,
    id_sede int,
    nombre_sede varchar,
    precio_recomendado_ultimo_registro_usd numeric,
    precio_recomendado_promedio_usd numeric,
    precio_recomendado_por_mayor_usd numeric,
    precio_venta_usd numeric,
    id_usuario int,
    usuario text,
    fecha_actualizacion timestamp,
    activo boolean
)
language sql
stable
as $$
    select pp.id_precio_producto_sede, pp.id_producto, p.nombre_producto, pp.id_sede, s.nombre_sede,
           pp.precio_recomendado_ultimo_registro_usd, pp.precio_recomendado_promedio_usd,
           pp.precio_recomendado_por_mayor_usd, pp.precio_venta_usd,
           pp.id_usuario, (u.nombre || ' ' || u.apellido), pp.fecha_actualizacion,
           coalesce(pp.activo, true)
    from precio_producto_sede pp
    join producto p on p.id_producto = pp.id_producto
    join sede s on s.id_sede = pp.id_sede
    join usuario u on u.id_usuario = pp.id_usuario
    where (p_id_sede is null or pp.id_sede = p_id_sede)
      and (p_id_producto is null or pp.id_producto = p_id_producto)
      and (p_incluir_inactivos or coalesce(pp.activo, true))
    order by pp.id_sede, pp.id_producto, pp.id_precio_producto_sede;
$$;
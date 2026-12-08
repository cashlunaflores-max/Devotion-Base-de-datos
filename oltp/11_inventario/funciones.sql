/* Módulo: Stock disponible y alertas de stock mínimo
   Archivo: FUNCIONES */

-- 4.3 RN-07: stock disponible en tiempo real y alerta de stock mínimo
create or replace function fn_stock_disponible(p_id_producto int, p_id_sede int)
returns int
language sql
stable
as $$
    select count(*)::int
    from item
    where id_producto = p_id_producto
      and id_sede = p_id_sede
      and id_estado = fn_id_estado_item('Disponible');
$$;

-- stock_minimo de producto_sede; si la sede no lo configuró, el del producto
create or replace function fn_stock_minimo(p_id_producto int, p_id_sede int)
returns int
language sql
stable
as $$
    select coalesce(
        (select ps.stock_minimo from producto_sede ps
         where ps.id_producto = p_id_producto and ps.id_sede = p_id_sede and coalesce(ps.activo, true)
         order by ps.id_producto_sede desc limit 1),
        (select p.stock_minimo from producto p where p.id_producto = p_id_producto),
        0);
$$;

-- true si hay que reabastecer (solo cuando existe un mínimo configurado > 0)
create or replace function fn_alerta_stock_minimo(p_id_producto int, p_id_sede int)
returns boolean
language sql
stable
as $$
    select fn_stock_minimo(p_id_producto, p_id_sede) > 0
       and fn_stock_disponible(p_id_producto, p_id_sede) <= fn_stock_minimo(p_id_producto, p_id_sede);
$$;

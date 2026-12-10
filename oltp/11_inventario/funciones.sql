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

-- fn_listar_estados_item
create or replace function fn_listar_estados_item()
returns table (
    id_estado int,
    nombre_estado varchar,
    activo boolean
)
language sql
stable
as $$
    select e.id_estado, e.nombre_estado, coalesce(e.activo, true)
    from estado_item e
    order by e.id_estado;
$$;
 
-- fn_listar_items
-- p_estado por nombre ('Disponible', 'En Tránsito', ...; ignora tildes y mayúsculas)
-- p_buscar: texto dentro del código/IMEI del ítem o del nombre del producto
-- p_limite / p_desplazamiento: paginación (por defecto 1000 filas)
create or replace function fn_listar_items(
    p_id_item varchar default null,
    p_id_sede int default null,
    p_id_producto int default null,
    p_estado varchar default null,
    p_id_compra int default null,
    p_buscar varchar default null,
    p_limite int default 1000,
    p_desplazamiento int default 0
)
returns table (
    id_item varchar,
    id_producto int,
    nombre_producto varchar,
    id_estado int,
    nombre_estado varchar,
    id_sede int,
    nombre_sede varchar,
    id_compra int
)
language sql
stable
as $$
    select i.id_item, i.id_producto, p.nombre_producto, i.id_estado, e.nombre_estado,
           i.id_sede, s.nombre_sede, i.id_compra
    from item i
    join producto p on p.id_producto = i.id_producto
    join estado_item e on e.id_estado = i.id_estado
    join sede s on s.id_sede = i.id_sede
    where (p_id_item is null or i.id_item = p_id_item)
      and (p_id_sede is null or i.id_sede = p_id_sede)
      and (p_id_producto is null or i.id_producto = p_id_producto)
      and (nullif(trim(p_estado), '') is null or fn_norm(e.nombre_estado) = fn_norm(p_estado))
      and (p_id_compra is null or i.id_compra = p_id_compra)
      and (nullif(trim(p_buscar), '') is null
           or fn_norm(i.id_item) like '%' || fn_norm(p_buscar) || '%'
           or fn_norm(p.nombre_producto) like '%' || fn_norm(p_buscar) || '%')
    order by i.id_producto, i.id_item
    limit greatest(coalesce(p_limite, 1000), 1)
    offset greatest(coalesce(p_desplazamiento, 0), 0);
$$;
 
-- fn_listar_stock
-- Stock por producto y sede usando las funciones de v6_1 (RN-07):
-- fn_stock_disponible, fn_stock_minimo y fn_alerta_stock_minimo.
-- p_solo_alertas = true devuelve solo lo que hay que reabastecer.
create or replace function fn_listar_stock(
    p_id_sede int default null,
    p_id_producto int default null,
    p_solo_alertas boolean default false
)
returns table (
    id_sede int,
    nombre_sede varchar,
    id_producto int,
    nombre_producto varchar,
    stock_disponible int,
    stock_reservado int,
    stock_en_transito int,
    stock_bloqueado int,
    stock_minimo int,
    alerta_stock_minimo boolean
)
language sql
stable
as $$
    with pares as (
        select i.id_producto, i.id_sede from item i
        union
        select ps.id_producto, ps.id_sede from producto_sede ps where coalesce(ps.activo, true)
    )
    select s.id_sede, s.nombre_sede, p.id_producto, p.nombre_producto,
           fn_stock_disponible(p.id_producto, s.id_sede),
           (select count(*)::int from item i join estado_item e on e.id_estado = i.id_estado
             where i.id_producto = p.id_producto and i.id_sede = s.id_sede and fn_norm(e.nombre_estado) = 'reservado'),
           (select count(*)::int from item i join estado_item e on e.id_estado = i.id_estado
             where i.id_producto = p.id_producto and i.id_sede = s.id_sede and fn_norm(e.nombre_estado) = 'en transito'),
           (select count(*)::int from item i join estado_item e on e.id_estado = i.id_estado
             where i.id_producto = p.id_producto and i.id_sede = s.id_sede and fn_norm(e.nombre_estado) = 'bloqueado'),
           fn_stock_minimo(p.id_producto, s.id_sede),
           fn_alerta_stock_minimo(p.id_producto, s.id_sede)
    from pares x
    join sede s on s.id_sede = x.id_sede
    join producto p on p.id_producto = x.id_producto
    where (p_id_sede is null or s.id_sede = p_id_sede)
      and (p_id_producto is null or p.id_producto = p_id_producto)
      and (not coalesce(p_solo_alertas, false) or fn_alerta_stock_minimo(p.id_producto, s.id_sede))
    order by s.id_sede, p.id_producto;
$$;
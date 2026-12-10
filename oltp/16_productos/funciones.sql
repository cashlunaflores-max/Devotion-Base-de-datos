-- fn_listar_categorias 
create or replace function fn_listar_categorias( p_incluir_inactivas boolean default false ) 
returns table ( 
    id_categoria int, 
    nombre_categoria varchar, 
    porcentaje_margen_ganancia numeric, 
    gravamen_arancelario numeric, 
    activo boolean 
) 
language sql 
stable 
as $$ 
select c.id_categoria, c.nombre_categoria, c.porcentaje_margen_ganancia, c.gravamen_arancelario, c.activo 
from categoria c where p_incluir_inactivas or c.activo order by c.id_categoria; 
$$; 

-- fn_listar_marcas 
create or replace function fn_listar_marcas( p_incluir_inactivas boolean default false ) 
returns table ( 
    id_marca int, 
    marca varchar, 
    activo boolean 
) 
language sql 
stable 
as $$ 
select m.id_marca, m.marca, m.activo from marca m where p_incluir_inactivas or m.activo order by m.id_marca; 
$$; 

-- fn_listar_productos 
-- p_buscar: texto dentro del nombre del producto (ignora tildes y mayúsculas) 
create or replace function fn_listar_productos( 
    p_id_producto int default null, 
    p_id_categoria int default null, 
    p_id_marca int default null, 
    p_buscar varchar default null, 
    p_incluir_inactivos boolean default false 
) 
returns table ( 
    id_producto int, 
    nombre_producto varchar,
    descripcion text,
    id_categoria int,
    nombre_categoria varchar,
    id_marca int,
    marca varchar,
    stock_minimo int,
    activo boolean
)
language sql
stable
as $$
select p.id_producto, p.nombre_producto, p.descripcion,
p.id_categoria, c.nombre_categoria, p.id_marca, m.marca,
p.stock_minimo, coalesce(p.activo, true)
from producto p
join categoria c on c.id_categoria = p.id_categoria
join marca m on m.id_marca = p.id_marca
where (p_id_producto is null or p.id_producto = p_id_producto)
and (p_id_categoria is null or p.id_categoria = p_id_categoria)
and (p_id_marca is null or p.id_marca = p_id_marca)
and (nullif(trim(p_buscar), '') is null
or fn_norm(p.nombre_producto) like '%' || fn_norm(p_buscar) || '%')
and (p_incluir_inactivos or p_id_producto is not null or coalesce(p.activo, true))
order by p.id_producto;
$$;
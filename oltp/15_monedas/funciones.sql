-- fn_listar_monedas
create or replace function fn_listar_monedas( 
    p_incluir_inactivas boolean default false 
) 
returns table ( 
    id_moneda int, 
    codigo_iso varchar, 
    nombre_moneda varchar, 
    simbolo varchar, 
    activo boolean, 
    tasa_actual numeric, 
    fecha_tasa date 
) 
language sql 
stable 
as $$ 
select m.id_moneda, m.codigo_iso, m.nombre_moneda, m.simbolo, coalesce(m.activo, true), 
t.tasa_respecto_usd, t.fecha 
from moneda m 
left join lateral ( 
    select h.tasa_respecto_usd, h.fecha 
    from tipo_cambio_historico h 
    where h.id_moneda = m.id_moneda 
    order by h.fecha desc 
    limit 1 
) t on true 
where p_incluir_inactivas or coalesce(m.activo, true) 
order by m.id_moneda; 
$$; 

-- CORREGIDO: se cambiaron los guiones simples por dobles guiones
-- fn_listar_tipos_cambio (historial de una moneda, el más reciente primero) 
create or replace function fn_listar_tipos_cambio( 
    p_id_moneda int 
) 
returns table ( 
    id_tipo_cambio int, 
    id_moneda int, 
    codigo_iso varchar, 
    fecha date, 
    tasa_respecto_usd numeric 
) 
language sql 
stable 
as $$
select h.id_tipo_cambio, h.id_moneda, m.codigo_iso, h.fecha, h.tasa_respecto_usd from tipo_cambio_historico h join moneda m on m.id_moneda = h.id_moneda where h.id_moneda = p_id_moneda order by h.fecha desc, h.id_tipo_cambio desc; 
$$; 
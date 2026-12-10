create or replace function fn_listar_proveedores(
    p_incluir_inactivos boolean default false
) 
returns table (
    id_proveedor int,
    nombre_proveedor varchar,
    telefono varchar,
    correo varchar,
    confiabilidad varchar,
    activo boolean
)
language sql
stable
as $$
select p.id_proveedor, p.nombre_proveedor, p.telefono, p.correo,
p.confiabilidad, coalesce(p.activo, true)
from proveedor p
where p_incluir_inactivos or coalesce(p.activo, true)
order by p.id_proveedor;
$$;

-- fn_listar_agentes
create or replace function fn_listar_agentes(
    p_incluir_inactivos boolean default false
)
returns table (
    id_agente int,
    nombre_agente varchar,
    telefono varchar,
    correo varchar,
    confiabilidad varchar,
    activo boolean
)
language sql
stable
as $$
    select a.id_agente, a.nombre_agente, a.telefono, a.correo,
           a.confiabilidad, coalesce(a.activo, true)
    from agente_logistico a
    where p_incluir_inactivos or coalesce(a.activo, true)
    order by a.id_agente;
$$;
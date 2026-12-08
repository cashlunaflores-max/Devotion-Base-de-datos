/* Módulo: Funciones auxiliares compartidas
   Archivo: FUNCIONES */
/* =====================================================================
   0. FUNCIONES AUXILIARES
   ===================================================================== */

-- Normaliza texto para comparar sin tildes ni mayúsculas
create or replace function fn_norm(p_texto text)
returns text
language sql
immutable
as $$
    select translate(lower(trim(coalesce(p_texto, ''))), 'áéíóúü', 'aeiouu');
$$;

-- id de un estado de ítem a partir de su nombre ('Disponible', 'En Tránsito', ...)
create or replace function fn_id_estado_item(p_nombre varchar)
returns int
language plpgsql
stable
as $$
declare
    v_id int;
begin
    select id_estado into v_id
    from estado_item
    where fn_norm(nombre_estado) = fn_norm(p_nombre)
    limit 1;
    if v_id is null then
        raise exception 'El estado de ítem "%" no existe en la tabla estado_item.', p_nombre;
    end if;
    return v_id;
end;
$$;

-- ¿La sede es de ese tipo? ('Almacen' / 'Tienda'; ignora tildes y mayúsculas)
create or replace function fn_sede_es_tipo(p_id_sede int, p_tipo text)
returns boolean
language sql
stable
as $$
    select exists (
        select 1 from sede
        where id_sede = p_id_sede and fn_norm(tipo) = fn_norm(p_tipo)
    );
$$;

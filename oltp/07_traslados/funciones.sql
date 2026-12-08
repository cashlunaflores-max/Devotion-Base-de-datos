/* Módulo: Traslado almacén -> tienda
   Archivo: FUNCIONES */
/* =====================================================================
   3. FASE 2 — TRASLADO ALMACÉN -> TIENDA (costeo y precios sugeridos)
   ===================================================================== */

-- 3.1 Crea el movimiento y devuelve su id. Los ítems pasan Disponible -> En Tránsito mediante el trigger
--     existente t_actualizar_estado_item_movimiento (sobre detalle_movimiento).
--     Sin autorizador: solo el Encargado de Almacén opera esta interfaz.
create or replace function fn_crear_traslado(
    p_id_usuario int,
    p_id_sede_origen int,
    p_id_sede_destino int,
    p_motivo_o_documento text,
    p_ids_item varchar[],
    p_tipo_movimiento varchar default 'Traslado'
)
returns int
language plpgsql
as $$
declare
    v_id_movimiento int;
    v_total int;
    v_validos int;
    v_disponible int;
    v_en_transito int;
    v_invalidos text;
begin
    if not exists (select 1 from usuario where id_usuario = p_id_usuario and coalesce(activo, true)) then
        raise exception 'El usuario % no existe o está inactivo.', p_id_usuario;
    end if;
    if not fn_sede_es_tipo(p_id_sede_origen, 'Almacen') then
        raise exception 'La sede de origen debe ser de tipo Almacén.';
    end if;
    if not fn_sede_es_tipo(p_id_sede_destino, 'Tienda') then
        raise exception 'La sede de destino debe ser de tipo Tienda.';
    end if;
    if p_ids_item is null or coalesce(array_length(p_ids_item, 1), 0) = 0 then
        raise exception 'No se puede crear un traslado sin ítems.';
    end if;
    v_total := array_length(p_ids_item, 1);
    if (select count(distinct x) from unnest(p_ids_item) x) <> v_total then
        raise exception 'La lista de ítems contiene identificadores repetidos.';
    end if;
    v_disponible := fn_id_estado_item('Disponible');
    v_en_transito := fn_id_estado_item('En Tránsito');
    perform 1 from item where id_item = any(p_ids_item) for update;
    select count(*) into v_validos
    from item
    where id_item = any(p_ids_item) and id_sede = p_id_sede_origen and id_estado = v_disponible;
    if v_validos <> v_total then
        select string_agg(x, ', ') into v_invalidos
        from unnest(p_ids_item) x
        where x not in (select id_item from item
                        where id_sede = p_id_sede_origen and id_estado = v_disponible);
        raise exception 'Estos ítems no existen, no están Disponibles o no están en la sede de origen: %', v_invalidos;
    end if;
    insert into movimiento (tipo_movimiento, id_usuario, id_usuario_autorizador, id_sede_origen,
                            id_sede_destino, estado, motivo_o_documento)
    values (p_tipo_movimiento, p_id_usuario, null, p_id_sede_origen,
            p_id_sede_destino, 'En tránsito', p_motivo_o_documento)
    returning id_movimiento into v_id_movimiento;
    insert into detalle_movimiento (id_movimiento, id_item, id_estado_origen, id_estado_destino)
    select v_id_movimiento, id_item, v_disponible, v_en_transito
    from item where id_item = any(p_ids_item);
    return v_id_movimiento;
end;
$$;

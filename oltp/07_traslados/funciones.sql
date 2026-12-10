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


-- fn_listar_movimientos
create or replace function fn_listar_movimientos(
    p_id_movimiento int default null,
    p_estado varchar default null,
    p_id_sede_origen int default null,
    p_id_sede_destino int default null
)
returns table (
    id_movimiento int,
    tipo_movimiento varchar,
    id_usuario int,
    usuario text,
    id_usuario_autorizador int,
    id_sede_origen int,
    sede_origen varchar,
    id_sede_destino int,
    sede_destino varchar,
    estado varchar,
    motivo_o_documento text,
    fecha_hora timestamp,
    total_items int,
    tiene_costos boolean,
    id_recepcion int
)
language sql
stable
as $$
    select m.id_movimiento, m.tipo_movimiento, m.id_usuario, (u.nombre || ' ' || u.apellido),
           m.id_usuario_autorizador, m.id_sede_origen, so.nombre_sede,
           m.id_sede_destino, sd.nombre_sede, m.estado, m.motivo_o_documento, m.fecha_hora,
           (select count(*)::int from detalle_movimiento dm where dm.id_movimiento = m.id_movimiento),
           exists (select 1 from costo_producto cp where cp.id_movimiento = m.id_movimiento),
           rm.id_recepcion
    from movimiento m
    join usuario u on u.id_usuario = m.id_usuario
    left join sede so on so.id_sede = m.id_sede_origen
    left join sede sd on sd.id_sede = m.id_sede_destino
    left join recepcion_movimiento rm on rm.id_movimiento = m.id_movimiento
    where (p_id_movimiento is null or m.id_movimiento = p_id_movimiento)
      and (nullif(trim(p_estado), '') is null or fn_norm(m.estado) = fn_norm(p_estado))
      and (p_id_sede_origen is null or m.id_sede_origen = p_id_sede_origen)
      and (p_id_sede_destino is null or m.id_sede_destino = p_id_sede_destino)
    order by m.id_movimiento desc;
$$;
 
-- fn_listar_items_movimiento  (ítems de un traslado y su estado actual)
create or replace function fn_listar_items_movimiento(
    p_id_movimiento int
)
returns table (
    id_detalle_movimiento int,
    id_item varchar,
    id_producto int,
    nombre_producto varchar,
    estado_origen varchar,
    estado_destino varchar,
    estado_actual varchar,
    id_sede_actual int
)
language sql
stable
as $$
    select dm.id_detalle_movimiento, dm.id_item, i.id_producto, p.nombre_producto,
           eo.nombre_estado, ed.nombre_estado, ea.nombre_estado, i.id_sede
    from detalle_movimiento dm
    join item i on i.id_item = dm.id_item
    join producto p on p.id_producto = i.id_producto
    join estado_item eo on eo.id_estado = dm.id_estado_origen
    join estado_item ed on ed.id_estado = dm.id_estado_destino
    join estado_item ea on ea.id_estado = i.id_estado
    where dm.id_movimiento = p_id_movimiento
    order by i.id_producto, dm.id_item;
$$;
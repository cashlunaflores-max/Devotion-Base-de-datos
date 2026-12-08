/* Módulo: Recepción en tienda
   Archivo: PROCEDIMIENTOS */

-- 4.2 Registra los ítems de UN producto que llegaron a la tienda (lista de IDs escaneados).
--     p_danados: arreglo paralelo (NULL => ninguno dañado).
create or replace procedure p_registrar_producto_recepcion_tienda(
    p_id_recepcion int,
    p_id_producto int,
    p_ids_item varchar[] default '{}',
    p_danados boolean[] default null,
    p_observacion text default null
)
language plpgsql
as $$
declare
    v_id_movimiento int;
    v_destino int;
    v_estado_recepcion varchar(20);
    v_estado_mov varchar(30);
    v_esperada int;
    v_recibida int;
    v_validos int;
    v_danada int := 0;
    v_en_transito int;
    v_disponible int;
    v_bloqueado int;
    i int;
begin
    select rm.id_movimiento, r.id_sede, r.estado_recepcion, m.estado
    into v_id_movimiento, v_destino, v_estado_recepcion, v_estado_mov
    from recepcion r
    join recepcion_movimiento rm on rm.id_recepcion = r.id_recepcion
    join movimiento m on m.id_movimiento = rm.id_movimiento
    where r.id_recepcion = p_id_recepcion;
    if not found then
        raise exception 'La recepción % no existe o no corresponde a un movimiento.', p_id_recepcion;
    end if;
    if v_estado_recepcion <> 'Incompleto' or v_estado_mov <> 'En tránsito' then
        raise exception 'La recepción % ya fue cerrada (movimiento en estado "%").', p_id_recepcion, v_estado_mov;
    end if;
    select count(*) into v_esperada
    from detalle_movimiento dm join item i on i.id_item = dm.id_item
    where dm.id_movimiento = v_id_movimiento and i.id_producto = p_id_producto;
    if v_esperada = 0 then
        raise exception 'El producto % no forma parte del movimiento %.', p_id_producto, v_id_movimiento;
    end if;
    if exists (select 1 from detalle_recepcion where id_recepcion = p_id_recepcion and id_producto = p_id_producto) then
        raise exception 'El producto % ya fue registrado en la recepción %.', p_id_producto, p_id_recepcion;
    end if;
    v_recibida := coalesce(array_length(p_ids_item, 1), 0);
    if p_danados is not null and coalesce(array_length(p_danados, 1), 0) <> v_recibida then
        raise exception 'La lista de dañados debe tener la misma cantidad de elementos que la de ítems.';
    end if;
    if (select count(distinct x) from unnest(p_ids_item) x) <> v_recibida then
        raise exception 'La lista contiene ítems repetidos.';
    end if;
    v_en_transito := fn_id_estado_item('En Tránsito');
    v_disponible := fn_id_estado_item('Disponible');
    v_bloqueado := fn_id_estado_item('Bloqueado');
    -- Cada ítem escaneado debe pertenecer a ESTE movimiento, ser de este producto y seguir En Tránsito
    select count(*) into v_validos
    from detalle_movimiento dm
    join item i on i.id_item = dm.id_item
    where dm.id_movimiento = v_id_movimiento
      and i.id_producto = p_id_producto
      and i.id_estado = v_en_transito
      and i.id_item = any(p_ids_item);
    if v_validos <> v_recibida then
        raise exception 'Hay ítems que no pertenecen al movimiento %, no son del producto % o ya no están En Tránsito.',
            v_id_movimiento, p_id_producto;
    end if;
    for i in 1 .. v_recibida loop
        update item
        set id_sede = v_destino,
            id_estado = case when coalesce(p_danados[i], false) then v_bloqueado else v_disponible end
        where id_item = p_ids_item[i];
        if coalesce(p_danados[i], false) then
            v_danada := v_danada + 1;
        end if;
    end loop;
    -- El trigger de estados finaliza la recepción y el movimiento cuando ya llegaron todos los productos
    insert into detalle_recepcion (id_recepcion, id_producto, cantidad_esperada, cantidad_recibida,
                                   cantidad_danada, observacion)
    values (p_id_recepcion, p_id_producto, v_esperada, v_recibida, v_danada, p_observacion);
end;
$$;

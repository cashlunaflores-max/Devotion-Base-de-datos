/* Módulo: Recepción en almacén: apertura, registro de ítems y cierre automático
   Archivo: PROCEDIMIENTOS */

-- Misma idea que el original, ahora con la compra de origen del ítem
create or replace procedure p_registrar_item(
    p_id_producto int,
    p_id_sede int,
    p_id_compra int,
    p_imei varchar(30) default null
)
language plpgsql
as $$
declare
    v_id varchar;
begin
    v_id := fn_registrar_item(p_id_producto, p_id_sede, p_id_compra, p_imei);
    raise notice 'Ítem registrado con código único: %', v_id;
end;
$$;

-- 2.4 Registro de TODAS las unidades de UN producto de la recepción (la UI manda las listas).
--     p_identificadores : un elemento por unidad (IMEI/serie; NULL o '' => código autogenerado)
--     p_danados         : arreglo paralelo de booleanos (NULL => ninguna dañada)
--     Los dañados entran 'Bloqueado' (cuarentena); el resto 'Disponible'.
--     Un producto que no llegó se registra con listas vacías (recibida = 0).
create or replace procedure p_registrar_producto_recepcion_almacen(
    p_id_recepcion int,
    p_id_producto int,
    p_identificadores varchar[] default '{}',
    p_danados boolean[] default null,
    p_observacion text default null
)
language plpgsql
as $$
declare
    v_id_sede int;
    v_id_compra int;
    v_estado_recepcion varchar(20);
    v_estado_compra varchar(30);
    v_esperada int;
    v_recibida int;
    v_danada int := 0;
    v_danado boolean;
    v_bloqueado int;
    v_disponible int;
    i int;
begin
    select r.id_sede, rc.id_compra, r.estado_recepcion
    into v_id_sede, v_id_compra, v_estado_recepcion
    from recepcion r
    join recepcion_compra rc on rc.id_recepcion = r.id_recepcion
    where r.id_recepcion = p_id_recepcion;
    if not found then
        raise exception 'La recepción % no existe o no corresponde a una compra.', p_id_recepcion;
    end if;
    select estado_del_pedido into v_estado_compra from compra where id_compra = v_id_compra;
    if v_estado_recepcion <> 'Incompleto' or v_estado_compra <> 'Recibido' then
        raise exception 'La recepción % ya fue cerrada (compra en estado "%").', p_id_recepcion, v_estado_compra;
    end if;
    select coalesce(sum(cantidad_unidades), 0) into v_esperada
    from detalle_compra where id_compra = v_id_compra and id_producto = p_id_producto;
    if v_esperada = 0 then
        raise exception 'El producto % no forma parte de la compra %.', p_id_producto, v_id_compra;
    end if;
    if exists (select 1 from detalle_recepcion where id_recepcion = p_id_recepcion and id_producto = p_id_producto) then
        raise exception 'El producto % ya fue registrado en la recepción %.', p_id_producto, p_id_recepcion;
    end if;
    v_recibida := coalesce(array_length(p_identificadores, 1), 0);
    if p_danados is not null and coalesce(array_length(p_danados, 1), 0) <> v_recibida then
        raise exception 'La lista de dañados (%) debe tener la misma cantidad de elementos que la de identificadores (%).',
            coalesce(array_length(p_danados, 1), 0), v_recibida;
    end if;
    if v_recibida > v_esperada then
        raise exception 'Se intentan registrar % unidades pero el pedido esperaba %.', v_recibida, v_esperada;
    end if;
    if (select count(*) from unnest(p_identificadores) x where nullif(trim(x), '') is not null)
       <> (select count(distinct trim(x)) from unnest(p_identificadores) x where nullif(trim(x), '') is not null) then
        raise exception 'La lista contiene identificadores repetidos.';
    end if;
    v_bloqueado := fn_id_estado_item('Bloqueado');
    v_disponible := fn_id_estado_item('Disponible');
    for i in 1 .. v_recibida loop
        v_danado := coalesce(p_danados[i], false);
        perform fn_registrar_item(p_id_producto, v_id_sede, v_id_compra, p_identificadores[i],
                                  case when v_danado then v_bloqueado else v_disponible end);
        if v_danado then
            v_danada := v_danada + 1;
        end if;
    end loop;
    -- Los triggers de detalle_recepcion generan reclamos y actualizan estados
    insert into detalle_recepcion (id_recepcion, id_producto, cantidad_esperada, cantidad_recibida,
                                   cantidad_danada, observacion)
    values (p_id_recepcion, p_id_producto, v_esperada, v_recibida, v_danada, p_observacion);
end;
$$;

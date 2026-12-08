/* Módulo: Reservas de ítems
   Archivo: FUNCIONES */
/* =====================================================================
   5. FASE 4 — RESERVAS (opcional) Y VENTA
      Ítem: Disponible -> Reservado -> Vendido  (o Reservado -> Disponible si vence/cancela)
   ===================================================================== */

create or replace function fn_crear_reserva(
    p_id_cliente int,
    p_id_usuario int,
    p_ids_item varchar[],
    p_horas int default 48
)
returns int
language plpgsql
as $$
declare
    v_id_reserva int;
    v_total int;
    v_validos int;
    v_sedes int;
begin
    call p_vencer_reservas();
    if not exists (select 1 from cliente where id_cliente = p_id_cliente and coalesce(activo, true)) then
        raise exception 'El cliente % no existe o está inactivo.', p_id_cliente;
    end if;
    if not exists (select 1 from usuario where id_usuario = p_id_usuario and coalesce(activo, true)) then
        raise exception 'El usuario % no existe o está inactivo.', p_id_usuario;
    end if;
    if p_horas is null or p_horas <= 0 then
        raise exception 'La duración de la reserva debe ser mayor a 0 horas.';
    end if;
    if p_ids_item is null or coalesce(array_length(p_ids_item, 1), 0) = 0 then
        raise exception 'No se puede reservar sin ítems.';
    end if;
    v_total := array_length(p_ids_item, 1);
    if (select count(distinct x) from unnest(p_ids_item) x) <> v_total then
        raise exception 'La lista de ítems contiene identificadores repetidos.';
    end if;
    perform 1 from item where id_item = any(p_ids_item) for update;
    select count(*), count(distinct id_sede) into v_validos, v_sedes
    from item i
    where i.id_item = any(p_ids_item)
      and i.id_estado = fn_id_estado_item('Disponible')
      and fn_sede_es_tipo(i.id_sede, 'Tienda');
    if v_validos <> v_total then
        raise exception 'Todos los ítems deben existir, estar Disponibles y encontrarse en una tienda.';
    end if;
    if v_sedes <> 1 then
        raise exception 'Todos los ítems de una reserva deben estar en la misma tienda.';
    end if;
    insert into reserva (id_cliente, id_usuario, fecha_vencimiento, estado_reserva)
    values (p_id_cliente, p_id_usuario, current_timestamp + make_interval(hours => p_horas), 'Activa')
    returning id_reserva into v_id_reserva;
    insert into detalle_reserva (id_reserva, id_item)
    select v_id_reserva, x from unnest(p_ids_item) x;       -- el trigger los pasa a 'Reservado'
    return v_id_reserva;
end;
$$;

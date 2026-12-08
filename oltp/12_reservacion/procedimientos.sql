/* Módulo: Reservas de ítems
   Archivo: PROCEDIMIENTOS */

-- Cancela o vence una reserva activa y libera sus ítems
create or replace procedure p_cerrar_reserva(p_id_reserva int, p_estado_final varchar)
language plpgsql
as $$
declare
    v_estado varchar(30);
begin
    if p_estado_final not in ('Cancelada', 'Vencida') then
        raise exception 'El estado final de una reserva debe ser "Cancelada" o "Vencida".';
    end if;
    select estado_reserva into v_estado from reserva where id_reserva = p_id_reserva for update;
    if not found then
        raise exception 'La reserva % no existe.', p_id_reserva;
    end if;
    if v_estado <> 'Activa' then
        raise exception 'La reserva % está en estado "%" y no puede cerrarse.', p_id_reserva, v_estado;
    end if;
    update item set id_estado = fn_id_estado_item('Disponible')
    where id_estado = fn_id_estado_item('Reservado')
      and id_item in (select id_item from detalle_reserva where id_reserva = p_id_reserva);
    update reserva set estado_reserva = p_estado_final where id_reserva = p_id_reserva;
end;
$$;

create or replace procedure p_vencer_reservas()
language plpgsql
as $$
declare
    r record;
begin
    for r in select id_reserva from reserva
             where estado_reserva = 'Activa' and fecha_vencimiento < current_timestamp
    loop
        call p_cerrar_reserva(r.id_reserva, 'Vencida');
    end loop;
end;
$$;

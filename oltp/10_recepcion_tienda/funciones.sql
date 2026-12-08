/* Módulo: Recepción en tienda
   Archivo: FUNCIONES */
/* =====================================================================
   4. FASE 3 — RECEPCIÓN EN LA TIENDA
      Ítems recibidos: En Tránsito -> Disponible (buen estado) | Bloqueado (dañado)
      Los no recibidos siguen En Tránsito y el movimiento queda 'Incompleto'.
   ===================================================================== */

-- 4.1 Abre la recepción en tienda. Devuelve el id_recepcion.
create or replace function fn_iniciar_recepcion_movimiento(
    p_id_movimiento int,
    p_id_sede int,
    p_id_usuario int
)
returns int
language plpgsql
as $$
declare
    v_estado varchar(30);
    v_destino int;
    v_id_recepcion int;
begin
    select estado, id_sede_destino into v_estado, v_destino
    from movimiento where id_movimiento = p_id_movimiento;
    if not found then
        raise exception 'El movimiento % no existe.', p_id_movimiento;
    end if;
    if v_estado <> 'En tránsito' then
        raise exception 'El movimiento % está en estado "%" (debe estar "En tránsito").', p_id_movimiento, v_estado;
    end if;
    if v_destino is distinct from p_id_sede then
        raise exception 'La sede % no es la sede destino del movimiento %.', p_id_sede, p_id_movimiento;
    end if;
    if not fn_sede_es_tipo(p_id_sede, 'Tienda') then
        raise exception 'La recepción de un traslado debe registrarse en una sede de tipo Tienda.';
    end if;
    if not exists (select 1 from usuario where id_usuario = p_id_usuario and coalesce(activo, true)) then
        raise exception 'El usuario % no existe o está inactivo.', p_id_usuario;
    end if;
    if exists (select 1 from recepcion_movimiento where id_movimiento = p_id_movimiento) then
        raise exception 'El movimiento % ya cuenta con una recepción.', p_id_movimiento;
    end if;
    if not exists (select 1 from costo_producto where id_movimiento = p_id_movimiento) then
        raise exception 'El movimiento % no tiene costos registrados (p_registrar_costo_producto_por_movimiento).', p_id_movimiento;
    end if;
    insert into recepcion (id_sede, id_usuario, estado_recepcion)
    values (p_id_sede, p_id_usuario, 'Incompleto')
    returning id_recepcion into v_id_recepcion;
    insert into recepcion_movimiento (id_recepcion, id_movimiento)
    values (v_id_recepcion, p_id_movimiento);
    return v_id_recepcion;
end;
$$;

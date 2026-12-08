/* Módulo: Reclamos y su historial (máquina de estados)
   Archivo: PROCEDIMIENTOS */

-- Procedimiento de actualización: el encargado completa el detalle de un reclamo abierto
create or replace procedure p_completar_detalle_reclamo(
    p_id_reclamo int,
    p_id_usuario int,
    p_entidad_reclamada varchar default null,
    p_cantidad int default null,
    p_monto_reclamado_usd decimal(9,2) default null,
    p_descripcion text default null
)
language plpgsql
as $$
declare
    v_estado varchar(20);
begin
    select estado_reclamo into v_estado from reclamo where id_reclamo = p_id_reclamo for update;
    if not found then
        raise exception 'El reclamo % no existe.', p_id_reclamo;
    end if;
    if v_estado not in ('Pendiente', 'En Proceso') then
        raise exception 'El reclamo % está en estado "%" y ya no puede modificarse.', p_id_reclamo, v_estado;
    end if;
    if not exists (select 1 from usuario where id_usuario = p_id_usuario) then
        raise exception 'El usuario % no existe.', p_id_usuario;
    end if;
    if p_cantidad is not null and p_cantidad <= 0 then
        raise exception 'La cantidad debe ser mayor a 0.';
    end if;
    if p_monto_reclamado_usd is not null and p_monto_reclamado_usd < 0 then
        raise exception 'El monto reclamado no puede ser negativo.';
    end if;
    if p_entidad_reclamada is null and p_cantidad is null and p_monto_reclamado_usd is null and p_descripcion is null then
        raise exception 'No se indicó ningún dato para actualizar.';
    end if;
    update reclamo
    set entidad_reclamada   = coalesce(nullif(trim(p_entidad_reclamada), ''), entidad_reclamada),
        cantidad            = coalesce(p_cantidad, cantidad),
        monto_reclamado_usd = coalesce(p_monto_reclamado_usd, monto_reclamado_usd),
        descripcion         = coalesce(p_descripcion, descripcion)
    where id_reclamo = p_id_reclamo;
end;
$$;

-- Cambio de estado: comentario obligatorio + historial (la matriz la valida el trigger)
create or replace procedure p_cambiar_estado_reclamo(
    p_id_reclamo int,
    p_id_usuario int,
    p_estado_nuevo varchar,
    p_comentario text
)
language plpgsql
as $$
declare
    v_estado_actual varchar(20);
begin
    if nullif(trim(p_comentario), '') is null then
        raise exception 'Todo cambio de estado requiere un comentario.';
    end if;
    select estado_reclamo into v_estado_actual from reclamo where id_reclamo = p_id_reclamo for update;
    if not found then
        raise exception 'El reclamo % no existe.', p_id_reclamo;
    end if;
    if not exists (select 1 from usuario where id_usuario = p_id_usuario) then
        raise exception 'El usuario % no existe.', p_id_usuario;
    end if;
    if v_estado_actual = p_estado_nuevo then
        raise exception 'El reclamo ya está en estado "%".', v_estado_actual;
    end if;
    update reclamo set estado_reclamo = p_estado_nuevo where id_reclamo = p_id_reclamo;   -- valida el trigger
    insert into historial_reclamo (id_reclamo, id_usuario, estado_anterior, estado_nuevo, descripcion)
    values (p_id_reclamo, p_id_usuario, v_estado_actual, p_estado_nuevo, trim(p_comentario));
end;
$$;

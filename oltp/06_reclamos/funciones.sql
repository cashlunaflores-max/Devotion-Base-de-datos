/* Módulo: Reclamos y su historial (máquina de estados)
   Archivo: FUNCIONES */

-- Crea un reclamo en estado 'Pendiente' + primer registro de historial. Devuelve el id_reclamo.
create or replace function fn_crear_reclamo(
    p_id_recepcion int,
    p_id_usuario int,
    p_id_producto int,
    p_tipo_fallo varchar,
    p_entidad_reclamada varchar,
    p_cantidad int,
    p_monto_reclamado_usd decimal(9,2) default null,
    p_descripcion text default null
)
returns int
language plpgsql
as $$
declare
    v_id_reclamo int;
begin
    if not exists (select 1 from recepcion where id_recepcion = p_id_recepcion) then
        raise exception 'La recepción % no existe.', p_id_recepcion;
    end if;
    if not exists (select 1 from usuario where id_usuario = p_id_usuario) then
        raise exception 'El usuario % no existe.', p_id_usuario;
    end if;
    if not exists (select 1 from producto where id_producto = p_id_producto) then
        raise exception 'El producto % no existe.', p_id_producto;
    end if;
    if p_cantidad is null or p_cantidad <= 0 then
        raise exception 'La cantidad del reclamo debe ser mayor a 0.';
    end if;
    if nullif(trim(p_tipo_fallo), '') is null or nullif(trim(p_entidad_reclamada), '') is null then
        raise exception 'El tipo de fallo y la entidad reclamada son obligatorios.';
    end if;
    insert into reclamo (id_recepcion, id_usuario, id_producto, tipo_fallo, entidad_reclamada,
                         cantidad, monto_reclamado_usd, descripcion, estado_reclamo)
    values (p_id_recepcion, p_id_usuario, p_id_producto, trim(p_tipo_fallo), trim(p_entidad_reclamada),
            p_cantidad, p_monto_reclamado_usd, p_descripcion, 'Pendiente')
    returning id_reclamo into v_id_reclamo;
    insert into historial_reclamo (id_reclamo, id_usuario, estado_anterior, estado_nuevo, descripcion)
    values (v_id_reclamo, p_id_usuario, null, 'Pendiente',
            coalesce(p_descripcion, 'Reclamo creado (' || trim(p_tipo_fallo) || ').'));
    return v_id_reclamo;
end;
$$;

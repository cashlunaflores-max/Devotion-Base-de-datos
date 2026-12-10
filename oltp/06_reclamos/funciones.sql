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

-- fn_listar_reclamos
create or replace function fn_listar_reclamos(
    p_id_reclamo int default null,
    p_estado varchar default null,
    p_id_recepcion int default null,
    p_id_producto int default null,
    p_id_usuario int default null
)
returns table (
    id_reclamo int,
    id_recepcion int,
    id_usuario int,
    usuario text,
    id_producto int,
    nombre_producto varchar,
    tipo_fallo varchar,
    entidad_reclamada varchar,
    cantidad int,
    monto_reclamado_usd numeric,
    descripcion text,
    estado_reclamo varchar,
    fecha_reclamo date
)
language sql
stable
as $$
    select r.id_reclamo, r.id_recepcion, r.id_usuario, (u.nombre || ' ' || u.apellido),
           r.id_producto, p.nombre_producto, r.tipo_fallo, r.entidad_reclamada,
           r.cantidad, r.monto_reclamado_usd, r.descripcion, r.estado_reclamo, r.fecha_reclamo
    from reclamo r
    join usuario u on u.id_usuario = r.id_usuario
    join producto p on p.id_producto = r.id_producto
    where (p_id_reclamo is null or r.id_reclamo = p_id_reclamo)
      and (nullif(trim(p_estado), '') is null or fn_norm(r.estado_reclamo) = fn_norm(p_estado))
      and (p_id_recepcion is null or r.id_recepcion = p_id_recepcion)
      and (p_id_producto is null or r.id_producto = p_id_producto)
      and (p_id_usuario is null or r.id_usuario = p_id_usuario)
    order by r.id_reclamo desc;
$$;
 
-- fn_listar_historial_reclamo  (solo lectura, del más antiguo al más reciente)
create or replace function fn_listar_historial_reclamo(
    p_id_reclamo int
)
returns table (
    id_historial_reclamo int,
    id_reclamo int,
    id_usuario int,
    usuario text,
    estado_anterior varchar,
    estado_nuevo varchar,
    descripcion text,
    fecha_hora timestamp
)
language sql
stable
as $$
    select h.id_historial_reclamo, h.id_reclamo, h.id_usuario, (u.nombre || ' ' || u.apellido),
           h.estado_anterior, h.estado_nuevo, h.descripcion, h.fecha_hora
    from historial_reclamo h
    join usuario u on u.id_usuario = h.id_usuario
    where h.id_reclamo = p_id_reclamo
    order by h.id_historial_reclamo;
$$;
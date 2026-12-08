/* Módulo: Precios sugeridos y precio de venta
   Archivo: PROCEDIMIENTOS */

-- 3.5 El Manager fija el precio de venta (mayor a 0)
create or replace procedure p_actualizar_precio_venta(
    p_id_precio_producto_sede int,
    p_nuevo_precio_venta_usd decimal(9,2),
    p_id_usuario int
)
language plpgsql
as $$
begin
    if p_nuevo_precio_venta_usd is null or p_nuevo_precio_venta_usd <= 0 then
        raise exception 'El precio de venta debe ser mayor a 0.';
    end if;
    if not exists (select 1 from precio_producto_sede where id_precio_producto_sede = p_id_precio_producto_sede) then
        raise exception 'El registro de precio % no existe.', p_id_precio_producto_sede;
    end if;
    if not exists (select 1 from usuario where id_usuario = p_id_usuario and coalesce(activo, true)) then
        raise exception 'El usuario % no existe o está inactivo.', p_id_usuario;
    end if;
    update precio_producto_sede
    set precio_venta_usd = p_nuevo_precio_venta_usd,
        id_usuario = p_id_usuario,
        fecha_actualizacion = current_timestamp
    where id_precio_producto_sede = p_id_precio_producto_sede;
end;
$$;

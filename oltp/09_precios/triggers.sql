/* Módulo: Precios sugeridos y precio de venta
   Archivo: TRIGGERS (función disparadora + CREATE TRIGGER) */

-- Trigger sobre costo_producto: crea/actualiza los precios sugeridos de la sede destino.
-- precio_venta_usd NO se toca: lo fija el Manager.
create or replace function fn_tr_crear_precios_sede()
returns trigger
language plpgsql
as $$
declare
    v_id_sede int;
    v_id_usuario int;
    v_ultimo decimal(9,2);
    v_mayor decimal(9,2);
    v_promedio decimal(9,2);
begin
    select m.id_sede_destino, m.id_usuario into v_id_sede, v_id_usuario
    from movimiento m where m.id_movimiento = NEW.id_movimiento;
    if v_id_sede is null then
        return NEW;
    end if;
    v_ultimo   := fn_calcular_precio_ultimo(NEW.id_producto, NEW.costo_producto_final_usd);
    v_mayor    := fn_calcular_precio_mayor(NEW.id_producto, NEW.costo_producto_final_usd);
    v_promedio := fn_calcular_precio_promedio_lote(NEW.id_producto, v_id_sede, NEW.id_movimiento, v_ultimo);
    if exists (select 1 from precio_producto_sede
               where id_producto = NEW.id_producto and id_sede = v_id_sede and activo = true) then
        update precio_producto_sede
        set precio_recomendado_ultimo_registro_usd = v_ultimo,
            precio_recomendado_promedio_usd = v_promedio,
            precio_recomendado_por_mayor_usd = v_mayor,
            id_usuario = v_id_usuario,
            fecha_actualizacion = current_timestamp
        where id_producto = NEW.id_producto and id_sede = v_id_sede and activo = true;
    else
        insert into precio_producto_sede (id_producto, id_sede, precio_recomendado_ultimo_registro_usd,
                                          precio_recomendado_promedio_usd, precio_venta_usd, id_usuario,
                                          fecha_actualizacion, precio_recomendado_por_mayor_usd, activo)
        values (NEW.id_producto, v_id_sede, v_ultimo, v_promedio, null, v_id_usuario,
                current_timestamp, v_mayor, true);
    end if;
    return NEW;
end;
$$;

drop trigger if exists tr_actualizar_precio_sugerido_producto on costo_producto;

create trigger tr_actualizar_precio_sugerido_producto
after insert on costo_producto
for each row execute function fn_tr_crear_precios_sede();

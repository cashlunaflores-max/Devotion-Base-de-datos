/* Módulo: Recepción en almacén: apertura, registro de ítems y cierre automático
   Archivo: TRIGGERS (función disparadora + CREATE TRIGGER) */

-- 2.5 TRIGGERS sobre detalle_recepcion
-- (a) Reclamos automáticos (solo recepciones de compra): faltante y/o dañados, sin detalle
create or replace function fn_tr_detalle_recepcion_reclamos()
returns trigger
language plpgsql
as $$
declare
    v_id_usuario int;
    v_id_compra int;
    v_proveedor varchar(50);
    v_faltante int;
begin
    select r.id_usuario, rc.id_compra into v_id_usuario, v_id_compra
    from recepcion r
    join recepcion_compra rc on rc.id_recepcion = r.id_recepcion
    where r.id_recepcion = NEW.id_recepcion;
    if v_id_compra is null then
        return NEW;                      -- recepción de tienda: sin reclamos automáticos
    end if;
    select p.nombre_proveedor into v_proveedor
    from compra c join proveedor p on p.id_proveedor = c.id_proveedor
    where c.id_compra = v_id_compra;
    v_faltante := NEW.cantidad_esperada - NEW.cantidad_recibida;
    if v_faltante > 0 then
        perform fn_crear_reclamo(NEW.id_recepcion, v_id_usuario, NEW.id_producto, 'Faltante', v_proveedor,
                                 v_faltante, null,
                                 'Generado automáticamente: faltan ' || v_faltante || ' unidad(es). Pendiente de completar detalle.');
    end if;
    if NEW.cantidad_danada > 0 then
        perform fn_crear_reclamo(NEW.id_recepcion, v_id_usuario, NEW.id_producto, 'Dañado', v_proveedor,
                                 NEW.cantidad_danada, null,
                                 'Generado automáticamente: ' || NEW.cantidad_danada || ' unidad(es) dañada(s). Pendiente de completar detalle.');
    end if;
    return NEW;
end;
$$;

drop trigger if exists tr_detalle_recepcion_a_reclamos on detalle_recepcion;

create trigger tr_detalle_recepcion_a_reclamos
after insert on detalle_recepcion
for each row execute function fn_tr_detalle_recepcion_reclamos();

-- (b) Estados: cuando ya se registraron TODOS los productos esperados se cierra la recepción
--     Compra:     todo llegó -> recepción 'Completo' + compra 'Completado'
--                 hay faltantes -> compra 'Incompleto' (la recepción sigue 'Incompleto')
--     Movimiento: todo llegó -> recepción 'Completo' + movimiento 'Finalizado'
--                 hay faltantes -> movimiento 'Incompleto'
create or replace function fn_tr_detalle_recepcion_estados()
returns trigger
language plpgsql
as $$
declare
    v_id_compra int;
    v_id_movimiento int;
    v_total_productos int;
    v_registrados int;
    v_faltante_total int;
begin
    select count(*), coalesce(sum(cantidad_esperada - cantidad_recibida), 0)
    into v_registrados, v_faltante_total
    from detalle_recepcion where id_recepcion = NEW.id_recepcion;
    select id_compra into v_id_compra from recepcion_compra where id_recepcion = NEW.id_recepcion;
    if found then
        select count(distinct id_producto) into v_total_productos
        from detalle_compra where id_compra = v_id_compra;
        if v_registrados = v_total_productos then
            if v_faltante_total = 0 then
                update recepcion set estado_recepcion = 'Completo' where id_recepcion = NEW.id_recepcion;
                update compra set estado_del_pedido = 'Completado' where id_compra = v_id_compra;
            else
                update compra set estado_del_pedido = 'Incompleto' where id_compra = v_id_compra;
            end if;
        end if;
        return NEW;
    end if;
    select id_movimiento into v_id_movimiento from recepcion_movimiento where id_recepcion = NEW.id_recepcion;
    if found then
        select count(distinct i.id_producto) into v_total_productos
        from detalle_movimiento dm join item i on i.id_item = dm.id_item
        where dm.id_movimiento = v_id_movimiento;
        if v_registrados = v_total_productos then
            if v_faltante_total = 0 then
                update recepcion set estado_recepcion = 'Completo' where id_recepcion = NEW.id_recepcion;
                update movimiento set estado = 'Finalizado' where id_movimiento = v_id_movimiento;
            else
                update movimiento set estado = 'Incompleto' where id_movimiento = v_id_movimiento;
            end if;
        end if;
    end if;
    return NEW;
end;
$$;

drop trigger if exists tr_detalle_recepcion_b_estados on detalle_recepcion;

create trigger tr_detalle_recepcion_b_estados
after insert on detalle_recepcion
for each row execute function fn_tr_detalle_recepcion_estados();


create or replace function fn_trg_actualizar_compra_recibida()
returns trigger
language plpgsql
as $$
begin
    update compra set estado_del_pedido = 'Recibido' where id_compra = NEW.id_compra;
    return NEW;
end;
$$;

drop trigger if exists trg_actualizar_compra_recibida on recepcion_compra;

create trigger trg_actualizar_compra_recibida
after insert on recepcion_compra
for each row execute function fn_trg_actualizar_compra_recibida();
create or replace function fn_trg_actualizar_estado_item_movimiento()
returns trigger
language plpgsql
as $$
begin
    update item set id_estado = NEW.id_estado_destino where id_item = NEW.id_item;
    return NEW;
end;
$$;

drop trigger if exists t_actualizar_estado_item_movimiento on detalle_movimiento;

create trigger t_actualizar_estado_item_movimiento
after insert on detalle_movimiento
for each row execute function fn_trg_actualizar_estado_item_movimiento();
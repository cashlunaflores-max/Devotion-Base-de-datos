/* Módulo: Reservas de ítems
   Archivo: TRIGGERS (función disparadora + CREATE TRIGGER) */

-- 5.1 Reservas
create or replace function fn_tr_item_reservado()
returns trigger
language plpgsql
as $$
begin
    update item set id_estado = fn_id_estado_item('Reservado') where id_item = NEW.id_item;
    return NEW;
end;
$$;

drop trigger if exists tr_item_reservado on detalle_reserva;

create trigger tr_item_reservado
after insert on detalle_reserva
for each row execute function fn_tr_item_reservado();

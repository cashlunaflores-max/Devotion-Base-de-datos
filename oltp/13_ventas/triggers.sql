/* Módulo: Ventas: precios, descuentos y registro de la venta
   Archivo: TRIGGERS (función disparadora + CREATE TRIGGER) */

-- 5.3 Trigger: el ítem vendido pasa a 'Vendido' (se busca por nombre)
create or replace function fn_tr_actualizar_estado_item_vendido()
returns trigger
language plpgsql
as $$
begin
    update item set id_estado = fn_id_estado_item('Vendido') where id_item = NEW.id_item;
    return NEW;
end;
$$;

drop trigger if exists tr_actualizar_estado_item on detalle_venta;

create trigger tr_actualizar_estado_item
after insert on detalle_venta
for each row execute function fn_tr_actualizar_estado_item_vendido();

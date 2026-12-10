-- p_configurar_stock_minimo
-- Fija el stock mínimo de un producto en una sede (tabla producto_sede), que es el
-- valor que usa la alerta de reabastecimiento (RN-07). Si ya existe lo actualiza.
create or replace procedure p_configurar_stock_minimo(
    p_id_producto int,
    p_id_sede int,
    p_stock_minimo int
)
language plpgsql
as $$
begin
    if not exists (select 1 from producto where id_producto = p_id_producto) then
        raise exception 'El producto con ID % no existe.', p_id_producto;
    end if;
    if not exists (select 1 from sede where id_sede = p_id_sede) then
        raise exception 'La sede con ID % no existe.', p_id_sede;
    end if;
    if p_stock_minimo is null or p_stock_minimo < 0 then
        raise exception 'El stock mínimo debe ser un número mayor o igual a 0.';
    end if;
    if exists (select 1 from producto_sede
               where id_producto = p_id_producto and id_sede = p_id_sede and coalesce(activo, true)) then
        update producto_sede
        set stock_minimo = p_stock_minimo
        where id_producto = p_id_producto and id_sede = p_id_sede and coalesce(activo, true);
    else
        insert into producto_sede (id_sede, id_producto, stock_minimo, activo)
        values (p_id_sede, p_id_producto, p_stock_minimo, true);
    end if;
    raise notice 'Stock mínimo del producto % en la sede % fijado en %.', p_id_producto, p_id_sede, p_stock_minimo;
end;
$$;
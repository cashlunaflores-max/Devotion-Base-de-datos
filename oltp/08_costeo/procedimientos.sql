/* Módulo: Costeo landed (arancel, IVA, costo por producto)
   Archivo: PROCEDIMIENTOS */

-- 3.3 Costeo del traslado: costo_producto por producto + total en costo_logistico_bolivia
--     Cada ítem trae su compra (item.id_compra). Si un producto del traslado viene de varias
--     compras, el costo unitario es el promedio ponderado por las unidades de cada compra.
--     costo final unitario = precio USD + CFMU + honorario unitario + CAU + CIIU + flete terrestre
--     costo_logistico_bolivia = sumatoria de lo anterior x unidades (USD); el equivalente en
--     bolivianos (USD * tasa BOB) es la única conversión USD -> BOB del sistema.
create or replace procedure p_registrar_costo_producto_por_movimiento(
    p_id_movimiento int,
    p_flete_terrestre_unitario numeric default 0
)
language plpgsql
as $$
declare
    r record;
    c record;
    v_flete numeric := coalesce(p_flete_terrestre_unitario, 0);
    v_precio numeric;
    v_cfmu numeric;
    v_hon numeric;
    v_cau numeric;
    v_ciiu numeric;
    v_suma_total numeric;
    v_suma_cau numeric;
    v_suma_ciiu numeric;
    v_cau_u numeric;
    v_ciiu_u numeric;
    v_total_u numeric;
    v_contador int := 0;
    v_tot_flete numeric := 0;
    v_tot_arancel numeric := 0;
    v_tot_iva numeric := 0;
    v_id_bob int;
    v_tasa_bob numeric;
begin
    if not exists (select 1 from movimiento where id_movimiento = p_id_movimiento) then
        raise exception 'El movimiento % no existe.', p_id_movimiento;
    end if;
    if v_flete < 0 then
        raise exception 'El flete terrestre unitario no puede ser negativo.';
    end if;
    if exists (select 1 from costo_producto where id_movimiento = p_id_movimiento)
       or exists (select 1 from costo_logistico_bolivia where id_movimiento = p_id_movimiento) then
        raise exception 'El movimiento % ya tiene costos registrados.', p_id_movimiento;
    end if;
    select id_moneda into v_id_bob from moneda where upper(trim(codigo_iso)) = 'BOB';
    if v_id_bob is null then
        raise exception 'No existe la moneda BOB en la tabla moneda.';
    end if;
    v_tasa_bob := fn_obtener_tasa_cambio(v_id_bob);        -- BOB por 1 USD
    for r in
        select i.id_producto, count(*) as unidades, coalesce(cat.gravamen_arancelario, 0) as tasa_arancel
        from detalle_movimiento dm
        join item i on i.id_item = dm.id_item
        join producto p on p.id_producto = i.id_producto
        join categoria cat on cat.id_categoria = p.id_categoria
        where dm.id_movimiento = p_id_movimiento
        group by i.id_producto, cat.gravamen_arancelario
    loop
        v_contador := v_contador + 1;
        v_suma_total := 0;
        v_suma_cau := 0;
        v_suma_ciiu := 0;
        -- una vuelta por cada compra de la que provienen los ítems de este producto
        for c in
            select i.id_compra, count(*) as unidades
            from detalle_movimiento dm
            join item i on i.id_item = dm.id_item
            where dm.id_movimiento = p_id_movimiento and i.id_producto = r.id_producto
            group by i.id_compra
        loop
            select sum(dc.precio_unitario_usd * dc.cantidad_unidades) / sum(dc.cantidad_unidades),
                   sum(dc.costo_flete_maritimo_unitario * dc.cantidad_unidades) / sum(dc.cantidad_unidades),
                   sum(coalesce(dc.costo_flete_maritimo_honorario_unitario, 0) * dc.cantidad_unidades) / sum(dc.cantidad_unidades)
            into v_precio, v_cfmu, v_hon
            from detalle_compra dc
            where dc.id_compra = c.id_compra
              and dc.id_producto = r.id_producto
              and dc.costo_flete_maritimo_unitario is not null;
            if v_precio is null then
                raise exception 'La compra % no tiene costos calculados para el producto % (¿fue aprobada?).',
                    c.id_compra, r.id_producto;
            end if;
            v_cau  := fn_calcular_arancel(v_cfmu, v_precio, r.tasa_arancel);
            v_ciiu := fn_calcular_iva(v_cau, v_cfmu);
            v_suma_total := v_suma_total + c.unidades * (v_precio + v_cfmu + v_hon + v_cau + v_ciiu + v_flete);
            v_suma_cau   := v_suma_cau   + c.unidades * v_cau;
            v_suma_ciiu  := v_suma_ciiu  + c.unidades * v_ciiu;
        end loop;
        v_cau_u   := round(v_suma_cau / r.unidades, 2);
        v_ciiu_u  := round(v_suma_ciiu / r.unidades, 2);
        v_total_u := round(v_suma_total / r.unidades, 2);
        -- El trigger tr_actualizar_precio_sugerido_producto calcula los precios sugeridos
        insert into costo_producto (id_movimiento, id_producto, costo_flete_terrestre_unitario_usd,
                                    costo_arancel_unitario_usd, costo_iva_unitario_usd, costo_producto_final_usd)
        values (p_id_movimiento, r.id_producto, round(v_flete, 2), v_cau_u, v_ciiu_u, v_total_u);
        v_tot_flete   := v_tot_flete   + round(v_flete, 2) * r.unidades;
        v_tot_arancel := v_tot_arancel + v_cau_u * r.unidades;
        v_tot_iva     := v_tot_iva     + v_ciiu_u * r.unidades;
    end loop;
    if v_contador = 0 then
        raise exception 'El movimiento % no tiene ítems en detalle_movimiento.', p_id_movimiento;
    end if;
    insert into costo_logistico_bolivia (
        id_movimiento, id_moneda, tasa_cambio,
        costo_flete_terrestre_origen, aranceles_aduaneros_origen, costo_iva_importacion_origen,
        costo_flete_terrestre_usd, aranceles_aduaneros_usd, costo_iva_importacion_usd)
    values (
        p_id_movimiento, v_id_bob, v_tasa_bob,
        round(v_tot_flete * v_tasa_bob, 2), round(v_tot_arancel * v_tasa_bob, 2), round(v_tot_iva * v_tasa_bob, 2),
        round(v_tot_flete, 2), round(v_tot_arancel, 2), round(v_tot_iva, 2));
    raise notice 'Costos registrados para % producto(s) del movimiento %.', v_contador, p_id_movimiento;
end;
$$;

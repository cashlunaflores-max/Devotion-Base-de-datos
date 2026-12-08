/* Módulo: Maestros: monedas, tipo de cambio, marcas, categorías, roles, sedes y usuarios
   Archivo: FUNCIONES */

-- fn_obtener_tasa_cambio
create or replace function fn_obtener_tasa_cambio(p_id_moneda int)
returns decimal(10,4)
language plpgsql
as $$
declare
    v_tasa decimal(10,4);
begin
    select tasa_respecto_usd into v_tasa
    from tipo_cambio_historico
    where id_moneda = p_id_moneda
    order by fecha desc
    limit 1;
    if v_tasa is null or v_tasa <= 0 then
        raise exception 'No existe un tipo de cambio válido registrado para la moneda con ID %.', p_id_moneda;
    end if;
    return v_tasa;
end;
$$;

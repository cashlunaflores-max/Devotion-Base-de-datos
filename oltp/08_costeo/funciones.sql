/* Módulo: Costeo landed (arancel, IVA, costo por producto)
   Archivo: FUNCIONES */

-- 3.2 Funciones puras de costo (valores USD). Se mantienen las fórmulas del código:
--     CAU  = (CFMU + precio de fábrica) * gravamen
--     CIIU = (CAU + CFMU) * 0.1494
--     (el nombre del parámetro p_costo_origen se conserva, pero ahora recibe USD)
create or replace function fn_calcular_arancel(p_cfmu numeric, p_costo_origen numeric, p_tasa_arancel numeric)
returns numeric
language sql
as $$
    select (p_cfmu + p_costo_origen) * p_tasa_arancel;
$$;

create or replace function fn_calcular_iva(p_cau numeric, p_cfmu numeric)
returns numeric
language sql
as $$
    select (p_cau + p_cfmu) * 0.1494;
$$;

/* Módulo: Ventas: precios, descuentos y registro de la venta
   Archivo: FUNCIONES */

-- 5.2 Precios y descuentos (RN-06)
create or replace function fn_obtener_precio_venta(
    p_id_producto int,
    p_id_sede int,
    p_por_mayor boolean default false
)
returns decimal(9,2)
language plpgsql
stable
as $$
declare
    v_precio decimal(9,2);
begin
    select case when p_por_mayor then precio_recomendado_por_mayor_usd else precio_venta_usd end
    into v_precio
    from precio_producto_sede
    where id_producto = p_id_producto and id_sede = p_id_sede and activo = true
    order by id_precio_producto_sede desc
    limit 1;
    if v_precio is null or v_precio <= 0 then
        raise exception 'El producto % no tiene un precio % asignado en la sede %.',
            p_id_producto, case when p_por_mayor then 'por mayor' else 'de venta' end, p_id_sede;
    end if;
    return v_precio;
end;
$$;

create or replace function fn_calcular_subtotal_venta(
    p_items varchar[],
    p_id_sede int,
    p_por_mayor boolean default false
)
returns decimal(12,2)
language plpgsql
stable
as $$
declare
    v_subtotal decimal(12,2) := 0;
    v_item varchar;
    v_id_producto int;
begin
    foreach v_item in array p_items loop
        select id_producto into v_id_producto
        from item
        where id_item = v_item
          and id_sede = p_id_sede
          and id_estado in (fn_id_estado_item('Disponible'), fn_id_estado_item('Reservado'));
        if v_id_producto is null then
            raise exception 'El ítem % no existe, no pertenece a la sede o ya no está disponible.', v_item;
        end if;
        v_subtotal := v_subtotal + fn_obtener_precio_venta(v_id_producto, p_id_sede, p_por_mayor);
    end loop;
    return v_subtotal;
end;
$$;

-- Socio Preferencial: compras acumuladas del mes en curso > 80,000 USD (antes de esta venta)
create or replace function fn_cliente_supera_gasto_mensual(p_id_cliente int)
returns boolean
language sql
stable
as $$
    select coalesce(sum(monto_total_usd), 0) > 80000
    from venta
    where id_cliente = p_id_cliente
      and fecha_venta >= date_trunc('month', current_date)::date
      and fecha_venta <= current_date;
$$;

-- Descuentos excluyentes: 10% socio preferencial; si no, 5% por volumen (> 20,000 unidades o > 50,000 USD)
create or replace function fn_calcular_descuento_venta(p_id_cliente int, p_subtotal_usd numeric, p_unidades int)
returns decimal(5,4)
language plpgsql
stable
as $$
begin
    if fn_cliente_supera_gasto_mensual(p_id_cliente) then
        return 0.1000;
    elsif p_unidades > 20000 or p_subtotal_usd > 50000 then
        return 0.0500;
    end if;
    return 0.0000;
end;
$$;

create or replace function fn_registrar_venta(
    p_id_sede int,
    p_id_usuario int,
    p_cliente_documento varchar,
    p_cliente_nombre varchar,
    p_items varchar[],
    p_por_mayor boolean default false,
    p_nro_factura varchar default null
)
returns int
language plpgsql
as $$
declare
    v_id_venta int;
    v_documento varchar;
    v_id_cliente int;
    v_cliente_activo boolean;
    v_sede_usuario int;
    v_id_usd int;
    v_tasa decimal(10,4);
    v_disponible int;
    v_reservado int;
    v_vendido int;
    v_item varchar;
    v_estado_item int;
    v_sede_item int;
    v_id_producto int;
    v_precio decimal(9,2);
    v_desc decimal(10,2);
    v_subtotal decimal(12,2);
    v_total decimal(12,2) := 0;
    v_unidades int;
    v_pct decimal(5,4);
begin
    call p_vencer_reservas();
    v_documento := nullif(trim(p_cliente_documento), '');
    if v_documento is null then
        raise exception 'El NIT/CI del cliente es obligatorio.';
    end if;
    if not fn_sede_es_tipo(p_id_sede, 'Tienda') then
        raise exception 'Las ventas solo se registran en sedes de tipo Tienda.';
    end if;
    select id_sede into v_sede_usuario from usuario where id_usuario = p_id_usuario and coalesce(activo, true);
    if not found then
        raise exception 'El usuario % no existe o está inactivo.', p_id_usuario;
    end if;
    if v_sede_usuario is not null and v_sede_usuario <> p_id_sede then
        raise exception 'El vendedor pertenece a otra sede.';
    end if;
    if p_items is null or coalesce(array_length(p_items, 1), 0) = 0 then
        raise exception 'No se puede registrar una venta sin ítems.';
    end if;
    v_unidades := array_length(p_items, 1);
    if (select count(distinct x) from unnest(p_items) x) <> v_unidades then
        raise exception 'La lista de ítems contiene identificadores repetidos.';
    end if;
    -- Cliente: buscar o crear
    select id_cliente, coalesce(activo, true) into v_id_cliente, v_cliente_activo
    from cliente where nit_ci = v_documento;
    if v_id_cliente is null then
        if nullif(trim(p_cliente_nombre), '') is null then
            raise exception 'El cliente con NIT/CI % no existe y no se indicó su nombre o razón social.', v_documento;
        end if;
        insert into cliente (razon_social_o_nombre, nit_ci) values (trim(p_cliente_nombre), v_documento)
        returning id_cliente into v_id_cliente;
    elsif not v_cliente_activo then
        raise exception 'El cliente con NIT/CI % está inactivo.', v_documento;
    end if;
    -- Bloqueo de los ítems para evitar doble venta concurrente
    perform 1 from item where id_item = any(p_items) order by id_item for update;
    v_disponible := fn_id_estado_item('Disponible');
    v_reservado := fn_id_estado_item('Reservado');
    v_vendido := fn_id_estado_item('Vendido');
    foreach v_item in array p_items loop
        select id_estado, id_sede into v_estado_item, v_sede_item from item where id_item = v_item;
        if not found then
            raise exception 'El ítem % no existe.', v_item;
        end if;
        if v_sede_item <> p_id_sede then
            raise exception 'El ítem % no pertenece a la sede de la venta.', v_item;
        end if;
        if v_estado_item = v_reservado then
            if not exists (select 1 from detalle_reserva dr join reserva r on r.id_reserva = dr.id_reserva
                           where dr.id_item = v_item and r.id_cliente = v_id_cliente
                             and r.estado_reserva = 'Activa' and r.fecha_vencimiento >= current_timestamp) then
                raise exception 'El ítem % está reservado por otro cliente.', v_item;
            end if;
        elsif v_estado_item <> v_disponible then
            raise exception 'El ítem % no está disponible para la venta.', v_item;
        end if;
    end loop;
    -- Subtotal y descuento (RN-06): evaluados antes de facturar
    v_subtotal := fn_calcular_subtotal_venta(p_items, p_id_sede, p_por_mayor);
    v_pct := fn_calcular_descuento_venta(v_id_cliente, v_subtotal, v_unidades);
    foreach v_item in array p_items loop
        select id_producto into v_id_producto from item where id_item = v_item;
        v_precio := fn_obtener_precio_venta(v_id_producto, p_id_sede, p_por_mayor);
        v_total := v_total + v_precio - round(v_precio * v_pct, 2);
    end loop;
    select id_moneda into v_id_usd from moneda where upper(trim(codigo_iso)) = 'USD';
    if v_id_usd is null then
        raise exception 'No existe la moneda USD en la tabla moneda.';
    end if;
    v_tasa := fn_obtener_tasa_cambio(v_id_usd);
    insert into venta (nro_factura, id_cliente, id_usuario, id_sede, fecha_venta, id_moneda, tasa_cambio,
                       monto_total_origen, monto_total_usd, descuento)
    values (nullif(trim(p_nro_factura), ''), v_id_cliente, p_id_usuario, p_id_sede, current_date, v_id_usd, v_tasa,
            v_total, v_total, v_pct)
    returning id_venta into v_id_venta;
    if nullif(trim(p_nro_factura), '') is null then
        update venta set nro_factura = 'F-' || lpad(v_id_venta::text, 6, '0') where id_venta = v_id_venta;
    end if;
    foreach v_item in array p_items loop
        select id_producto into v_id_producto from item where id_item = v_item;
        v_precio := fn_obtener_precio_venta(v_id_producto, p_id_sede, p_por_mayor);
        v_desc := round(v_precio * v_pct, 2);
        insert into detalle_venta (id_venta, id_item, precio_unitario_venta_origen,
                                   precio_unitario_venta_usd, descuento_unitario)
        values (v_id_venta, v_item, v_precio, v_precio, v_desc);      -- el trigger marca el ítem 'Vendido'
    end loop;
    -- Reservas cuyos ítems ya se vendieron todos -> 'Completada'
    update reserva r
    set estado_reserva = 'Completada'
    where r.estado_reserva = 'Activa'
      and r.id_reserva in (select id_reserva from detalle_reserva where id_item = any(p_items))
      and not exists (select 1 from detalle_reserva dr join item i on i.id_item = dr.id_item
                      where dr.id_reserva = r.id_reserva and i.id_estado <> v_vendido);
    -- RN-07: alerta de reabastecimiento
    for v_id_producto in select distinct id_producto from item where id_item = any(p_items) loop
        if fn_alerta_stock_minimo(v_id_producto, p_id_sede) then
            raise notice 'ALERTA DE REABASTECIMIENTO: el producto % quedó con % unidad(es) en la sede % (mínimo %).',
                v_id_producto, fn_stock_disponible(v_id_producto, p_id_sede), p_id_sede,
                fn_stock_minimo(v_id_producto, p_id_sede);
        end if;
    end loop;
    raise notice 'Venta % registrada. Subtotal: % | Descuento: % | Total USD: %',
        v_id_venta, v_subtotal, round(v_pct * 100, 2) || '%', v_total;
    return v_id_venta;
end;
$$;

-- fn_crear_cliente
-- Necesaria para poder reservar: fn_crear_reserva exige un cliente ya creado
-- (fn_registrar_venta sí crea al cliente sola). Devuelve el id_cliente.
create or replace function fn_crear_cliente(
    p_razon_social_o_nombre varchar,
    p_nit_ci varchar
)
returns int
language plpgsql
as $$
declare
    v_nombre varchar(150);
    v_nit varchar(20);
    v_id_cliente int;
begin
    v_nombre := trim(p_razon_social_o_nombre);
    v_nit    := trim(p_nit_ci);
    if v_nombre is null or v_nombre = '' then
        raise exception 'El nombre o razón social del cliente es obligatorio.';
    end if;
    if v_nit is null or v_nit = '' then
        raise exception 'El NIT/CI del cliente es obligatorio.';
    end if;
    if exists (select 1 from cliente where nit_ci = v_nit) then
        raise exception 'El cliente con NIT/CI "%" ya se encuentra registrado en el sistema.', v_nit;
    end if;
    insert into cliente (razon_social_o_nombre, nit_ci)
    values (v_nombre, v_nit)
    returning id_cliente into v_id_cliente;
    raise notice 'Cliente "%" creado exitosamente.', v_nombre;
    return v_id_cliente;
end;
$$;
 
-- fn_listar_clientes
-- p_nit_ci: búsqueda EXACTA por documento. p_buscar: texto en nombre o NIT/CI.
create or replace function fn_listar_clientes(
    p_id_cliente int default null,
    p_nit_ci varchar default null,
    p_buscar varchar default null,
    p_incluir_inactivos boolean default false
)
returns table (
    id_cliente int,
    razon_social_o_nombre varchar,
    nit_ci varchar,
    activo boolean,
    fidelidad varchar,
    gasto_mes_usd numeric,
    es_socio_preferencial boolean
)
language sql
stable
as $$
    select c.id_cliente, c.razon_social_o_nombre, c.nit_ci, coalesce(c.activo, true), c.fidelidad,
           (select coalesce(sum(v.monto_total_usd), 0)
            from venta v
            where v.id_cliente = c.id_cliente
              and v.fecha_venta >= date_trunc('month', current_date)::date
              and v.fecha_venta <= current_date),
           fn_cliente_supera_gasto_mensual(c.id_cliente)
    from cliente c
    where (p_id_cliente is null or c.id_cliente = p_id_cliente)
      and (nullif(trim(p_nit_ci), '') is null or c.nit_ci = trim(p_nit_ci))
      and (nullif(trim(p_buscar), '') is null
           or fn_norm(c.razon_social_o_nombre) like '%' || fn_norm(p_buscar) || '%'
           or fn_norm(c.nit_ci) like '%' || fn_norm(p_buscar) || '%')
      and (p_incluir_inactivos or coalesce(c.activo, true))
    order by c.id_cliente;
$$;
 
-- fn_listar_ventas  (p_desde / p_hasta filtran por fecha_venta; por defecto 1000 filas)
create or replace function fn_listar_ventas(
    p_id_venta int default null,
    p_id_sede int default null,
    p_id_cliente int default null,
    p_id_usuario int default null,
    p_desde date default null,
    p_hasta date default null,
    p_limite int default 1000,
    p_desplazamiento int default 0
)
returns table (
    id_venta int,
    nro_factura varchar,
    id_cliente int,
    cliente varchar,
    nit_ci varchar,
    id_usuario int,
    vendedor text,
    id_sede int,
    nombre_sede varchar,
    fecha_venta date,
    id_moneda int,
    codigo_iso varchar,
    tasa_cambio numeric,
    monto_total_origen numeric,
    monto_total_usd numeric,
    descuento numeric,
    total_items int
)
language sql
stable
as $$
    select v.id_venta, v.nro_factura, v.id_cliente, c.razon_social_o_nombre, c.nit_ci,
           v.id_usuario, (u.nombre || ' ' || u.apellido), v.id_sede, s.nombre_sede,
           v.fecha_venta, v.id_moneda, m.codigo_iso, v.tasa_cambio,
           v.monto_total_origen, v.monto_total_usd, v.descuento,
           (select count(*)::int from detalle_venta d where d.id_venta = v.id_venta)
    from venta v
    join cliente c on c.id_cliente = v.id_cliente
    join usuario u on u.id_usuario = v.id_usuario
    join sede s on s.id_sede = v.id_sede
    join moneda m on m.id_moneda = v.id_moneda
    where (p_id_venta is null or v.id_venta = p_id_venta)
      and (p_id_sede is null or v.id_sede = p_id_sede)
      and (p_id_cliente is null or v.id_cliente = p_id_cliente)
      and (p_id_usuario is null or v.id_usuario = p_id_usuario)
      and (p_desde is null or v.fecha_venta >= p_desde)
      and (p_hasta is null or v.fecha_venta <= p_hasta)
    order by v.id_venta desc
    limit greatest(coalesce(p_limite, 1000), 1)
    offset greatest(coalesce(p_desplazamiento, 0), 0);
$$;
 
-- fn_listar_detalle_venta
create or replace function fn_listar_detalle_venta(
    p_id_venta int
)
returns table (
    id_detalle_venta int,
    id_venta int,
    id_item varchar,
    id_producto int,
    nombre_producto varchar,
    precio_unitario_venta_origen numeric,
    precio_unitario_venta_usd numeric,
    descuento_unitario numeric
)
language sql
stable
as $$
    select d.id_detalle_venta, d.id_venta, d.id_item, i.id_producto, p.nombre_producto,
           d.precio_unitario_venta_origen, d.precio_unitario_venta_usd, d.descuento_unitario
    from detalle_venta d
    join item i on i.id_item = d.id_item
    join producto p on p.id_producto = i.id_producto
    where d.id_venta = p_id_venta
    order by d.id_detalle_venta;
$$;
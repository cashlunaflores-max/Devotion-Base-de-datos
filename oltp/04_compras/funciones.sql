-- fn_crear_pedido
 create or replace function fn_crear_pedido(
    p_id_proveedor int,
	p_id_moneda int
)
returns int
language plpgsql
as $$
declare
    v_id_compra int;
    v_factura_temporal varchar(50);
begin
    -- Validar que el proveedor exista en el sistema
    if not exists (select 1 from proveedor where id_proveedor = p_id_proveedor) then
        raise exception 'El proveedor con ID % no existe.', p_id_proveedor;
    end if;
	if not exists (select 1 from moneda where id_moneda = p_id_moneda) then
        raise exception 'La moneda con ID % no existe.', p_id_moneda;
    end if;
v_factura_temporal := 'PEND-' || to_char(clock_timestamp(), 'YYYYMMDDHH24MISSMS') || '-' || substr(md5(random()::text), 1, 6);
    -- Insertar la cabecera del pedido con estado 'Pendiente' y valores iniciales/temporales por defecto
    insert into compra (
        id_proveedor,
        id_agente,              -- Se asigna un valor temporal por defecto (ej. 1) hasta que se defina
        factura_comercial,      -- Temporal único
        estado_del_pedido,      -- 'Pendiente'
        id_moneda,              -- Se asigna un valor temporal por defecto (ej. 1)
        tasa_cambio,            -- 1.0000 por defecto
        monto_total_origen,     -- 0.00 inicial
        monto_total_usd         -- 0.00 inicial
    ) values (
        p_id_proveedor,
        null,                      -- Ajusta este ID por defecto si tu catálogo lo requiere
        v_factura_temporal,
        'Pendiente',
        p_id_moneda,                      -- Ajusta este ID por defecto de moneda si lo requieres
        1.0000,
        0.00,
        0.00
    ) returning id_compra into v_id_compra;
    raise notice 'Pedido en estado "Pendiente" creado exitosamente con ID: % para el proveedor %.', v_id_compra, p_id_proveedor;
    return v_id_compra;
end;
$$;

-- fn_existe_producto
 create or replace function fn_existe_producto(
    p_nombre_producto varchar(100)
)
returns boolean
language plpgsql
as $$
declare
    v_nombre_limpio varchar(100);
begin
    v_nombre_limpio := trim(p_nombre_producto);
    if v_nombre_limpio is null or v_nombre_limpio = '' then
        return false;
    end if;
    return exists (
        select 1
        from producto
        where lower(trim(nombre_producto)) = lower(v_nombre_limpio)
    );
end;
$$;

-- fn_tiene_detalles_compra
create or replace function fn_tiene_detalles_compra(
    p_id_compra int
)
returns boolean
language plpgsql
as $$
declare
    v_total_detalles int;
begin
    if p_id_compra is null then
        return false;
    end if;
    select count(*)
    into v_total_detalles
    from detalle_compra
    where id_compra = p_id_compra;
    if v_total_detalles = 0 then
        return false;
    end if;
    return true;
end;
$$;

-- fn_crear_producto
 create or replace function fn_crear_producto(
    p_nombre varchar(100),
    p_descripcion text,
    p_id_categoria int,
    p_id_marca int
)
returns int
language plpgsql
as $$
declare
    v_nombre_limpio varchar(100);
    v_id_producto int;
begin
    v_nombre_limpio := trim(p_nombre);
    -- 1. Validar que el nombre del producto no esté vacío
    if v_nombre_limpio = '' or v_nombre_limpio is null then
        raise exception 'El nombre del producto es obligatorio.';
    end if;
    -- 2. Validar que no exista otro producto con el mismo nombre
    if exists (select 1 from producto where lower(trim(nombre_producto)) = lower(v_nombre_limpio)) then
        raise exception 'Ya existe un producto registrado con el nombre "%".', v_nombre_limpio;
    end if;
    -- 3. Validar que la categoría exista
    if not exists (select 1 from categoria where id_categoria = p_id_categoria) then
        raise exception 'La categoría con ID % no existe.', p_id_categoria;
    end if;
    -- 4. Validar que la marca exista
    if not exists (select 1 from marca where id_marca = p_id_marca) then
        raise exception 'La marca con ID % no existe.', p_id_marca;
    end if;
    -- 5. Insertar el nuevo producto y capturar su ID generado automáticamente
    insert into producto (
        nombre_producto,
        descripcion,
        id_categoria,
        id_marca
    ) values (
        v_nombre_limpio,
        p_descripcion,
        p_id_categoria,
        p_id_marca
    )
    returning id_producto into v_id_producto;
    return v_id_producto;
end;
$$;

-- fn_obtener_id_producto_por_nombre
 create or replace function fn_obtener_id_producto_por_nombre(
    p_nombre_producto varchar(100)
)
returns int
language plpgsql
as $$
declare
    v_nombre_limpio varchar(100);
    v_id_producto   int;
begin
    v_nombre_limpio := trim(p_nombre_producto);
    if v_nombre_limpio is null or v_nombre_limpio = '' then
        return null;
    end if;
    select id_producto
    into v_id_producto
    from producto
    where lower(trim(nombre_producto)) = lower(v_nombre_limpio)
    limit 1;
    return v_id_producto;
end;
$$;

-- fn_calcular_flete_maritimo_unitario
 create or replace function fn_calcular_flete_maritimo_unitario(
    p_costo_flete_total decimal(12,2),
    p_nr_cajas int,
    p_volumen_caja_m3 decimal(8,2),
    p_volumen_total_conteiner_m3 decimal(8,2),
    p_cantidad_unidades int
)
returns decimal(9,2)
language plpgsql
as $$
begin
    return round((p_costo_flete_total * ((p_nr_cajas * p_volumen_caja_m3) / p_volumen_total_conteiner_m3)) / p_cantidad_unidades, 4);
end;
$$;

-- fn_calcular_honorario_unitario
create or replace function fn_calcular_honorario_unitario(
    p_honorarios_total decimal(12,2),
    p_nr_cajas int,
    p_volumen_caja_m3 decimal(8,2),
    p_volumen_total_conteiner_m3 decimal(8,2),
    p_cantidad_unidades int
)
returns decimal(9,2)
language plpgsql
as $$
begin
    return round((p_honorarios_total * ((p_nr_cajas * p_volumen_caja_m3) / p_volumen_total_conteiner_m3)) / p_cantidad_unidades, 4);
end;
$$;
-- fn_listar_compras  (cabeceras de pedidos; con p_id_compra devuelve uno solo)
create or replace function fn_listar_compras(
    p_id_compra int default null,
    p_estado varchar default null,
    p_id_proveedor int default null
)
returns table (
    id_compra int,
    id_proveedor int,
    nombre_proveedor varchar,
    id_agente int,
    nombre_agente varchar,
    factura_comercial varchar,
    fecha_compra date,
    estado_del_pedido varchar,
    id_moneda int,
    codigo_iso varchar,
    tasa_cambio numeric,
    monto_total_origen numeric,
    monto_total_usd numeric,
    costo_flete_maritimo numeric,
    volumen_total_conteiner_m3 numeric,
    peso_neto_total numeric,
    peso_bruto_total numeric,
    honorarios numeric,
    total_detalles int
)
language sql
stable
as $$
    select c.id_compra, c.id_proveedor, p.nombre_proveedor, c.id_agente, a.nombre_agente,
           c.factura_comercial, c.fecha_compra, c.estado_del_pedido,
           c.id_moneda, m.codigo_iso, c.tasa_cambio, c.monto_total_origen, c.monto_total_usd,
           c.costo_flete_maritimo, c.volumen_total_conteiner_m3,
           c.peso_neto_total, c.peso_bruto_total, c.honorarios,
           (select count(*)::int from detalle_compra d where d.id_compra = c.id_compra)
    from compra c
    join proveedor p on p.id_proveedor = c.id_proveedor
    join moneda m on m.id_moneda = c.id_moneda
    left join agente_logistico a on a.id_agente = c.id_agente
    where (p_id_compra is null or c.id_compra = p_id_compra)
      and (nullif(trim(p_estado), '') is null or fn_norm(c.estado_del_pedido) = fn_norm(p_estado))
      and (p_id_proveedor is null or c.id_proveedor = p_id_proveedor)
    order by c.id_compra desc;
$$;
 
-- fn_listar_detalles_compra
create or replace function fn_listar_detalles_compra(
    p_id_compra int
)
returns table (
    id_detalle_compra int,
    id_compra int,
    id_producto int,
    nombre_producto varchar,
    cantidad_unidades int,
    nr_cajas int,
    volumen_caja_m3 numeric,
    peso_neto_kg numeric,
    peso_bruto_kg numeric,
    precio_unitario_origen numeric,
    precio_unitario_usd numeric,
    costo_flete_maritimo_unitario numeric,
    costo_flete_maritimo_honorario_unitario numeric
)
language sql
stable
as $$
    select d.id_detalle_compra, d.id_compra, d.id_producto, p.nombre_producto,
           d.cantidad_unidades, d.nr_cajas, d.volumen_caja_m3, d.peso_neto_kg, d.peso_bruto_kg,
           d.precio_unitario_origen, d.precio_unitario_usd,
           d.costo_flete_maritimo_unitario, d.costo_flete_maritimo_honorario_unitario
    from detalle_compra d
    join producto p on p.id_producto = d.id_producto
    where d.id_compra = p_id_compra
    order by d.id_detalle_compra;
$$;
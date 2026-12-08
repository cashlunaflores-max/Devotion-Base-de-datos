/* Módulo: Compras: proveedores, agentes, pedidos, detalle, flete/honorarios y aprobación
   Archivo: FUNCIONES */
/* =====================================================================
   1. COMPRAS — p_aprobar_pedido (Pendiente -> Por llegar)
      Es tu procedimiento original SIN cambios, salvo una línea:
      el total en USD ahora es  origen / tasa  (antes multiplicaba).
   ===================================================================== */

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

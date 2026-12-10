-- p_crear_provedor
 create or replace procedure p_crear_provedor(
    p_nombre varchar(50),
    p_telefono varchar(12),
    p_correo varchar(100)
)
language plpgsql
as $$
declare
    v_nombre varchar(50);
    v_telefono varchar(12);
    v_correo varchar(100);
begin
    v_nombre   := trim(p_nombre);
    v_telefono := p_telefono;
    v_correo   := lower(trim(p_correo));
    if v_nombre = '' or v_nombre is null then
        raise exception 'El nombre del proveedor es obligatorio y no puede estar vacío.';
    end if;
    if v_correo = '' or v_correo is null then
        raise exception 'El correo del proveedor es obligatorio y no puede estar vacío.';
    end if;
	if v_telefono = '' or v_telefono is null then
        raise exception 'El telefono del proveedor es obligatorio y no puede estar vacío.';
    end if;
    if exists (
        select 1
        from proveedor
        where lower(trim(nombre_proveedor)) = lower(v_nombre)
    ) then
        raise exception 'El proveedor "%" ya se encuentra registrado en el sistema.', v_nombre;
    end if;
    -- Se omiten las columnas con valores por defecto (activo)
    insert into proveedor (
        nombre_proveedor,
        telefono,
        correo
    ) values (
        v_nombre,
        v_telefono,
        v_correo
    );
    raise notice 'Proveedor "%" creado exitosamente.', v_nombre;
end;
$$;

-- p_crear_agente
 create or replace procedure p_crear_agente(
    p_nombre varchar(50),
    p_telefono varchar(12),
    p_correo varchar(100)
)
language plpgsql
as $$
declare
    v_nombre varchar(50);
    v_telefono varchar(12);
    v_correo varchar(100);
begin
    v_nombre   := trim(p_nombre);
    v_telefono := p_telefono;
    v_correo   := lower(trim(p_correo));
    if v_nombre = '' or v_nombre is null then
        raise exception 'El nombre del agente logístico es obligatorio y no puede estar vacío.';
    end if;
    if v_correo = '' or v_correo is null then
        raise exception 'El correo del agente logístico es obligatorio y no puede estar vacío.';
    end if;
 	if v_telefono = '' or v_telefono is null then
        raise exception 'El telefono del agente logístico es obligatorio y no puede estar vacío.';
    end if;
    -- Verificar duplicidad por nombre
    if exists (
        select 1
        from agente_logistico
        where lower(trim(nombre_agente)) = lower(v_nombre)
    ) then
        raise exception 'El agente logístico "%" ya se encuentra registrado en el sistema.', v_nombre;
    end if;
    -- Se corrige la tabla a agente_logistico y se omiten los valores por defecto (activo, confiabilidad)
    insert into agente_logistico (
        nombre_agente,
        telefono,
        correo
    ) values (
        v_nombre,
        v_telefono,
        v_correo
    );
    raise notice 'Agente logístico "%" creado exitosamente.', v_nombre;
end;
$$;

-- p_crear_detalle_pedido
 create or replace procedure p_crear_detalle_pedido(
    p_id_compra int,
    p_id_producto int,
    p_cantidad int,
    p_precio_unitario_origen decimal(10,4)
)
language plpgsql
as $$
declare
    v_estado_pedido varchar(30);
begin
    -- Validar que el pedido exista
    if not exists (select 1 from compra where id_compra = p_id_compra) then
        raise exception 'El pedido con ID % que eligió no existe.', p_id_compra;
    end if;
    -- Validar que el estado del pedido sea 'Pendiente'
    select estado_del_pedido
    into v_estado_pedido
    from compra
    where id_compra = p_id_compra;
    if not (v_estado_pedido = 'Pendiente') then
        raise exception 'El pedido elegido tiene un estado diferente a "Pendiente" (Estado actual: %).', v_estado_pedido;
    end if;
    -- Validar que el producto exista
    if not exists (select 1 from producto where id_producto = p_id_producto) then
        raise exception 'El producto con ID % que eligió no existe.', p_id_producto;
    end if;
    -- Validar cantidades y precios mayores a 0
    if p_cantidad <= 0 then
        raise exception 'La cantidad de unidades que quiere comprar debe ser mayor a 0.';
    end if;
    if p_precio_unitario_origen <= 0 then
        raise exception 'El precio unitario de origen debe ser mayor a 0.';
    end if;
    -- Insertar en detalle_compra dejando precio_unitario_usd en 0.0000 como marcador temporal (sin calcular tasa todavía)
    insert into detalle_compra (
        id_compra,
        id_producto,
        cantidad_unidades,
        precio_unitario_origen,
        precio_unitario_usd
    ) values (
        p_id_compra,
        p_id_producto,
        p_cantidad,
        p_precio_unitario_origen,
        0.0000
    );
    raise notice 'Detalle agregado exitosamente al pedido % para el producto ID % (Cantidad: %).', p_id_compra, p_id_producto, p_cantidad;
end;
$$;

-- p_cerrar_o_limpiar_compra
create or replace procedure p_cerrar_o_limpiar_compra(
    p_id_compra int
)
language plpgsql
as $$
begin
    if p_id_compra is null then
        raise exception 'El ID de compra no puede ser nulo.';
    end if;
    if not exists (select 1 from compra where id_compra = p_id_compra) then
        raise exception 'La compra con ID % no existe.', p_id_compra;
    end if;
    if not fn_tiene_detalles_compra(p_id_compra) then
        delete from compra where id_compra = p_id_compra;
        raise notice 'La compra ID % no tenía detalles y fue eliminada.', p_id_compra;
    else
        raise notice 'La compra ID % cuenta con detalles registrados y se mantiene activa.', p_id_compra;
    end if;
end;
$$;

-- p_registrar_datos_fisicos_detalle
create or replace procedure p_registrar_datos_fisicos_detalle(
    p_id_detalle_compra int,
    p_nr_cajas int,
    p_volumen_caja_m3 decimal(8,2),
    p_peso_neto_kg decimal(8,2),
    p_peso_bruto_kg decimal(8,2)
)
language plpgsql
as $$
begin
    -- 1. Validar que el detalle exista
    if not exists (select 1 from detalle_compra where id_detalle_compra = p_id_detalle_compra) then
        raise exception 'El detalle de compra con ID % no existe.', p_id_detalle_compra;
    end if;
    -- 2. Validaciones lógicas de los datos físicos
    if p_nr_cajas <= 0 then
        raise exception 'El número de cajas debe ser mayor a 0.';
    end if;
    if p_volumen_caja_m3 <= 0 then
        raise exception 'El volumen por caja en m3 debe ser mayor a 0.';
    end if;
    if p_peso_neto_kg < 0 or p_peso_bruto_kg < 0 then
        raise exception 'Los pesos no pueden ser negativos.';
    end if;
    -- 3. Actualizar los datos físicos en el detalle de compra
    update detalle_compra
    set
        nr_cajas = p_nr_cajas,
        volumen_caja_m3 = p_volumen_caja_m3,
        peso_neto_kg = p_peso_neto_kg,
        peso_bruto_kg = p_peso_bruto_kg
    where id_detalle_compra = p_id_detalle_compra;
    raise notice '✅ Datos físicos registrados exitosamente para el detalle ID %.', p_id_detalle_compra;
end;
$$;

create or replace procedure p_aprobar_pedido(
    p_id_compra int,
    p_id_agente int,
    p_factura_comercial varchar(50),
    p_id_moneda int,
    p_costo_flete_maritimo decimal(12,2),
    p_volumen_total_conteiner_m3 decimal(8,2),
    p_honorarios decimal(12,2),
    p_peso_neto_total decimal(8,2) default null,
    p_peso_bruto_total decimal(8,2) default null
)
language plpgsql
as $$
declare
    v_estado_actual varchar(30);
    v_factura_limpia varchar(50);
    v_tasa_cambio decimal(10,4);
    v_monto_total_origen decimal(12,2) := 0;
    v_monto_total_usd decimal(12,2) := 0;
    r_detalle record;
begin
    v_factura_limpia := trim(p_factura_comercial);
    -- 1. Validar que el pedido exista y esté en estado 'Pendiente' usando 'if not'
    select estado_del_pedido into v_estado_actual
    from compra
    where id_compra = p_id_compra;
    if not found then
        raise exception 'El pedido con ID % no existe.', p_id_compra;
    end if;
    if not (v_estado_actual = 'Pendiente') then
        raise exception 'El pedido no puede ser aprobado porque su estado actual es "%" (debe estar en "Pendiente").', v_estado_actual;
    end if;
    -- 2. Validaciones de campos obligatorios y unicidad de factura
    if v_factura_limpia = '' or v_factura_limpia is null then
        raise exception 'La factura comercial es obligatoria para aprobar el pedido.';
    end if;
    if exists (select 1 from compra where lower(trim(factura_comercial)) = lower(v_factura_limpia) and id_compra <> p_id_compra) then
        raise exception 'La factura comercial "%" ya se encuentra registrada en otra orden de compra.', v_factura_limpia;
    end if;
    if not exists (select 1 from agente_logistico where id_agente = p_id_agente) then
        raise exception 'El agente logístico con ID % no existe.', p_id_agente;
    end if;
    if not exists (select 1 from moneda where id_moneda = p_id_moneda) then
        raise exception 'La moneda con ID % no existe.', p_id_moneda;
    end if;
    if p_volumen_total_conteiner_m3 <= 0 then
        raise exception 'El volumen total del contenedor debe ser mayor a 0.';
    end if;
    -- 3. Obtener la Tasa de Cambio oficial
    v_tasa_cambio := fn_obtener_tasa_cambio(p_id_moneda);
    -- 4. Actualizar la cabecera con los datos globales y cambiar el estado a 'Por llegar'
    update compra
    set
        id_agente = p_id_agente,
        factura_comercial = v_factura_limpia,
        id_moneda = p_id_moneda,
        tasa_cambio = v_tasa_cambio,
        costo_flete_maritimo = p_costo_flete_maritimo,
        volumen_total_conteiner_m3 = p_volumen_total_conteiner_m3,
        peso_neto_total = p_peso_neto_total,
        peso_bruto_total = p_peso_bruto_total,
        honorarios = p_honorarios,
        estado_del_pedido = 'Por llegar'
    where id_compra = p_id_compra;
    -- 5. Procesar y actualizar cada línea del detalle (conversión a USD y prorrateo unitario)
    for r_detalle in
        select id_detalle_compra, cantidad_unidades, precio_unitario_origen, nr_cajas, volumen_caja_m3
        from detalle_compra
        where id_compra = p_id_compra
    loop
        -- Validar que el ítem tenga datos físicos registrados para el prorrateo
        if r_detalle.nr_cajas is null or r_detalle.nr_cajas <= 0 or r_detalle.volumen_caja_m3 is null or r_detalle.volumen_caja_m3 <= 0 then
            raise exception 'El detalle con ID % no tiene registrado un número de cajas o volumen de caja válido.', r_detalle.id_detalle_compra;
        end if;
        -- Actualizar precios en USD y costos unitarios usando las funciones puras
        update detalle_compra
        set
            precio_unitario_usd = round(precio_unitario_origen / v_tasa_cambio, 2),
            costo_flete_maritimo_unitario = fn_calcular_flete_maritimo_unitario(
                p_costo_flete_maritimo,
                r_detalle.nr_cajas,
                r_detalle.volumen_caja_m3,
                p_volumen_total_conteiner_m3,
                r_detalle.cantidad_unidades
            ),
            costo_flete_maritimo_honorario_unitario = fn_calcular_honorario_unitario(
                p_honorarios,
                r_detalle.nr_cajas,
                r_detalle.volumen_caja_m3,
                p_volumen_total_conteiner_m3,
                r_detalle.cantidad_unidades
            )
        where id_detalle_compra = r_detalle.id_detalle_compra;
        -- Acumular el monto total en origen
        v_monto_total_origen := v_monto_total_origen + (r_detalle.cantidad_unidades * r_detalle.precio_unitario_origen);
    end loop;
    -- 6. Consolidar el cálculo de los montos totales en la cabecera
    -- Convención de tasa: unidades de la moneda por 1 USD  =>  USD = origen / tasa
    v_monto_total_usd := round(v_monto_total_origen / v_tasa_cambio, 2);
    update compra
    set
        monto_total_origen = v_monto_total_origen,
        monto_total_usd = v_monto_total_usd
    where id_compra = p_id_compra;
    raise notice '✅ Pedido ID % aprobado exitosamente. Monto Origen: %, Monto USD: %.', p_id_compra, v_monto_total_origen, v_monto_total_usd;
end;
$$;

-- p_abortar_pedido
-- El trigger tr_validar_transicion_estado_pedido permite pasar a 'Abortado' desde
-- 'Pendiente' y 'Por llegar', pero no existía ningún procedimiento que lo hiciera.
-- El trigger valida la transición; aquí solo se pide el cambio.
create or replace procedure p_abortar_pedido(
    p_id_compra int
)
language plpgsql
as $$
declare
    v_estado varchar(30);
begin
    select estado_del_pedido into v_estado from compra where id_compra = p_id_compra for update;
    if not found then
        raise exception 'El pedido con ID % no existe.', p_id_compra;
    end if;
    if v_estado = 'Abortado' then
        raise exception 'El pedido con ID % ya se encuentra abortado.', p_id_compra;
    end if;
    update compra set estado_del_pedido = 'Abortado' where id_compra = p_id_compra;   -- valida el trigger
    raise notice 'Pedido ID % abortado.', p_id_compra;
end;
$$;
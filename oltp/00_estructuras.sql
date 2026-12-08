create table moneda (
    id_moneda serial primary key,
    codigo_iso varchar(3) unique not null, -- Ej: 'USD', 'BOB', 'EUR', 'CNY'
    nombre_moneda varchar(50) not null,   -- Ej: 'Dólar Estadounidense', 'Boliviano'
    simbolo varchar(5) not null,           -- Ej: '$', 'Bs'
    activo boolean default true
);

create table tipo_cambio_historico (
    id_tipo_cambio serial primary key,
    id_moneda int not null,
    fecha date not null default current_date,
    tasa_respecto_usd decimal(10,4) not null, -- Cuántas unidades de esta moneda equivalen a 1 USD
    constraint fk_tc_moneda foreign key (id_moneda) references moneda(id_moneda),
    constraint uq_moneda_fecha unique(id_moneda, fecha)
);

/* MÓDULO USUARIO                             */
create table rol (
    id_rol serial primary key,
    nombre_rol varchar(50) not null,
    activo boolean default true
);

create table sede (
    id_sede serial primary key,
    nombre_sede varchar(100) not null,
    tipo varchar(30) not null,
    activo boolean default true
);

create table usuario (
    id_usuario serial primary key,
    nombre varchar(50) not null,
    apellido varchar(50) not null,
    correo varchar(100) unique not null,
    telefono varchar(12) not null,
    id_rol int not null,
    id_sede int null,
    fecha_ingreso date default current_date,
    activo boolean default true,
    constraint fk_usuario_rol foreign key (id_rol) references rol(id_rol),
    constraint fk_usuario_sede foreign key (id_sede) references sede(id_sede)
);

create table user_name (
    id_user_name serial primary key,
    id_usuario int not null,
    user_name varchar(50) unique not null,
    password_user varchar(60) not null,
    fecha_registro date default current_date,
    activo boolean default true,
    constraint fk_credencial_usuario foreign key (id_usuario) references usuario(id_usuario)
);

/* MÓDULO COMPRA                              */
create table proveedor (
    id_proveedor serial primary key,
    nombre_proveedor varchar(50) not null unique,
    telefono varchar(12) not null,
    correo varchar(100) not null,
    confiabilidad varchar(20) default 'normal',
    activo boolean default true
);

create table agente_logistico (
    id_agente serial primary key,
    nombre_agente varchar(50) not null unique,
    telefono varchar(12) not null,
    confiabilidad varchar(20) default 'normal',
    activo boolean default true,
    correo varchar(50) not null
);

create table compra (
    id_compra serial primary key,
    id_proveedor int not null,
    id_agente int,
    factura_comercial varchar(50) unique not null,
    fecha_compra date not null default current_date,
    costo_flete_maritimo decimal(9,2), -- Expresado en USD
    volumen_total_conteiner_m3 decimal(8,2),
    peso_neto_total decimal(8,2),
    peso_bruto_total decimal(8,2),
    estado_del_pedido varchar(30) not null,
    -- Manejo de moneda y conversión
    id_moneda int not null,           -- Moneda en la que facturó el proveedor (Ej: CNY, USD)
    tasa_cambio decimal(10,4) not null,            -- Tasa aplicada ese día respecto al USD
    monto_total_origen decimal(12,2) not null,   -- Monto total en la moneda original del proveedor
    monto_total_usd decimal(12,2) not null, -- Monto total normalizado a USD (Base para reportes)
    honorarios decimal(9,2),                       -- Expresado en USD
    constraint fk_compra_proveedor foreign key (id_proveedor) references proveedor(id_proveedor),
    constraint fk_compra_agente foreign key (id_agente) references agente_logistico(id_agente),
    constraint fk_compra_moneda foreign key (id_moneda) references moneda(id_moneda)
);

/* PRODUCTOS                                  */
create table categoria (
    id_categoria serial primary key,
    nombre_categoria varchar(50) not null,
    porcentaje_margen_ganancia decimal(5,4) not null,
    activo boolean not null default true,
    gravamen_arancelario decimal(5,4) not null
);

create table marca (
    id_marca serial primary key,
    marca varchar(50) not null,
    activo boolean not null default true
);

create table producto (
    id_producto serial primary key,
    nombre_producto varchar(100) unique not null,
    id_categoria int not null,
    id_marca int not null,
    descripcion text null,
    stock_minimo int not null default 0,
    activo boolean default true,
    constraint fk_producto_categoria foreign key (id_categoria) references categoria(id_categoria),
    constraint fk_producto_marca foreign key (id_marca) references marca(id_marca)
);

create table detalle_compra (
    id_detalle_compra serial primary key,
    id_compra int not null,
    id_producto int not null,
    cantidad_unidades int not null,
    nr_cajas int,
    volumen_caja_m3 decimal(8,2),
    peso_neto_kg decimal(8,2),
    peso_bruto_kg decimal(8,2),
    costo_flete_maritimo_unitario decimal(9,2),
    precio_unitario_origen decimal(10,2) not null,
    precio_unitario_usd decimal(10,2) not null,
    costo_flete_maritimo_honorario_unitario decimal(9,2),
    constraint fk_detalle_compra_compra foreign key (id_compra) references compra(id_compra),
    constraint fk_detalle_compra_producto foreign key (id_producto) references producto(id_producto)
);

create table producto_sede (
    id_producto_sede serial primary key,
    id_sede int not null,
    id_producto int not null,
    stock_minimo int,
    activo boolean default true,
    constraint fk_producto_sede_sede foreign key (id_sede) references sede(id_sede),
    constraint fk_producto_sede_producto foreign key (id_producto) references producto(id_producto)
);

/* MÓDULO DE LOGÍSTICA                        */
create table movimiento (
    id_movimiento serial primary key,
    tipo_movimiento varchar(50) not null,
    id_usuario int not null,
    id_usuario_autorizador int null,
    id_sede_origen int null,
    id_sede_destino int null,
    estado varchar(30),
    motivo_o_documento text,
    fecha_hora timestamp default current_timestamp,
    constraint fk_movimiento_usuario foreign key (id_usuario) references usuario(id_usuario),
    constraint fk_movimiento_usuario_autorizador foreign key (id_usuario_autorizador) references usuario(id_usuario),
    constraint fk_movimiento_sede_origen foreign key (id_sede_origen) references sede(id_sede),
    constraint fk_movimiento_sede_destino foreign key (id_sede_destino) references sede(id_sede)
);

create table recepcion (
    id_recepcion serial primary key,
    id_sede int not null,
    id_usuario int not null,
    fecha_recepcion date not null default current_date,
    estado_recepcion varchar(20) not null,
    constraint fk_recepcion_sede foreign key (id_sede) references sede(id_sede),
    constraint fk_recepcion_usuario foreign key (id_usuario) references usuario(id_usuario)
);

create table recepcion_compra (
    id_recepcion int primary key,
    id_compra int not null unique,
    constraint fk_rc_recepcion foreign key (id_recepcion) references recepcion(id_recepcion) on delete cascade,
    constraint fk_rc_compra foreign key (id_compra) references compra(id_compra)
);

create table recepcion_movimiento (
    id_recepcion int primary key,
    id_movimiento int not null unique,
    constraint fk_rm_recepcion foreign key (id_recepcion) references recepcion(id_recepcion) on delete cascade,
    constraint fk_rm_movimiento foreign key (id_movimiento) references movimiento(id_movimiento)
);

create table detalle_recepcion (
    id_detalle_recepcion serial primary key,
    id_recepcion int not null,
    id_producto int not null,
    cantidad_esperada int not null default 0,
    cantidad_recibida int not null,
    cantidad_danada int not null default 0,
    observacion text,
    constraint fk_dr_recepcion foreign key (id_recepcion) references recepcion(id_recepcion) on delete cascade,
    constraint fk_dr_producto foreign key (id_producto) references producto(id_producto),
    constraint uq_dr_recepcion_producto unique (id_recepcion, id_producto),
    constraint ck_dr_cantidades check (
        cantidad_esperada >= 0 and cantidad_recibida >= 0
        and cantidad_danada >= 0 and cantidad_danada <= cantidad_recibida)
);

-- Costos globales de la importación / movimiento en Bolivia
create table costo_logistico_bolivia (
    id_costo_logistico serial primary key,
    id_movimiento int not null,
    -- Moneda original en la que se pagó la logística local (ej. BOB o USD)
    id_moneda int not null,
    tasa_cambio decimal(10,4) not null,
    -- Gastos en la moneda de pago original
    costo_flete_terrestre_origen decimal(10,2),
    aranceles_aduaneros_origen decimal(10,2),
    costo_iva_importacion_origen decimal(10,2),
    -- Gastos normalizados en USD para la contabilidad central
    costo_flete_terrestre_usd decimal(10,2) not null,
    aranceles_aduaneros_usd decimal(10,2) not null,
    costo_iva_importacion_usd decimal(10,2) not null,
    constraint fk_costo_logistico_movimiento foreign key (id_movimiento) references movimiento(id_movimiento),
    constraint fk_costo_logistico_moneda foreign key (id_moneda) references moneda(id_moneda)
);

-- Costo landed final del producto prorrateado y estandarizado en USD
create table costo_producto (
    id_costo_producto serial primary key,
    id_movimiento int not null,
    id_producto int not null,
    -- Todos los desgloses unitarios expresados estrictamente en USD (con 4 decimales para precisión)
    costo_flete_terrestre_unitario_usd decimal(9,2),
    costo_arancel_unitario_usd decimal(9,2),
    costo_iva_unitario_usd decimal(9,2),
    -- Costo Landed Final unitario del producto (Base para valoración de stock y márgenes)
    costo_producto_final_usd decimal(9,2) not null,
    constraint fk_costo_producto_movimiento foreign key (id_movimiento) references movimiento(id_movimiento),
    constraint fk_costo_producto_producto foreign key (id_producto) references producto(id_producto)
);

/* ========================================== */
/* MÓDULO INVENTARIO                          */
/* ========================================== */
create table estado_item (
    id_estado serial primary key,
    nombre_estado varchar(30) not null,
    activo boolean default true
);

create table item (
    id_item varchar(30) primary key,
    id_producto int not null,
    id_estado int not null default 1,
    id_sede int not null,
id_compra int not null,
    constraint fk_item_producto foreign key (id_producto) references producto(id_producto),
    constraint fk_item_compra foreign key (id_compra) references compra(id_compra),
    constraint fk_item_estado foreign key (id_estado) references estado_item(id_estado),
    constraint fk_item_sede foreign key (id_sede) references sede(id_sede)
);

create table precio_producto_sede (
    id_precio_producto_sede serial primary key,
    id_producto int not null,
    id_sede int not null,
    precio_recomendado_ultimo_registro_usd decimal(9,2),
    precio_recomendado_promedio_usd decimal(9,2),
    precio_venta_usd decimal(9,2),
    id_usuario int not null,
    fecha_actualizacion timestamp default current_timestamp,
    precio_recomendado_por_mayor_usd decimal(9,2),
    activo boolean default true,
    constraint fk_precio_producto_sede_producto foreign key (id_producto) references producto(id_producto),
    constraint fk_precio_producto_sede_sede foreign key (id_sede) references sede(id_sede),
    constraint fk_precio_producto_sede_usuario foreign key (id_usuario) references usuario(id_usuario)
);

create table detalle_movimiento (
    id_detalle_movimiento serial primary key,
    id_movimiento int not null,
    id_item varchar(50) not null,
    id_estado_origen int not null,
    id_estado_destino int not null,
    constraint fk_detalle_movimiento_movimiento foreign key (id_movimiento) references movimiento(id_movimiento),
    constraint fk_detalle_movimiento_item foreign key (id_item) references item(id_item),
    constraint fk_detalle_movimiento_estado_origen foreign key (id_estado_origen) references estado_item(id_estado),
    constraint fk_detalle_movimiento_estado_destino foreign key (id_estado_destino) references estado_item(id_estado)
);

/* ========================================== */
/* MÓDULO DE VENTAS                           */
/* ========================================== */
create table cliente (
    id_cliente serial primary key,
    razon_social_o_nombre varchar(150) not null,
    nit_ci varchar(20) unique not null,
    activo boolean default true,
    fidelidad varchar(50)
);

create table venta (
    id_venta serial primary key,
    nro_factura varchar(30) unique,
    id_cliente int not null,
    id_usuario int not null,
    id_sede int not null,
    fecha_venta date not null default current_date,
    -- Manejo de moneda y conversión
    id_moneda int not null,                        -- Moneda en la que pagó el cliente (Ej: BOB o USD)
    tasa_cambio decimal(10,4) not null,            -- Tasa de cambio de ese día respecto a USD
    monto_total_origen decimal(10,2) not null,     -- Lo que pagó el cliente (ej. en Bolivianos)
    monto_total_usd decimal(10,2) not null,        -- Monto convertido y guardado estáticamente en USD
    descuento decimal(5,4),
    constraint fk_venta_cliente foreign key (id_cliente) references cliente(id_cliente),
    constraint fk_venta_usuario foreign key (id_usuario) references usuario(id_usuario),
    constraint fk_venta_sede foreign key (id_sede) references sede(id_sede),
    constraint fk_venta_moneda foreign key (id_moneda) references moneda(id_moneda)
);

create table detalle_venta (
    id_detalle_venta serial primary key,
    id_venta int not null,
    id_item varchar(30) unique not null,
    precio_unitario_venta_origen decimal(10,2) not null,
    precio_unitario_venta_usd decimal(10,2) not null,
    descuento_unitario decimal(10,2) default 0.00,
    constraint fk_detalle_venta_venta foreign key (id_venta) references venta(id_venta),
    constraint fk_detalle_venta_item foreign key (id_item) references item(id_item)
);

create table reserva (
    id_reserva serial primary key,
    id_cliente int not null,
    id_usuario int not null,
    fecha_reserva timestamp default current_timestamp,
    fecha_vencimiento timestamp not null,
    estado_reserva varchar(30) not null,
    constraint fk_reserva_cliente foreign key (id_cliente) references cliente(id_cliente),
    constraint fk_reserva_usuario foreign key (id_usuario) references usuario(id_usuario)
);

create table detalle_reserva (
    id_detalle_reserva serial primary key,
    id_reserva int not null,
    id_item varchar(30) not null,
    constraint fk_detalle_reserva_reserva foreign key (id_reserva) references reserva(id_reserva),
    constraint fk_detalle_reserva_item foreign key (id_item) references item(id_item)
);

/* ========================================== */
/* MÓDULO AUDITORÍA                           */
/* ========================================== */
create table reclamo (
    id_reclamo serial primary key,
    id_recepcion int not null,
    id_usuario int not null,
    id_producto int not null,
    tipo_fallo varchar(30) not null,
    entidad_reclamada varchar(50) not null,
    cantidad int,
    monto_reclamado_usd decimal(9,2),
    descripcion text,
    estado_reclamo varchar(20) not null default 'Pendiente',
    fecha_reclamo date not null default current_date,
    constraint fk_reclamo_recepcion foreign key (id_recepcion) references recepcion(id_recepcion),
    constraint fk_reclamo_usuario foreign key (id_usuario) references usuario(id_usuario),
    constraint fk_reclamo_producto foreign key (id_producto) references producto(id_producto)
);

create table historial_reclamo (
    id_historial_reclamo serial primary key,
    id_reclamo int not null,
    id_usuario int not null,
    estado_anterior varchar(20) null,
    estado_nuevo varchar(20) not null,
descripcion text,
    fecha_hora timestamp default current_timestamp,
    constraint fk_historial_reclamo_reclamo foreign key (id_reclamo) references reclamo(id_reclamo),
    constraint fk_historial_reclamo_usuario foreign key (id_usuario) references usuario(id_usuario)
);


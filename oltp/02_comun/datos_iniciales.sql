
-- Estados del ítem
insert into estado_item (id_estado, nombre_estado) values
    (1, 'Disponible'),
    (2, 'Reservado'),
    (3, 'En Tránsito'),
    (4, 'Vendido'),
    (5, 'Bloqueado'),
    (6, 'Baja');

-- Roles
insert into rol (id_rol, nombre_rol) values
    (1, 'Encargado de Almacén'),
    (2, 'Vendedor'),
    (3, 'Manager'),
    (4, 'Jefe de recursos humanos'),
    (5, 'Auditor general'),
    (6, 'Analista Power BI');

-- Monedas
insert into moneda (id_moneda, codigo_iso, nombre_moneda, simbolo) values
    (1, 'USD', 'Dólar Estadounidense', '$'),
    (2, 'BOB', 'Boliviano', 'Bs'),
    (3, 'CNY', 'Yuan Chino', '¥');

-- Tipo de cambio inicial (unidades de la moneda por 1 USD). Sin tasa no se puede aprobar una compra.
insert into tipo_cambio_historico (id_moneda, tasa_respecto_usd) values
    (1, 1.0000),
    (2, 6.9600),
    (3, 7.2000);

-- Sedes. La tabla sede no tiene columna de ubicación: se agrega aquí (no afecta a nada existente).
alter table sede add column if not exists ubicacion varchar(100);

insert into sede (id_sede, nombre_sede, tipo, ubicacion) values
    (1, 'Zofri',       'Almacen', 'Arica'),
    (2, 'La Comercio', 'Tienda',  'La Paz'),
    (3, 'Equipetrol',  'Tienda',  'Santa Cruz');

-- Trabajadores
-- user_name = nombre.apellido en minúsculas y contraseña igual al user_name.
-- Cambia el nombre/correo/teléfono si quieres.
insert into usuario (id_usuario, nombre, apellido, correo, telefono, id_rol, id_sede) values
    (1, 'Ana', 'Rodriguez', 'ana.rodriguez@devotion.com', '70000001', 4, null),
    (2,'Juan','Perez','juan.perez@devotion.com','70000002',1,1),
    (3,'Carlos','Torrez','carlos.mamani@devotion.com','70000003',2,2),
    (4,'Lucia','Flores','lucia.flores@devotion.com','70000004',3,null),
    (5,'Roberto','Vargas','roberto.vargas@devotion.com','70000005',5,null),
    (6,'Sofia','Paz','sofia.condori@devotion.com','70000006',6,null);

insert into user_name (id_usuario, user_name, password_user) values
    (1,'ana', '1234'),
    (2,'juan','1234'),
    (3,'carlos','1234'),
    (4,'lucia','1234'),
    (5,'roberto','1234'),
    (6,'sofia','1234');

-- Reajustar secuencias para que el próximo id sea el siguiente al último cargado
select setval(pg_get_serial_sequence('estado_item', 'id_estado'), (select max(id_estado) from estado_item));
select setval(pg_get_serial_sequence('rol', 'id_rol'), (select max(id_rol) from rol));
select setval(pg_get_serial_sequence('moneda', 'id_moneda'), (select max(id_moneda) from moneda));
select setval(pg_get_serial_sequence('sede', 'id_sede'), (select max(id_sede) from sede));
select setval(pg_get_serial_sequence('usuario', 'id_usuario'), (select max(id_usuario) from usuario));
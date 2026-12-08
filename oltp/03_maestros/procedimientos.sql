/* Módulo: Maestros: monedas, tipo de cambio, marcas, categorías, roles, sedes y usuarios
   Archivo: PROCEDIMIENTOS */

-- PROCEDIMIENTOS v5 (COMPRAS)
-- p_crear_moneda
create or replace procedure p_crear_moneda(
    p_codigo_iso varchar(3),
    p_nombre_moneda varchar(50),
    p_simbolo varchar(5)
)
language plpgsql
as $$
declare
    v_codigo_iso varchar(3);
    v_nombre_moneda varchar(50);
    v_simbolo varchar(5);
begin
    v_codigo_iso := upper(trim(p_codigo_iso));
    v_nombre_moneda := trim(p_nombre_moneda);
    v_simbolo := trim(p_simbolo);
    if v_codigo_iso = '' or v_codigo_iso is null then
        raise exception 'El código ISO de la moneda es obligatorio y no puede estar vacío.';
    end if;
    if v_nombre_moneda = '' or v_nombre_moneda is null then
        raise exception 'El nombre de la moneda es obligatorio y no puede estar vacío.';
    end if;
    if v_simbolo = '' or v_simbolo is null then
        raise exception 'El símbolo de la moneda es obligatorio y no puede estar vacío.';
    end if;
    if exists (
        select 1
        from moneda
        where codigo_iso = v_codigo_iso
    ) then
        raise exception 'La moneda con el código ISO "%" ya se encuentra registrada en el sistema.', v_codigo_iso;
    end if;
    if exists (
        select 1
        from moneda
        where lower(nombre_moneda) = lower(v_nombre_moneda)
    ) then
        raise exception 'La moneda con el nombre "%" ya se encuentra registrada en el sistema.', v_nombre_moneda;
    end if;
    insert into moneda (
        codigo_iso,
        nombre_moneda,
        simbolo,
        activo
    ) values (
        v_codigo_iso,
        v_nombre_moneda,
        v_simbolo,
        true
    );
    raise notice 'Moneda "%" creada exitosamente.', v_codigo_iso;
end;
$$;

-- p_crear_tipo_cambio_historico
create or replace procedure p_crear_tipo_cambio_historico(
    p_id_moneda int,
p_tasa_respecto_usd decimal(10,4),
    p_fecha date default current_date
)
language plpgsql
as $$
declare
    v_fecha date;
begin
    v_fecha := coalesce(p_fecha, current_date);
    -- Validar que la moneda exista en el sistema[cite: 1]
    if not exists (select 1 from moneda where id_moneda = p_id_moneda) then
        raise exception 'La moneda con ID % no existe en el sistema.', p_id_moneda;
    end if;
    -- Validar que la tasa sea un valor positivo válido
    if p_tasa_respecto_usd is null or p_tasa_respecto_usd <= 0 then
        raise exception 'La tasa de cambio respecto al USD debe ser mayor a 0.';
    end if;
    -- Validar unicidad (evitar duplicados para la misma moneda en la misma fecha según restricción uq_moneda_fecha)[cite: 1]
    if exists (
        select 1
        from tipo_cambio_historico
        where id_moneda = p_id_moneda and fecha = v_fecha
    ) then
        raise exception 'Ya existe un tipo de cambio registrado para esta moneda en la fecha %.', v_fecha;
    end if;
    -- Insertar el registro en el historial de tipo de cambio[cite: 1]
    insert into tipo_cambio_historico (
        id_moneda,
        fecha,
        tasa_respecto_usd
    ) values (
        p_id_moneda,
        v_fecha,
        p_tasa_respecto_usd
    );
    raise notice 'Tipo de cambio histórico registrado exitosamente para la fecha %.', v_fecha;
end;
$$;

-- p_crear_marca
create or replace procedure p_crear_marca(
    p_marca varchar(50)
)
language plpgsql
as $$
declare
    v_marca varchar(50);
begin
    v_marca := trim(p_marca);
    if v_marca = '' or v_marca is null then
        raise exception 'El nombre de la marca es obligatorio y no puede estar vacío.';
    end if;
    if exists (
        select 1
        from marca
        where lower(trim(marca)) = lower(v_marca)
    ) then
        raise exception 'La marca "%" ya se encuentra registrada en el sistema.', v_marca;
    end if;
    insert into marca (
        marca
    ) values (
        v_marca
    );
    raise notice 'Marca "%" creada exitosamente.', v_marca;
end;
$$;

-- 1
create or replace procedure p_crear_categoria(
    p_nombre_categoria varchar(50),
    p_porcentaje_margen_ganancia decimal(5,4),
    p_gravamen_arancelario decimal(5,4)
)
language plpgsql
as $$
declare
    v_nombre_categoria varchar(50);
begin
    v_nombre_categoria := trim(p_nombre_categoria);
    if v_nombre_categoria = '' or v_nombre_categoria is null then
        raise exception 'El nombre de la categoría es obligatorio y no puede estar vacío.';
    end if;
    if p_porcentaje_margen_ganancia is null or p_porcentaje_margen_ganancia < 0 then
        raise exception 'El porcentaje de margen de ganancia debe ser un valor válido mayor o igual a 0.';
    end if;
    if p_gravamen_arancelario is null or p_gravamen_arancelario < 0 then
        raise exception 'El gravamen arancelario debe ser un valor válido mayor o igual a 0.';
    end if;
    if exists (
        select 1
        from categoria
        where lower(trim(nombre_categoria)) = lower(v_nombre_categoria)
    ) then
        raise exception 'La categoría "%" ya se encuentra registrada en el sistema.', v_nombre_categoria;
    end if;
    insert into categoria (
        nombre_categoria,
        porcentaje_margen_ganancia,
        gravamen_arancelario,
        activo
    ) values (
        v_nombre_categoria,
        p_porcentaje_margen_ganancia,
        p_gravamen_arancelario,
        true
    );
    raise notice 'Categoría "%" creada exitosamente.', v_nombre_categoria;
end;
$$;

-- p_crear_rol
create or replace procedure p_crear_rol(
    p_nombre_rol varchar(50)
)
language plpgsql
as $$
declare
    v_nombre_limpio varchar(50);
begin
    v_nombre_limpio := trim(p_nombre_rol);
    -- Validar que no esté vacío
    if v_nombre_limpio = '' or v_nombre_limpio is null then
        raise exception 'El nombre del rol es obligatorio y no puede estar vacío.';
    end if;
    -- Validar duplicidad insensible a mayúsculas/minúsculas
    if exists (
        select 1
        from rol
        where lower(trim(nombre_rol)) = lower(v_nombre_limpio)
    ) then
        raise exception 'El rol "%" ya existe en la base de datos.', v_nombre_limpio;
    end if;
    -- Inserción corregida (sin comas sobrantes)
    insert into rol (
        nombre_rol
    ) values (
        v_nombre_limpio
    );
    raise notice 'Rol "%" creado exitosamente.', v_nombre_limpio;
end;
$$;

-- p_crear_sede
 create or replace procedure p_crear_sede(
    p_nombre_sede varchar(100),
    p_tipo varchar(30)
)
language plpgsql
as $$
declare
    v_nombre_limpio varchar(100);
begin
    v_nombre_limpio := trim(p_nombre_sede);
    -- Validar que los campos obligatorios no estén vacíos
    if v_nombre_limpio = '' or v_nombre_limpio is null then
        raise exception 'El nombre de la sede es obligatorio y no puede estar vacío.';
    end if;
    if p_tipo = '' or p_tipo is null then
        raise exception 'El tipo de sede es obligatorio (ej. Tienda, Almacén).';
    end if;
    -- Verificar duplicidad de nombre de sede (insensible a mayúsculas/minúsculas)
    if exists (
        select 1
        from sede
        where lower(trim(nombre_sede)) = lower(v_nombre_limpio)
    ) then
        raise exception 'La sede "%" ya se encuentra registrada en el sistema.', v_nombre_limpio;
    end if;
if p_tipo not in ('Tienda', 'Almacen') then
    raise exception 'El tipo de sede "%" no es válido. Solo se permite Tienda o Almacen.', p_tipo;
end if;
    -- Inserción corregida (sin comas sobrantes)
    insert into sede (
        nombre_sede,
        tipo
    ) values (
        v_nombre_limpio,
        p_tipo
    );
    raise notice 'Sede "%" de tipo "%" creada exitosamente.', v_nombre_limpio, p_tipo;
end;
$$;

-- p_crear_usuario
create or replace procedure p_crear_usuario(
    p_nombre varchar(50),
    p_apellido varchar(50),
    p_correo varchar(100),
    p_telefono varchar(12),
    p_id_rol int,
    p_id_sede int default null
)
language plpgsql
as $$
declare
    v_nombre varchar(50);
    v_apellido varchar(50);
    v_correo varchar(100);
    v_telefono varchar(12);
    v_user_name varchar(50);
    v_password_user varchar(60);
    v_id_usuario int;
begin
    v_nombre    := trim(p_nombre);
    v_apellido  := trim(p_apellido);
    v_correo    := lower(trim(p_correo));
    v_telefono  := trim(p_telefono);
    v_user_name := lower(v_nombre || '.' || v_apellido);
    v_password_user := lower(v_nombre || '.' || v_apellido);
    if v_nombre = '' or v_nombre is null or v_apellido = '' or v_apellido is null or v_correo = '' or v_correo is null or v_user_name = '' then
        raise exception 'Todos los campos de texto del usuario (nombre, apellido, correo, username) son obligatorios.';
    end if;
    -- Validar existencia de la Clave Foránea de Rol[cite: 2]
    if not exists (select 1 from rol where id_rol = p_id_rol) then
        raise exception 'El rol especificado con ID % no existe en la base de datos.', p_id_rol;
    end if;
    -- Validar existencia de la Clave Foránea de Sede (si fue proporcionada)[cite: 2]
    if p_id_sede is not null and not exists (select 1 from sede where id_sede = p_id_sede) then
        raise exception 'La sede especificada con ID % no existe en la base de datos.', p_id_sede;
    end if;
    -- Validar unicidad del Correo Electrónico[cite: 2]
    if exists (select 1 from usuario where lower(correo) = v_correo) then
        raise exception 'El correo electrónico "%" ya pertenece a otro usuario registrado.', v_correo;
    end if;
    -- Validar unicidad del Teléfono[cite: 2]
    if exists (select 1 from usuario where telefono = v_telefono) then
        raise exception 'El teléfono del usuario "%" ya está en uso. Por favor elija otro.', v_telefono;
    end if;
    -- Insertar usuario (omitiendo columnas con valores por defecto: fecha_ingreso, activo)[cite: 1, 2]
    insert into usuario (
        nombre,
        apellido,
        correo,
        telefono,
        id_rol,
        id_sede
    ) values (
        v_nombre,
        v_apellido,
        p_correo,
        v_telefono,
        p_id_rol,
        p_id_sede
    ) returning id_usuario into v_id_usuario;
    -- Insertar credencial en user_name (omitiendo columnas con valores por defecto: fecha_registro, activo)[cite: 1, 2]
    insert into user_name (
        id_usuario,
        user_name,
        password_user
    ) values (
        v_id_usuario,
        v_user_name,
        v_password_user
    );
    raise notice 'Usuario "%" creado exitosamente con el nombre de usuario "%".', v_nombre, v_user_name;
end;
$$;

-- p_actualizar_usuario 
-- Cambia los datos personales. Lo que llegue NULL se conserva. 
-- Para dejar al usuario SIN sede (ej. un manager) enviar p_quitar_sede = true.
create or replace procedure p_actualizar_usuario(
    p_id_usuario int,
    p_nombre varchar(50) default null,
    p_apellido varchar(50) default null,
    p_correo varchar(100) default null,
    p_telefono varchar(12) default null,
    p_id_rol int default null,
    p_id_sede int default null,
    p_quitar_sede boolean default false
)
language plpgsql
as $$
declare
    v_nombre varchar(50);
    v_apellido varchar(50);
    v_correo varchar(100);
    v_telefono varchar(12);
begin
    if not exists (select 1 from usuario where id_usuario = p_id_usuario) then
        raise exception 'El usuario con ID % no existe.', p_id_usuario;
    end if;
    v_nombre := nullif(trim(p_nombre), '');
    v_apellido := nullif(trim(p_apellido), '');
    v_correo := nullif(lower(trim(p_correo)), '');
    v_telefono := nullif(trim(p_telefono), '');
    if p_nombre is null and p_apellido is null and p_correo is null and p_telefono is null
        and p_id_rol is null and p_id_sede is null and not coalesce(p_quitar_sede, false) then
        raise exception 'No se indicó ningún dato para actualizar.';
    end if;
    if p_nombre is not null and v_nombre is null then
        raise exception 'El nombre del usuario no puede estar vacío.';
    end if;
    if p_apellido is not null and v_apellido is null then
        raise exception 'El apellido del usuario no puede estar vacío.';
    end if;
    if p_correo is not null and v_correo is null then
        raise exception 'El correo del usuario no puede estar vacío.';
    end if;
    if p_telefono is not null and v_telefono is null then
        raise exception 'El teléfono del usuario no puede estar vacío.';
    end if;
    if p_id_rol is not null and not exists (select 1 from rol where id_rol = p_id_rol) then
        raise exception 'El rol especificado con ID % no existe en la base de datos.', p_id_rol;
    end if;
    if p_id_sede is not null and not exists (select 1 from sede where id_sede = p_id_sede) then
        raise exception 'La sede especificada con ID % no existe en la base de datos.', p_id_sede;
    end if;
    if p_id_sede is not null and coalesce(p_quitar_sede, false) then
        raise exception 'No se puede asignar una sede y quitarla al mismo tiempo.';
    end if;
    if v_correo is not null and exists (
        select 1 from usuario where lower(correo) = v_correo and id_usuario <> p_id_usuario
    ) then
        raise exception 'El correo electrónico "%" ya pertenece a otro usuario registrado.', v_correo;
    end if;
    if v_telefono is not null and exists (
        select 1 from usuario where telefono = v_telefono and id_usuario <> p_id_usuario
    ) then
        raise exception 'El teléfono del usuario "%" ya está en uso. Por favor elija otro.', v_telefono;
    end if;
    update usuario
    set nombre = coalesce(v_nombre, nombre),
        apellido = coalesce(v_apellido, apellido),
        correo = coalesce(v_correo, correo),
        telefono = coalesce(v_telefono, telefono),
        id_rol = coalesce(p_id_rol, id_rol),
        id_sede = case when coalesce(p_quitar_sede, false) then null
        else coalesce(p_id_sede, id_sede) end
    where id_usuario = p_id_usuario;
    raise notice 'Usuario ID % actualizado exitosamente.', p_id_usuario;
end;
$$;

-- p_desactivar_usuario
-- "Eliminar" usuario = baja lógica (activo = false). Desactiva también su
-- credencial para que ya no pueda iniciar sesión. No borra nada.
create or replace procedure p_desactivar_usuario(
    p_id_usuario int
)
language plpgsql
as $$
declare -- <--- Agregado el declare que faltaba
    v_activo boolean;
begin
    select coalesce(activo, true) into v_activo from usuario where id_usuario = p_id_usuario;
    if not found then
        raise exception 'El usuario con ID % no existe.', p_id_usuario;
    end if;
    if not v_activo then
        raise exception 'El usuario con ID % ya se encuentra inactivo.', p_id_usuario;
    end if;
    update usuario set activo = false where id_usuario = p_id_usuario;
    update user_name set activo = false where id_usuario = p_id_usuario;
    raise notice 'Usuario ID % desactivado exitosamente.', p_id_usuario;
end;
$$;

-- p_actualizar_credenciales
-- Cambia el user_name y/o la contraseña (sin hash). Lo que llegue NULL se conserva.
create or replace procedure p_actualizar_credenciales(
    p_id_usuario int,
    p_user_name varchar(50) default null,
    p_password varchar(60) default null
)
language plpgsql
as $$
declare
    v_user_name varchar(50);
begin
    if not exists (select 1 from usuario where id_usuario = p_id_usuario and coalesce(activo, true)) then
        raise exception 'El usuario con ID % no existe o está inactivo.', p_id_usuario;
    end if;
    if not exists (select 1 from user_name where id_usuario = p_id_usuario) then
        raise exception 'El usuario con ID % no tiene credenciales registradas.', p_id_usuario;
    end if;
    if p_user_name is null and p_password is null then
        raise exception 'No se indicó ningún dato para actualizar.';
    end if;
    v_user_name := lower(trim(p_user_name));
    if p_user_name is not null and v_user_name = '' then
        raise exception 'El nombre de usuario no puede estar vacío.';
    end if;
    if p_password is not null and trim(p_password) = '' then
        raise exception 'La contraseña no puede estar vacía.';
    end if;
    if v_user_name is not null and exists (
        select 1 from user_name where lower(user_name) = v_user_name and id_usuario <> p_id_usuario
    ) then
        raise exception 'El nombre de usuario "%" ya está en uso. Por favor elija otro.', v_user_name;
    end if;
    update user_name
    set user_name = coalesce(v_user_name, user_name),
        password_user = coalesce(p_password, password_user)
    where id_usuario = p_id_usuario;
    raise notice 'Credenciales del usuario ID % actualizadas exitosamente.', p_id_usuario;
end;
$$; 
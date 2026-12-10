-- fn_login
create or replace function fn_login( 
    p_user_name varchar, 
    p_password varchar 
) 
returns table ( 
    id_usuario int, 
    nombre varchar, 
    apellido varchar, 
    nombre_completo text,
    correo varchar,
    telefono varchar,
    id_rol int,
    nombre_rol varchar,
    id_sede int,
    nombre_sede varchar,
    tipo_sede varchar,
    user_name varchar,
    fecha_ingreso date
)
language sql
stable
as $$
select u.id_usuario, u.nombre, u.apellido, (u.nombre || ' ' || u.apellido),
u.correo, u.telefono, u.id_rol, r.nombre_rol,
u.id_sede, s.nombre_sede, s.tipo,
n.user_name, u.fecha_ingreso
from user_name n
join usuario u on u.id_usuario = n.id_usuario
join rol r on r.id_rol = u.id_rol
left join sede s on s.id_sede = u.id_sede
where lower(n.user_name) = lower(trim(p_user_name))
and n.password_user = p_password
and coalesce(n.activo, true)
and coalesce(u.activo, true);
$$; 

-- fn_listar_roles
create or replace function fn_listar_roles(
    p_incluir_inactivos boolean default false
)
returns table (
    id_rol int,
    nombre_rol varchar,
    activo boolean
)
language sql
stable
as $$
select r.id_rol, r.nombre_rol, coalesce(r.activo, true)
from rol r
where p_incluir_inactivos or coalesce(r.activo, true)
order by r.id_rol;
$$;

-- fn_listar_sedes
-- p_tipo opcional: 'Tienda' o 'Almacen' (ignora tildes y mayúsculas)  <--- Corregido el guion simple por doble guion
create or replace function fn_listar_sedes(
    p_tipo varchar default null,
    p_incluir_inactivos boolean default false
)
returns table (
    id_sede int,
    nombre_sede varchar,
    tipo varchar,
    activo boolean
)
language sql
stable
as $$
select s.id_sede, s.nombre_sede, s.tipo, coalesce(s.activo, true)
from sede s
where (p_tipo is null or fn_norm(s.tipo) = fn_norm(p_tipo))
and (p_incluir_inactivos or coalesce(s.activo, true))
order by s.id_sede; 
$$; 

-- fn_listar_usuarios 
-- Lista (o devuelve uno solo con p_id_usuario). NUNCA devuelve la contraseña. 
-- p_orden: 'nombre' | 'apellido' | 'correo' | 'fecha_ingreso' | cualquier otro = por id  <--- Corregido el guion simple
create or replace function fn_listar_usuarios( 
    p_id_usuario int default null, 
    p_id_rol int default null, 
    p_id_sede int default null, 
    p_incluir_inactivos boolean default false, 
    p_orden varchar default 'id_usuario' 
) 
returns table ( 
    id_usuario int, 
    nombre varchar, 
    apellido varchar, 
    nombre_completo text, 
    correo varchar, 
    telefono varchar, 
    id_rol int, 
    nombre_rol varchar, 
    id_sede int, 
    nombre_sede varchar, 
    fecha_ingreso date, 
    activo boolean, 
    user_name varchar 
) 
language sql 
stable 
as $$ 
select u.id_usuario, u.nombre, u.apellido, (u.nombre || ' ' || u.apellido), -- Corregido las barras simples | por ||
u.correo, u.telefono, u.id_rol, r.nombre_rol, 
u.id_sede, s.nombre_sede, u.fecha_ingreso, 
coalesce(u.activo, true), c.user_name 
from usuario u 
join rol r on r.id_rol = u.id_rol 
left join sede s on s.id_sede = u.id_sede 
left join lateral ( 
    select n.user_name 
    from user_name n 
    where n.id_usuario = u.id_usuario 
    order by n.id_user_name desc 
    limit 1 
) c on true 
where (p_id_usuario is null or u.id_usuario = p_id_usuario) 
and (p_id_rol is null or u.id_rol = p_id_rol) 
and (p_id_sede is null or u.id_sede = p_id_sede) 
and (p_incluir_inactivos or p_id_usuario is not null or coalesce(u.activo, true)) 
order by 
case lower(coalesce(p_orden, '')) when 'nombre' then lower(u.nombre) end, 
case lower(coalesce(p_orden, '')) when 'apellido' then lower(u.apellido) end, 
case lower(coalesce(p_orden, '')) when 'correo' then lower(u.correo) end, 
case lower(coalesce(p_orden, '')) when 'fecha_ingreso' then u.fecha_ingreso end, 
u.id_usuario; 
$$; 
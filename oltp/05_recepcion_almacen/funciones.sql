/* Módulo: Recepción en almacén: apertura, registro de ítems y cierre automático
   Archivo: FUNCIONES */
/* =====================================================================
   2. FASE 1 — RECEPCIÓN EN EL ALMACÉN (Zofri)
      Compra: Por llegar -> Recibido (trigger existente) -> Completado | Incompleto
      Recepción: nace 'Incompleto' y pasa a 'Completo' solo si llegó todo.
      (Recepción 'Incompleto' + compra 'Recibido' = recepción abierta;
       recepción 'Incompleto' + compra 'Incompleto' = cerrada con faltantes.)
   ===================================================================== */

-- 2.1 Abre la recepción. Devuelve el id_recepcion.
--     El trigger existente trg_actualizar_compra_recibida pone la compra en 'Recibido'.
create or replace function fn_iniciar_recepcion_compra(
    p_id_compra int,
    p_id_sede int,
    p_id_usuario int
)
returns int
language plpgsql
as $$
declare
    v_estado_compra varchar(30);
    v_id_recepcion int;
begin
    select estado_del_pedido into v_estado_compra from compra where id_compra = p_id_compra;
    if not found then
        raise exception 'La compra con ID % no existe.', p_id_compra;
    end if;
    if v_estado_compra <> 'Por llegar' then
        raise exception 'La compra no puede ser recibida porque su estado actual es "%" (debe estar en "Por llegar").', v_estado_compra;
    end if;
    if not fn_sede_es_tipo(p_id_sede, 'Almacen') then
        raise exception 'La recepción de una compra solo puede registrarse en una sede de tipo Almacén.';
    end if;
    if not exists (select 1 from usuario where id_usuario = p_id_usuario and coalesce(activo, true)) then
        raise exception 'El usuario con ID % no existe o está inactivo.', p_id_usuario;
    end if;
    if exists (select 1 from recepcion_compra where id_compra = p_id_compra) then
        raise exception 'La compra % ya cuenta con una recepción registrada.', p_id_compra;
    end if;
    insert into recepcion (id_sede, id_usuario, estado_recepcion)
    values (p_id_sede, p_id_usuario, 'Incompleto')
    returning id_recepcion into v_id_recepcion;
    insert into recepcion_compra (id_recepcion, id_compra)
    values (v_id_recepcion, p_id_compra);          -- dispara compra -> 'Recibido'
    return v_id_recepcion;
end;
$$;

-- 2.2 Registro de un ítem (unidad física). IMEI/serie si viene; si no, código autogenerado
--     [CAT]-[MAR]-P[ID]-[CORRELATIVO]. Devuelve el id_item creado.
create or replace function fn_registrar_item(
    p_id_producto int,
    p_id_sede int,
    p_id_compra int,
    p_identificador varchar default null,
    p_id_estado int default null            -- por defecto 'Disponible'
)
returns varchar
language plpgsql
as $$
declare
    v_prefijo_cat varchar(10);
    v_prefijo_mar varchar(10);
    v_ident varchar(30);
    v_id_item varchar(30);
    v_correlativo int;
begin
    select upper(left(trim(c.nombre_categoria), 3)), upper(left(trim(m.marca), 3))
    into v_prefijo_cat, v_prefijo_mar
    from producto p
    join categoria c on c.id_categoria = p.id_categoria
    join marca m on m.id_marca = p.id_marca
    where p.id_producto = p_id_producto;
    if not found then
        raise exception 'El producto con ID % no existe.', p_id_producto;
    end if;
    if not exists (select 1 from sede where id_sede = p_id_sede) then
        raise exception 'La sede con ID % no existe.', p_id_sede;
    end if;
    if not exists (select 1 from detalle_compra
                   where id_compra = p_id_compra and id_producto = p_id_producto) then
        raise exception 'El producto % no forma parte de la compra %.', p_id_producto, p_id_compra;
    end if;
    v_ident := nullif(trim(p_identificador), '');
    if v_ident is not null then
        v_id_item := v_ident;
        if exists (select 1 from item where id_item = v_id_item) then
            raise exception 'El identificador "%" ya se encuentra registrado en el sistema.', v_id_item;
        end if;
    else
        select count(*) + 1 into v_correlativo from item where id_producto = p_id_producto;
        v_id_item := v_prefijo_cat || '-' || v_prefijo_mar || '-P' || p_id_producto || '-' || lpad(v_correlativo::text, 5, '0');
        while exists (select 1 from item where id_item = v_id_item) loop
            v_correlativo := v_correlativo + 1;
            v_id_item := v_prefijo_cat || '-' || v_prefijo_mar || '-P' || p_id_producto || '-' || lpad(v_correlativo::text, 5, '0');
        end loop;
    end if;
    insert into item (id_item, id_producto, id_estado, id_sede, id_compra)
    values (v_id_item, p_id_producto, coalesce(p_id_estado, fn_id_estado_item('Disponible')), p_id_sede, p_id_compra);
    return v_id_item;
end;
$$;

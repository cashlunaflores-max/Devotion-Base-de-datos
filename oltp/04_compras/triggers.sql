/* Módulo: Compras: proveedores, agentes, pedidos, detalle, flete/honorarios y aprobación
   Archivo: TRIGGERS (función disparadora + CREATE TRIGGER) */

-- tr_validar_transicion_estado_pedido
create or replace function fn_validar_transicion_estado_pedido()
returns trigger
language plpgsql
as $$
declare
    v_estado_anterior varchar(30);
    v_estado_nuevo varchar(30);
begin
    -- Si no hubo cambio de estado, permitir la actualización de otros atributos
    if OLD.estado_del_pedido = NEW.estado_del_pedido then
        return new;
    end if;
    v_estado_anterior := OLD.estado_del_pedido;
    v_estado_nuevo    := NEW.estado_del_pedido;
    -- RN-02: Validaciones de flujo de estado según la matriz de negocio
    if v_estado_anterior = 'Abortado' then
        raise exception 'Un pedido con un estado "Abortado" no puede cambiar a ningún otro estado.';
    end if;
    if v_estado_anterior = 'Completado' then
        raise exception 'Un pedido con un estado "Completado" no puede cambiar a ningún otro estado.';
    end if;
    if v_estado_anterior = 'Incompleto' and v_estado_nuevo != 'Completado' then
        raise exception 'Un pedido con estado "Incompleto" solo puede pasar a "Completado".';
    end if;
    if v_estado_anterior = 'Pendiente' and v_estado_nuevo not in ('Por llegar', 'Abortado') then
        raise exception 'Un pedido con estado "Pendiente" solo puede pasar a "Por llegar" o "Abortado".';
    end if;
    if v_estado_anterior = 'Por llegar' and v_estado_nuevo not in ('Recibido', 'Abortado') then
        raise exception 'Un pedido con estado "Por llegar" solo puede pasar a "Recibido" o "Abortado".';
    end if;
    if v_estado_anterior = 'Recibido' and v_estado_nuevo not in ('Completado', 'Incompleto') then
        raise exception 'Un pedido con estado "Recibido" solo puede pasar a "Completado" o "Incompleto".';
    end if;
    return new;
end;
$$;

-- Eliminar el trigger si ya existe para evitar conflictos y crearlo con el prefijo tr_
drop trigger if exists tr_validar_transicion_estado_pedido on compra;

create trigger tr_validar_transicion_estado_pedido
before update on compra
for each row execute function fn_validar_transicion_estado_pedido();

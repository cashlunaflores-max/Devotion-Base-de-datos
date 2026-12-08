/* Módulo: Reclamos y su historial (máquina de estados)
   Archivo: TRIGGERS (función disparadora + CREATE TRIGGER) */

-- 2.3 RECLAMOS (nacen 'Pendiente'; el detalle lo completa una persona)
-- RN-08 / regla 4: el historial de reclamos es de solo lectura
create or replace function fn_tr_historial_reclamo_inmutable()
returns trigger
language plpgsql
as $$
begin
    raise exception 'historial_reclamo es de solo lectura: no se permite % de registros.', tg_op;
end;
$$;

drop trigger if exists tr_historial_reclamo_inmutable on historial_reclamo;

create trigger tr_historial_reclamo_inmutable
before update or delete on historial_reclamo
for each row execute function fn_tr_historial_reclamo_inmutable();

-- Máquina de estados del reclamo (aplica a UPDATE de estado_reclamo)
create or replace function fn_tr_validar_transicion_reclamo()
returns trigger
language plpgsql
as $$
begin
    if OLD.estado_reclamo = NEW.estado_reclamo then
        return NEW;
    end if;
    if OLD.estado_reclamo in ('Completado', 'Abortado', 'No Resuelto') then
        raise exception 'Un reclamo en estado "%" es terminal y no puede modificarse.', OLD.estado_reclamo;
    end if;
    if OLD.estado_reclamo = 'Pendiente' and NEW.estado_reclamo not in ('En Proceso', 'Abortado') then
        raise exception 'Desde "Pendiente" solo se puede pasar a "En Proceso" o "Abortado".';
    end if;
    if OLD.estado_reclamo = 'En Proceso' and NEW.estado_reclamo not in ('Completado', 'No Resuelto', 'Abortado') then
        raise exception 'Desde "En Proceso" solo se puede pasar a "Completado", "No Resuelto" o "Abortado".';
    end if;
    return NEW;
end;
$$;

drop trigger if exists tr_validar_transicion_reclamo on reclamo;

create trigger tr_validar_transicion_reclamo
before update of estado_reclamo on reclamo
for each row execute function fn_tr_validar_transicion_reclamo();

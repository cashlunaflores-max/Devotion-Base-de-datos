create or replace function fn_trg_validar_transicion_estado_item()
returns trigger
language plpgsql
as $$
declare
    v_ant_nombre varchar(30);
    v_nue_nombre varchar(30);
    v_ant text;
    v_nue text;
begin
    if OLD.id_estado = NEW.id_estado then
        return NEW;
    end if;
    select nombre_estado into v_ant_nombre from estado_item where id_estado = OLD.id_estado;
    select nombre_estado into v_nue_nombre from estado_item where id_estado = NEW.id_estado;
    v_ant := fn_norm(v_ant_nombre);
    v_nue := fn_norm(v_nue_nombre);
    if v_ant in ('vendido', 'baja') then
        raise exception 'Un ítem en estado "%" no puede cambiar a ningún otro estado.', v_ant_nombre;
    end if;
    if v_ant = 'disponible' and v_nue not in ('reservado', 'en transito', 'vendido', 'bloqueado', 'baja') then
        raise exception 'Un ítem "Disponible" solo puede pasar a "Reservado", "En Tránsito", "Vendido", "Bloqueado" o "Baja".';
    end if;
    if v_ant = 'reservado' and v_nue not in ('disponible', 'vendido', 'bloqueado', 'baja') then
        raise exception 'Un ítem "Reservado" solo puede pasar a "Disponible", "Vendido", "Bloqueado" o "Baja".';
    end if;
    if v_ant = 'en transito' and v_nue not in ('disponible', 'bloqueado') then
        raise exception 'Un ítem "En Tránsito" solo puede pasar a "Disponible" o "Bloqueado".';
    end if;
    if v_ant = 'bloqueado' and v_nue not in ('disponible', 'baja') then
        raise exception 'Un ítem "Bloqueado" solo puede pasar a "Disponible" o "Baja".';
    end if;
    return NEW;
end;
$$;

drop trigger if exists tr_validar_transicion_estado_item on item;

create trigger tr_validar_transicion_estado_item
before update of id_estado on item
for each row execute function fn_trg_validar_transicion_estado_item();
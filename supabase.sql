-- Turnos: tablas, reglas de privacidad y funciones.
-- Pegar completo en Supabase > SQL Editor > Run.

create extension if not exists pgcrypto;

-- Un consultorio (o negocio) por cuenta de mail.
create table if not exists consultorios (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  slug text unique not null,
  nombre text not null,
  profesional text,
  mail text,
  celular text,
  logo text,
  paleta text not null default 'formal',
  plazo_horas int not null default 24,
  hora_limite time not null default '18:00',
  duracion int not null default 30,
  pausa int not null default 10,
  anticipo_horas int not null default 2,
  meses_adelante int not null default 3,
  dias jsonb not null default '{}'::jsonb,
  excepciones jsonb not null default '{}'::jsonb,
  tipos text[] not null default array['Control','Primera consulta','Otro'],
  created_at timestamptz not null default now()
);

-- Cada turno reservado. El token es la llave privada que recibe quien reserva.
create table if not exists turnos (
  id uuid primary key default gen_random_uuid(),
  consultorio_id uuid not null references consultorios(id) on delete cascade,
  fecha date not null,
  hora time not null,
  duracion int not null,
  nombre text not null,
  apellido text not null,
  celular text not null,
  mail text,
  tipo text,
  token uuid not null default gen_random_uuid(),
  estado text not null default 'activo' check (estado in ('activo','cancelado')),
  created_at timestamptz not null default now()
);

-- Dos turnos activos no pueden caer en el mismo horario.
create unique index if not exists turnos_horario_unico
  on turnos (consultorio_id, fecha, hora) where estado = 'activo';

-- Privacidad: nadie entra directo a las tablas, solo a través de las funciones de abajo.
alter table consultorios enable row level security;
alter table turnos enable row level security;

drop policy if exists "dueño consultorio" on consultorios;
create policy "dueño consultorio" on consultorios
  for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

drop policy if exists "dueño turnos" on turnos;
create policy "dueño turnos" on turnos
  for all to authenticated
  using (consultorio_id in (select id from consultorios where owner_id = auth.uid()))
  with check (consultorio_id in (select id from consultorios where owner_id = auth.uid()));

-- ---------- Funciones auxiliares ----------

create or replace function ahora_local() returns timestamp
language sql stable as $$
  select timezone('America/Argentina/Buenos_Aires', now())
$$;

create or replace function horario_valido(c consultorios, p_fecha date, p_hora time) returns boolean
language plpgsql stable as $$
declare bloques jsonb;
begin
  if c.excepciones ? p_fecha::text then
    bloques := c.excepciones -> p_fecha::text;
  else
    bloques := coalesce(c.dias -> (extract(dow from p_fecha)::int)::text, '[]'::jsonb);
  end if;
  return exists (
    select 1 from jsonb_array_elements(bloques) b
    where p_hora >= (b->>0)::time
      and p_hora + make_interval(mins => c.duracion) <= (b->>1)::time
      and mod((extract(epoch from (p_hora - (b->>0)::time)) / 60)::int, c.duracion + c.pausa) = 0
  );
end $$;

create or replace function validar_fecha(c consultorios, p_fecha date, p_hora time) returns void
language plpgsql stable as $$
begin
  if p_fecha + p_hora < ahora_local() + make_interval(hours => c.anticipo_horas) then
    raise exception 'Ese horario ya no está disponible para reservar';
  end if;
  if p_fecha > (current_date + make_interval(months => c.meses_adelante))::date then
    raise exception 'Todavía no se puede reservar con tanta anticipación';
  end if;
  if not horario_valido(c, p_fecha, p_hora) then
    raise exception 'Horario fuera de la atención';
  end if;
end $$;

-- Hasta cuándo se puede cambiar o cancelar: vence lo que venga primero.
create or replace function limite_cambio(t turnos, c consultorios) returns timestamp
language sql immutable as $$
  select least((t.fecha + t.hora) - make_interval(hours => c.plazo_horas), (t.fecha - 1) + c.hora_limite)
$$;

-- ---------- Funciones públicas (las que llama la página) ----------

-- Datos del consultorio que se muestran a quien reserva. No incluye nada privado.
create or replace function public_config(p_slug text) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'nombre', nombre, 'profesional', profesional, 'mail', mail, 'celular', celular,
    'logo', logo, 'paleta', paleta, 'duracion', duracion, 'pausa', pausa,
    'anticipo_horas', anticipo_horas, 'meses_adelante', meses_adelante,
    'plazo_horas', plazo_horas, 'hora_limite', hora_limite,
    'dias', dias, 'excepciones', excepciones, 'tipos', tipos)
  from consultorios where slug = p_slug
$$;

-- Solo fecha y hora ocupadas: sin nombres ni datos de nadie.
create or replace function horarios_ocupados(p_slug text, p_desde date, p_hasta date)
returns table(fecha date, hora time)
language sql stable security definer set search_path = public as $$
  select t.fecha, t.hora
  from turnos t join consultorios c on c.id = t.consultorio_id
  where c.slug = p_slug and t.estado = 'activo' and t.fecha between p_desde and p_hasta
$$;

-- Reserva un turno. Devuelve el token que se usa para ver, cambiar o cancelar.
create or replace function reservar(
  p_slug text, p_nombre text, p_apellido text, p_celular text, p_mail text,
  p_tipo text, p_fecha date, p_hora time)
returns uuid
language plpgsql security definer set search_path = public as $$
declare c consultorios; v_token uuid;
begin
  select * into c from consultorios where slug = p_slug;
  if not found then raise exception 'No encontramos ese consultorio'; end if;
  if length(trim(p_nombre)) = 0 or length(trim(p_apellido)) = 0 then
    raise exception 'Completá nombre y apellido';
  end if;
  if length(regexp_replace(p_celular, '\D', '', 'g')) < 8 then
    raise exception 'Poné un celular válido';
  end if;
  if not (p_tipo = any(c.tipos)) then raise exception 'Tipo de turno inválido'; end if;
  perform validar_fecha(c, p_fecha, p_hora);

  insert into turnos (consultorio_id, fecha, hora, duracion, nombre, apellido, celular, mail, tipo)
  values (c.id, p_fecha, p_hora, c.duracion, trim(p_nombre), trim(p_apellido),
          trim(p_celular), nullif(trim(coalesce(p_mail, '')), ''), p_tipo)
  returning token into v_token;
  return v_token;
exception when unique_violation then
  raise exception 'Ese horario ya fue reservado';
end $$;

-- Datos de un turno para quien tiene el token (solo ese turno).
create or replace function turno_por_token(p_token uuid) returns json
language plpgsql stable security definer set search_path = public as $$
declare t turnos; c consultorios;
begin
  select * into t from turnos where token = p_token;
  if not found then return null; end if;
  select * into c from consultorios where id = t.consultorio_id;
  return json_build_object(
    'fecha', t.fecha, 'hora', t.hora, 'tipo', t.tipo, 'estado', t.estado,
    'slug', c.slug, 'nombre', c.nombre,
    'puede', (t.estado = 'activo' and ahora_local() < limite_cambio(t, c)),
    'limite', limite_cambio(t, c));
end $$;

create or replace function cancelar_turno(p_token uuid) returns void
language plpgsql security definer set search_path = public as $$
declare t turnos; c consultorios;
begin
  select * into t from turnos where token = p_token and estado = 'activo';
  if not found then raise exception 'No encontramos ese turno'; end if;
  select * into c from consultorios where id = t.consultorio_id;
  if ahora_local() >= limite_cambio(t, c) then
    raise exception 'Ya no se puede cancelar online. Comunicate con nosotros.';
  end if;
  update turnos set estado = 'cancelado' where id = t.id;
end $$;

create or replace function reprogramar_turno(p_token uuid, p_fecha date, p_hora time) returns void
language plpgsql security definer set search_path = public as $$
declare t turnos; c consultorios;
begin
  select * into t from turnos where token = p_token and estado = 'activo';
  if not found then raise exception 'No encontramos ese turno'; end if;
  select * into c from consultorios where id = t.consultorio_id;
  if ahora_local() >= limite_cambio(t, c) then
    raise exception 'Ya no se puede cambiar online. Comunicate con nosotros.';
  end if;
  perform validar_fecha(c, p_fecha, p_hora);
  update turnos set fecha = p_fecha, hora = p_hora where id = t.id;
exception when unique_violation then
  raise exception 'Ese horario ya fue reservado';
end $$;

grant execute on function public_config(text) to anon, authenticated;
grant execute on function horarios_ocupados(text, date, date) to anon, authenticated;
grant execute on function reservar(text, text, text, text, text, text, date, time) to anon, authenticated;
grant execute on function turno_por_token(uuid) to anon, authenticated;
grant execute on function cancelar_turno(uuid) to anon, authenticated;
grant execute on function reprogramar_turno(uuid, date, time) to anon, authenticated;

-- ECOEMS 2027 · Esquema inicial para Supabase (PostgreSQL)
-- Ejecutar en Supabase SQL Editor sobre un proyecto nuevo.
create extension if not exists pgcrypto;

create type public.app_role as enum ('student','teacher','coordinator','admin');
create type public.question_status as enum ('draft','pending','approved','rejected','published');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  role public.app_role not null default 'student',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.subjects (
  id text primary key,
  name text not null unique,
  display_order smallint not null unique
);

insert into public.subjects (id,name,display_order) values
 ('habilidad-verbal','Habilidad verbal',1),
 ('habilidad-matematica','Habilidad matemática',2),
 ('biologia','Ciencias I · Biología',3),
 ('formacion-civica','Formación cívica y ética',4),
 ('espanol','Español',5),
 ('fisica','Ciencias II · Física',6),
 ('geografia','Geografía',7),
 ('historia','Historia',8),
 ('matematicas','Matemáticas',9),
 ('quimica','Ciencias III · Química',10)
on conflict (id) do nothing;

create table public.coordinator_subjects (
  coordinator_id uuid not null references public.profiles(id) on delete cascade,
  subject_id text not null references public.subjects(id) on delete cascade,
  assigned_at timestamptz not null default now(),
  primary key (coordinator_id, subject_id)
);

create table public.questions (
  id uuid primary key default gen_random_uuid(),
  subject_id text not null references public.subjects(id),
  unit text not null,
  topic text not null,
  subtopic text,
  difficulty text not null check (difficulty in ('basic','intermediate','advanced')),
  statement text not null,
  options jsonb not null check (jsonb_typeof(options) = 'array' and jsonb_array_length(options) = 4),
  correct_option smallint not null check (correct_option between 0 and 3),
  explanation text not null,
  source_reference text,
  status public.question_status not null default 'draft',
  created_by uuid not null references public.profiles(id),
  reviewed_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  published_by uuid references public.profiles(id),
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.review_events (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.questions(id) on delete cascade,
  actor_id uuid not null references public.profiles(id),
  previous_status public.question_status,
  new_status public.question_status not null,
  comment text,
  created_at timestamptz not null default now()
);

create table public.attempts (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  mode text not null check (mode in ('practice','mock_exam')),
  subject_id text references public.subjects(id),
  started_at timestamptz not null default now(),
  completed_at timestamptz,
  score numeric(5,2),
  total_questions integer not null default 0 check (total_questions >= 0)
);

create table public.attempt_answers (
  id uuid primary key default gen_random_uuid(),
  attempt_id uuid not null references public.attempts(id) on delete cascade,
  question_id uuid not null references public.questions(id),
  selected_option smallint check (selected_option between 0 and 3),
  is_correct boolean,
  answered_at timestamptz not null default now(),
  unique (attempt_id, question_id)
);

create index questions_subject_status_idx on public.questions(subject_id,status);
create index questions_created_by_idx on public.questions(created_by);
create index attempts_student_started_idx on public.attempts(student_id,started_at desc);
create index review_events_question_idx on public.review_events(question_id,created_at desc);

-- Funciones auxiliares SECURITY DEFINER para evitar recursión en políticas RLS.
create or replace function public.current_app_role()
returns public.app_role language sql stable security definer set search_path = public
as $$ select role from public.profiles where id = auth.uid() $$;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public
as $$ select coalesce((select role = 'admin' from public.profiles where id = auth.uid()), false) $$;

create or replace function public.is_coordinator_for(p_subject_id text)
returns boolean language sql stable security definer set search_path = public
as $$ select exists (select 1 from public.coordinator_subjects where coordinator_id = auth.uid() and subject_id = p_subject_id) $$;

-- Crear perfil automáticamente como estudiante al registrarse con Supabase Auth.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, role)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name'), 'student');
  return new;
end;
$$;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- Evita que un usuario se eleve permisos editando su propio perfil.
create or replace function public.protect_profile_role()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  if new.role is distinct from old.role and not public.is_admin() then
    raise exception 'Solo el administrador puede cambiar roles.';
  end if;
  return new;
end;
$$;
create trigger protect_profile_role_before_update
  before update on public.profiles
  for each row execute procedure public.protect_profile_role();

create or replace function public.touch_updated_at()
returns trigger language plpgsql
as $$ begin new.updated_at = now(); return new; end; $$;
create trigger profiles_touch_updated_at before update on public.profiles for each row execute procedure public.touch_updated_at();
create trigger questions_touch_updated_at before update on public.questions for each row execute procedure public.touch_updated_at();

-- Registro de auditoría de cambios de estado en preguntas.
create or replace function public.log_question_status_change()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  if new.status is distinct from old.status then
    insert into public.review_events(question_id,actor_id,previous_status,new_status)
    values (new.id, auth.uid(), old.status, new.status);
    if new.status in ('approved','rejected') then
      new.reviewed_by = auth.uid(); new.reviewed_at = now();
    end if;
    if new.status = 'published' then
      new.published_by = auth.uid(); new.published_at = now();
    end if;
  end if;
  return new;
end;
$$;
create trigger questions_status_audit before update on public.questions for each row execute procedure public.log_question_status_change();

alter table public.profiles enable row level security;
alter table public.subjects enable row level security;
alter table public.coordinator_subjects enable row level security;
alter table public.questions enable row level security;
alter table public.review_events enable row level security;
alter table public.attempts enable row level security;
alter table public.attempt_answers enable row level security;

create policy "profiles_read_self_or_admin" on public.profiles for select to authenticated
using (id = auth.uid() or public.is_admin());
create policy "profiles_update_self_or_admin" on public.profiles for update to authenticated
using (id = auth.uid() or public.is_admin()) with check (id = auth.uid() or public.is_admin());

create policy "subjects_read_all" on public.subjects for select to anon, authenticated using (true);
create policy "coordinator_assignments_read_self_or_admin" on public.coordinator_subjects for select to authenticated
using (coordinator_id = auth.uid() or public.is_admin());
create policy "coordinator_assignments_admin_manage" on public.coordinator_subjects for all to authenticated
using (public.is_admin()) with check (public.is_admin());

create policy "questions_read_published_or_own_or_assigned" on public.questions for select to anon, authenticated
using (status = 'published' or created_by = auth.uid() or public.is_coordinator_for(subject_id) or public.is_admin());
create policy "teachers_create_questions" on public.questions for insert to authenticated
with check (created_by = auth.uid() and public.current_app_role() = 'teacher' and status in ('draft','pending'));
create policy "teachers_edit_own_unreviewed_questions" on public.questions for update to authenticated
using (created_by = auth.uid() and public.current_app_role() = 'teacher' and status in ('draft','rejected'))
with check (created_by = auth.uid() and public.current_app_role() = 'teacher' and status in ('draft','pending'));
create policy "coordinators_review_assigned_subject_questions" on public.questions for update to authenticated
using (public.is_coordinator_for(subject_id) and status in ('pending','approved'))
with check (public.is_coordinator_for(subject_id) and status in ('approved','rejected','published'));
create policy "admins_manage_all_questions" on public.questions for all to authenticated
using (public.is_admin()) with check (public.is_admin());

create policy "review_events_read_related" on public.review_events for select to authenticated
using (public.is_admin() or actor_id = auth.uid() or exists (
  select 1 from public.questions q where q.id = question_id and (q.created_by = auth.uid() or public.is_coordinator_for(q.subject_id))
));

create policy "students_read_own_attempts" on public.attempts for select to authenticated using (student_id = auth.uid() or public.is_admin());
create policy "students_create_own_attempts" on public.attempts for insert to authenticated with check (student_id = auth.uid() and public.current_app_role() = 'student');
create policy "students_update_own_attempts" on public.attempts for update to authenticated using (student_id = auth.uid()) with check (student_id = auth.uid());
create policy "answers_read_own_attempts" on public.attempt_answers for select to authenticated
using (exists (select 1 from public.attempts a where a.id = attempt_id and (a.student_id = auth.uid() or public.is_admin())));
create policy "answers_write_own_attempts" on public.attempt_answers for insert to authenticated
with check (exists (select 1 from public.attempts a where a.id = attempt_id and a.student_id = auth.uid()));
create policy "answers_update_own_attempts" on public.attempt_answers for update to authenticated
using (exists (select 1 from public.attempts a where a.id = attempt_id and a.student_id = auth.uid()))
with check (exists (select 1 from public.attempts a where a.id = attempt_id and a.student_id = auth.uid()));

-- Nota de seguridad: no expongas la clave service_role en el navegador.
-- El administrador inicial debe asignarse desde un entorno seguro, por ejemplo:
-- update public.profiles set role = 'admin' where id = '<UUID del usuario administrador>';

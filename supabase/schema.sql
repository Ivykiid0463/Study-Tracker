create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null default '',
  grade smallint check (grade between 10 and 12),
  province text,
  maths_language text not null default 'en'
    check (maths_language in ('en', 'af', 'both')),
  student_number text,
  role text not null default 'learner'
    check (role in ('learner', 'teacher', 'tutor', 'school_admin')),
  updated_at timestamptz not null default now()
);

alter table public.profiles add column if not exists role text not null default 'learner';
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('learner', 'teacher', 'tutor', 'school_admin'));
alter table public.profiles enable row level security;
revoke all on table public.profiles from anon, authenticated;
grant select on table public.profiles to authenticated;
grant update (full_name, grade, province, maths_language, student_number)
  on table public.profiles to authenticated;

drop policy if exists "Learners can read their own profile" on public.profiles;
create policy "Learners can read their own profile"
  on public.profiles for select to authenticated
  using (auth.uid() = id);
drop policy if exists "Learners can update their own profile" on public.profiles;
create policy "Learners can update their own profile"
  on public.profiles for update to authenticated
  using (auth.uid() = id) with check (auth.uid() = id);

create table if not exists public.schools (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.school_memberships (
  school_id uuid not null references public.schools (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  member_role text not null check (member_role in ('learner', 'teacher', 'school_admin')),
  status text not null default 'pending' check (status in ('pending', 'active', 'suspended')),
  created_at timestamptz not null default now(),
  primary key (school_id, user_id)
);

create table if not exists public.school_classes (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools (id) on delete cascade,
  class_name text not null,
  grade smallint not null check (grade between 10 and 12),
  created_at timestamptz not null default now(),
  unique (school_id, class_name, grade)
);

create table if not exists public.class_memberships (
  class_id uuid not null references public.school_classes (id) on delete cascade,
  learner_id uuid not null references public.profiles (id) on delete cascade,
  member_role text not null default 'learner' check (member_role in ('learner', 'prefect')),
  prefect_subject text,
  status text not null default 'pending' check (status in ('pending', 'active', 'suspended')),
  created_at timestamptz not null default now(),
  primary key (class_id, learner_id)
);
alter table public.class_memberships add column if not exists prefect_subject text;

create table if not exists public.teacher_assignments (
  class_id uuid not null references public.school_classes (id) on delete cascade,
  teacher_id uuid not null references public.profiles (id) on delete cascade,
  subject text not null,
  created_at timestamptz not null default now(),
  primary key (class_id, teacher_id, subject)
);

create table if not exists public.staff_applications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  requested_role text not null check (requested_role = 'teacher'),
  school_name text not null,
  requested_subjects text[] not null default '{}',
  requested_grades smallint[] not null default '{}',
  requested_classes text[] not null default '{}',
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  reviewed_by uuid references public.profiles (id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.school_join_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  school_name text not null,
  class_name text,
  grade smallint not null check (grade between 10 and 12),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  reviewed_by uuid references public.profiles (id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.tutor_connections (
  id uuid primary key default gen_random_uuid(),
  tutor_id uuid not null references public.profiles (id) on delete cascade,
  learner_id uuid not null references public.profiles (id) on delete cascade,
  requested_by uuid not null references public.profiles (id),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'revoked')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (tutor_id <> learner_id),
  unique (tutor_id, learner_id)
);

create table if not exists public.learner_questions (
  user_id uuid not null references public.profiles (id) on delete cascade,
  client_id text not null,
  grade smallint check (grade between 10 and 12),
  subject text not null,
  topic text not null default 'Other',
  question_text text not null,
  question_number text,
  source_name text,
  source_path text,
  answer text,
  working text,
  expected_answer text,
  memo_text text,
  explanation_notes text,
  help_videos jsonb not null default '[]'::jsonb,
  is_correct boolean,
  solved boolean not null default false,
  mistake boolean not null default false,
  troublesome boolean not null default false,
  attempts integer not null default 0 check (attempts >= 0),
  time_spent_ms bigint not null default 0 check (time_spent_ms >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, client_id)
);
create index if not exists learner_questions_subject_idx
  on public.learner_questions (subject, topic, user_id);

create table if not exists public.subject_posts (
  id uuid primary key default gen_random_uuid(),
  class_id uuid not null references public.school_classes (id) on delete cascade,
  subject text not null,
  author_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 5 and 2400),
  moderation_status text not null default 'pending'
    check (moderation_status in ('pending', 'approved', 'rejected', 'removed')),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists subject_posts_feed_idx
  on public.subject_posts (class_id, subject, moderation_status, created_at desc);

create table if not exists public.subject_post_reports (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.subject_posts (id) on delete cascade,
  reporter_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  reason text not null check (reason in ('bullying', 'mockery', 'unrelated', 'personal_information', 'other')),
  details text,
  status text not null default 'open' check (status in ('open', 'reviewed', 'dismissed')),
  created_at timestamptz not null default now()
);

create or replace function public.update_updated_at()
returns trigger language plpgsql set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists set_profile_updated_at on public.profiles;
create trigger set_profile_updated_at before update on public.profiles
  for each row execute procedure public.update_updated_at();
drop trigger if exists set_tutor_connection_updated_at on public.tutor_connections;
create trigger set_tutor_connection_updated_at before update on public.tutor_connections
  for each row execute procedure public.update_updated_at();
drop trigger if exists set_learner_question_updated_at on public.learner_questions;
create trigger set_learner_question_updated_at before update on public.learner_questions
  for each row execute procedure public.update_updated_at();
drop trigger if exists set_subject_post_updated_at on public.subject_posts;
create trigger set_subject_post_updated_at before update on public.subject_posts
  for each row execute procedure public.update_updated_at();

create or replace function public.is_school_admin(p_school_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.school_memberships sm
    where sm.school_id = p_school_id and sm.user_id = auth.uid()
      and sm.member_role = 'school_admin' and sm.status = 'active'
  );
$$;

create or replace function public.can_teach_class(p_class_id uuid, p_subject text default null)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.teacher_assignments ta
    join public.school_classes sc on sc.id = ta.class_id
    join public.school_memberships sm on sm.school_id = sc.school_id
      and sm.user_id = ta.teacher_id and sm.member_role = 'teacher' and sm.status = 'active'
    where ta.class_id = p_class_id and ta.teacher_id = auth.uid()
      and (p_subject is null or ta.subject = p_subject)
  );
$$;

create or replace function public.can_moderate_class(p_class_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.school_classes sc
    where sc.id = p_class_id and public.is_school_admin(sc.school_id)
  ) or exists (
    select 1 from public.teacher_assignments ta
    join public.school_classes sc on sc.id = ta.class_id
    join public.school_memberships sm on sm.school_id = sc.school_id
      and sm.user_id = ta.teacher_id and sm.member_role = 'teacher' and sm.status = 'active'
    where ta.class_id = p_class_id and ta.teacher_id = auth.uid()
  ) or exists (
    select 1 from public.class_memberships cm
    join public.school_classes sc on sc.id = cm.class_id
    join public.school_memberships sm on sm.school_id = sc.school_id
      and sm.user_id = cm.learner_id and sm.member_role = 'learner' and sm.status = 'active'
    where cm.class_id = p_class_id and cm.learner_id = auth.uid()
      and cm.member_role = 'prefect' and cm.status = 'active'
  );
$$;

create or replace function public.can_moderate_subject(p_class_id uuid, p_subject text)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.school_classes sc
    where sc.id = p_class_id and public.is_school_admin(sc.school_id)
  ) or exists (
    select 1 from public.teacher_assignments ta
    join public.school_classes sc on sc.id = ta.class_id
    join public.school_memberships sm on sm.school_id = sc.school_id
      and sm.user_id = ta.teacher_id and sm.member_role = 'teacher' and sm.status = 'active'
    where ta.class_id = p_class_id and ta.teacher_id = auth.uid()
      and ta.subject = p_subject
  ) or exists (
    select 1 from public.class_memberships cm
    join public.school_classes sc on sc.id = cm.class_id
    join public.school_memberships sm on sm.school_id = sc.school_id
      and sm.user_id = cm.learner_id and sm.member_role = 'learner' and sm.status = 'active'
    where cm.class_id = p_class_id and cm.learner_id = auth.uid()
      and cm.member_role = 'prefect' and cm.prefect_subject = p_subject
      and cm.status = 'active'
  );
$$;

create or replace function public.can_view_learner_questions(p_learner_id uuid, p_subject text)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.class_memberships cm
    join public.school_classes sc on sc.id = cm.class_id
    join public.school_memberships learner_school
      on learner_school.school_id = sc.school_id
      and learner_school.user_id = cm.learner_id
      and learner_school.member_role = 'learner'
      and learner_school.status = 'active'
    join public.teacher_assignments ta on ta.class_id = cm.class_id
      and ta.teacher_id = auth.uid() and ta.subject = p_subject
    join public.school_memberships teacher_school on teacher_school.school_id = sc.school_id
      and teacher_school.user_id = ta.teacher_id
      and teacher_school.member_role = 'teacher' and teacher_school.status = 'active'
    where cm.learner_id = p_learner_id and cm.status = 'active'
  ) or exists (
    select 1 from public.tutor_connections tc
    join public.profiles tutor on tutor.id = tc.tutor_id and tutor.role = 'tutor'
    where tc.tutor_id = auth.uid() and tc.learner_id = p_learner_id
      and tc.status = 'approved'
  );
$$;

create or replace function public.approve_teacher_application(
  p_application_id uuid,
  p_school_id uuid
)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  application public.staff_applications%rowtype;
  assignment_count integer;
begin
  if not public.is_school_admin(p_school_id) then
    raise exception 'Only an approved school administrator can approve teachers.';
  end if;
  select * into application from public.staff_applications
    where id = p_application_id and status = 'pending' for update;
  if not found or lower(trim(application.school_name)) <>
      (select lower(trim(name)) from public.schools where id = p_school_id) then
    raise exception 'The pending teacher application does not match this school.';
  end if;
  update public.profiles set role = 'teacher' where id = application.user_id;
  insert into public.school_memberships (school_id, user_id, member_role, status)
    values (p_school_id, application.user_id, 'teacher', 'active')
    on conflict (school_id, user_id) do update set member_role = 'teacher', status = 'active';
  insert into public.teacher_assignments (class_id, teacher_id, subject)
    select distinct sc.id, application.user_id, requested.subject
    from public.school_classes sc
    cross join unnest(application.requested_subjects) as requested(subject)
    where sc.school_id = p_school_id
      and sc.class_name = any(application.requested_classes)
      and sc.grade = any(application.requested_grades)
    on conflict do nothing;
  get diagnostics assignment_count = row_count;
  if assignment_count = 0 then
    raise exception 'No school classes match the teacher application. Create or correct the class records before approval.';
  end if;
  update public.staff_applications set status = 'approved',
    reviewed_by = auth.uid(), reviewed_at = now()
    where id = p_application_id;
end;
$$;

create or replace function public.approve_school_join_request(
  p_request_id uuid,
  p_class_id uuid
)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  join_request public.school_join_requests%rowtype;
  target_class public.school_classes%rowtype;
begin
  select * into join_request from public.school_join_requests
    where id = p_request_id and status = 'pending' for update;
  if not found then raise exception 'School join request is no longer pending.'; end if;
  select sc.* into target_class
    from public.school_classes sc
    join public.schools s on s.id = sc.school_id
    where sc.id = p_class_id and sc.grade = join_request.grade
      and lower(trim(sc.class_name)) = lower(trim(coalesce(join_request.class_name, sc.class_name)))
      and lower(trim(s.name)) = lower(trim(join_request.school_name));
  if not found or not public.is_school_admin(target_class.school_id) then
    raise exception 'This request does not match a class at a school you administer.';
  end if;
  insert into public.school_memberships (school_id, user_id, member_role, status)
    values (target_class.school_id, join_request.user_id, 'learner', 'active')
    on conflict (school_id, user_id) do update set member_role = 'learner', status = 'active';
  insert into public.class_memberships (class_id, learner_id, status)
    values (target_class.id, join_request.user_id, 'active')
    on conflict (class_id, learner_id) do update set status = 'active';
  update public.school_join_requests set status = 'approved',
    reviewed_by = auth.uid(), reviewed_at = now() where id = p_request_id;
end;
$$;

create or replace function public.respond_to_tutor_link(p_link_id uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = ''
as $$
declare requester_role text;
begin
  select role into requester_role from public.profiles where id = auth.uid();
  if requester_role not in ('learner', 'tutor') then
    raise exception 'Only learners and tutors can respond to tutor link requests.';
  end if;
  if p_accept and requester_role = 'tutor' then
    raise exception 'Learners must approve tutor access.';
  end if;
  update public.tutor_connections
    set status = case when p_accept then 'approved' else 'rejected' end,
        updated_at = now()
    where id = p_link_id and status = 'pending'
      and auth.uid() in (tutor_id, learner_id)
      and requested_by <> auth.uid();
  if not found then raise exception 'No pending tutor link request is awaiting your response.'; end if;
end;
$$;

create or replace function public.request_tutor_link_by_email(p_email text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  requester_role text;
  target_id uuid;
  target_role text;
  resolved_tutor_id uuid;
  resolved_learner_id uuid;
begin
  select role into requester_role from public.profiles where id = auth.uid();
  select u.id, p.role into target_id, target_role
    from auth.users u join public.profiles p on p.id = u.id
    where lower(u.email) = lower(trim(p_email))
    limit 1;
  if requester_role in ('learner', 'tutor')
    and target_role in ('learner', 'tutor')
    and requester_role <> target_role
    and target_id <> auth.uid() then
    resolved_tutor_id := case when requester_role = 'tutor' then auth.uid() else target_id end;
    resolved_learner_id := case when requester_role = 'learner' then auth.uid() else target_id end;
    insert into public.tutor_connections (tutor_id, learner_id, requested_by)
      values (resolved_tutor_id, resolved_learner_id, auth.uid())
      on conflict (tutor_id, learner_id) do update
        set requested_by = excluded.requested_by, status = 'pending', updated_at = now()
        where public.tutor_connections.status in ('rejected', 'revoked');
  end if;
end;
$$;

create or replace function public.my_tutor_connections()
returns table (
  id uuid,
  other_user_id uuid,
  other_name text,
  other_role text,
  requested_by uuid,
  status text
)
language sql stable security definer set search_path = ''
as $$
  select tc.id,
    case when tc.tutor_id = auth.uid() then tc.learner_id else tc.tutor_id end,
    p.full_name, p.role, tc.requested_by, tc.status
  from public.tutor_connections tc
  join public.profiles p on p.id =
    case when tc.tutor_id = auth.uid() then tc.learner_id else tc.tutor_id end
  where auth.uid() in (tc.tutor_id, tc.learner_id)
  order by tc.created_at desc;
$$;

create or replace function public.school_progress_summary(p_school_id uuid)
returns table (
  learner_id uuid,
  learner_name text,
  grade smallint,
  subject text,
  total_questions bigint,
  practised_questions bigint,
  progress_percent numeric,
  marked_questions bigint,
  correct_questions bigint,
  accuracy_percent numeric,
  flagged_questions bigint,
  troublesome_questions bigint
)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.school_memberships sm
    where sm.school_id = p_school_id and sm.user_id = auth.uid()
      and sm.member_role = 'teacher' and sm.status = 'active'
  ) and not public.is_school_admin(p_school_id) then
    raise exception 'You are not an approved educator at this school.';
  end if;
  return query
    select p.id, p.full_name, p.grade, q.subject,
      count(q.client_id),
      count(q.client_id) filter (where q.solved),
      round(100.0 * count(q.client_id) filter (where q.solved) / nullif(count(q.client_id), 0), 1),
      count(q.client_id) filter (where q.is_correct is not null),
      count(q.client_id) filter (where q.is_correct is true),
      round(100.0 * (count(q.client_id) filter (where q.is_correct is true)) /
        nullif(count(q.client_id) filter (where q.is_correct is not null), 0), 1),
      count(q.client_id) filter (where q.mistake or q.is_correct is false),
      count(q.client_id) filter (where q.troublesome)
    from public.profiles p
    join public.school_memberships learner_school
      on learner_school.user_id = p.id and learner_school.school_id = p_school_id
      and learner_school.member_role = 'learner' and learner_school.status = 'active'
    left join public.learner_questions q on q.user_id = p.id
    group by p.id, p.full_name, p.grade, q.subject;
end;
$$;

create or replace function public.tutor_learner_records(p_learner_id uuid)
returns table (
  learner_name text,
  client_id text,
  grade smallint,
  subject text,
  topic text,
  question_text text,
  answer text,
  working text,
  expected_answer text,
  memo_text text,
  is_correct boolean,
  mistake boolean,
  troublesome boolean,
  updated_at timestamptz
)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.tutor_connections tc
    join public.profiles tutor on tutor.id = tc.tutor_id and tutor.role = 'tutor'
    where tc.tutor_id = auth.uid() and tc.learner_id = p_learner_id
      and tc.status = 'approved'
  ) then raise exception 'An approved learner link is required.'; end if;
  return query
    select p.full_name, q.client_id, q.grade, q.subject, q.topic, q.question_text,
      q.answer, q.working, q.expected_answer, q.memo_text, q.is_correct,
      q.mistake, q.troublesome, q.updated_at
    from public.profiles p
    join public.learner_questions q on q.user_id = p.id
    where p.id = p_learner_id
    order by q.subject, q.topic, q.updated_at desc;
end;
$$;

create or replace function public.can_view_subject_post(p_post_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.subject_posts sp
    where sp.id = p_post_id and (
      sp.author_id = auth.uid()
      or public.can_moderate_subject(sp.class_id, sp.subject)
      or (sp.moderation_status = 'approved' and sp.deleted_at is null and exists (
        select 1 from public.class_memberships cm
        join public.school_classes sc on sc.id = cm.class_id
        join public.school_memberships sm on sm.school_id = sc.school_id
          and sm.user_id = cm.learner_id and sm.member_role = 'learner' and sm.status = 'active'
        where cm.class_id = sp.class_id and cm.learner_id = auth.uid() and cm.status = 'active'
      ))
    )
  );
$$;

create or replace function public.get_subject_post_author(p_post_id uuid)
returns text language plpgsql stable security definer set search_path = ''
as $$
declare author_name text;
begin
  if not exists (
    select 1 from public.subject_posts sp
    where sp.id = p_post_id and public.can_moderate_subject(sp.class_id, sp.subject)
  ) then raise exception 'Only an assigned moderator can view post authors.'; end if;
  select p.full_name into author_name
    from public.subject_posts sp join public.profiles p on p.id = sp.author_id
    where sp.id = p_post_id;
  return author_name;
end;
$$;

create or replace function public.moderate_subject_post(p_post_id uuid, p_action text)
returns void language plpgsql security definer set search_path = ''
as $$
declare target_class uuid;
begin
  if p_action not in ('approve', 'reject', 'remove') then
    raise exception 'Unsupported moderation action.';
  end if;
  select class_id into target_class from public.subject_posts where id = p_post_id;
  if not found or not exists (
    select 1 from public.subject_posts sp
    where sp.id = p_post_id and public.can_moderate_subject(sp.class_id, sp.subject)
  ) then
    raise exception 'You are not a moderator for this class.';
  end if;
  update public.subject_posts set moderation_status =
  case p_action when 'approve' then 'approved' when 'reject' then 'rejected' else 'removed' end,
  deleted_at = case when p_action = 'remove' then now() else null end
    where id = p_post_id;
end;
$$;

create or replace function public.delete_own_subject_post(p_post_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  update public.subject_posts set moderation_status = 'removed', deleted_at = now()
    where id = p_post_id and author_id = auth.uid();
  if not found then raise exception 'Post not found or it is not yours.'; end if;
end;
$$;

create or replace function public.create_profile_for_new_user()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  requested_role text;
  school_name text;
  class_name text;
  user_grade smallint;
  requested_subjects text[];
  requested_grades smallint[];
  requested_classes text[];
begin
  requested_role := coalesce(new.raw_user_meta_data ->> 'requested_role', 'learner');
  if requested_role not in ('learner', 'teacher', 'tutor') then requested_role := 'learner'; end if;
  if new.raw_user_meta_data ->> 'grade' ~ '^(10|11|12)$' then
    user_grade := (new.raw_user_meta_data ->> 'grade')::smallint;
  else
    user_grade := null;
  end if;
  school_name := nullif(trim(new.raw_user_meta_data ->> 'school_name'), '');
  class_name := nullif(trim(new.raw_user_meta_data ->> 'class_name'), '');
  if jsonb_typeof(new.raw_user_meta_data -> 'subjects') = 'array' then
    select coalesce(array_agg(value), '{}') into requested_subjects
      from jsonb_array_elements_text(new.raw_user_meta_data -> 'subjects') as entries(value);
  else requested_subjects := '{}'; end if;
  if jsonb_typeof(new.raw_user_meta_data -> 'grades') = 'array' then
    select coalesce(array_agg(value::smallint), '{}') into requested_grades
      from jsonb_array_elements_text(new.raw_user_meta_data -> 'grades') as entries(value)
      where value ~ '^(10|11|12)$';
  else requested_grades := '{}'; end if;
  if jsonb_typeof(new.raw_user_meta_data -> 'classes') = 'array' then
    select coalesce(array_agg(value), '{}') into requested_classes
      from jsonb_array_elements_text(new.raw_user_meta_data -> 'classes') as entries(value);
  else requested_classes := '{}'; end if;
  if requested_role = 'teacher' and (
    school_name is null or cardinality(requested_subjects) = 0
    or cardinality(requested_grades) = 0 or cardinality(requested_classes) = 0
  ) then
    raise exception 'Teacher applications require a school, subjects, grades, and classes.';
  end if;
  insert into public.profiles (id, full_name, grade, province, maths_language, student_number, role)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    user_grade,
    nullif(new.raw_user_meta_data ->> 'province', ''),
    coalesce(nullif(new.raw_user_meta_data ->> 'maths_language', ''), 'en'),
    nullif(new.raw_user_meta_data ->> 'student_number', ''),
    case when requested_role = 'tutor' then 'tutor' else 'learner' end
  );
  if requested_role = 'teacher' then
    insert into public.staff_applications (
      user_id, requested_role, school_name, requested_subjects, requested_grades, requested_classes
    ) values (
      new.id, 'teacher', school_name, requested_subjects, requested_grades, requested_classes
    );
  elsif requested_role = 'learner' and school_name is not null and user_grade is not null then
    insert into public.school_join_requests (user_id, school_name, class_name, grade)
      values (new.id, school_name, class_name, user_grade);
  end if;
  return new;
end;
$$;

drop trigger if exists create_profile_after_signup on auth.users;
create trigger create_profile_after_signup after insert on auth.users
  for each row execute procedure public.create_profile_for_new_user();

alter table public.schools enable row level security;
alter table public.school_memberships enable row level security;
alter table public.school_classes enable row level security;
alter table public.class_memberships enable row level security;
alter table public.teacher_assignments enable row level security;
alter table public.staff_applications enable row level security;
alter table public.school_join_requests enable row level security;
alter table public.tutor_connections enable row level security;
alter table public.learner_questions enable row level security;
alter table public.subject_posts enable row level security;
alter table public.subject_post_reports enable row level security;

drop policy if exists "Members can view their school" on public.schools;
create policy "Members can view their school" on public.schools
  for select to authenticated using (
    exists (select 1 from public.school_memberships sm
      where sm.school_id = id and sm.user_id = auth.uid() and sm.status = 'active')
  );
drop policy if exists "Members and administrators can view memberships" on public.school_memberships;
create policy "Members and administrators can view memberships" on public.school_memberships
  for select to authenticated using (
    user_id = auth.uid() or public.is_school_admin(school_id)
  );
drop policy if exists "Class members can view their classes" on public.school_classes;
create policy "Class members can view their classes" on public.school_classes
  for select to authenticated using (
    exists (select 1 from public.class_memberships cm
      where cm.class_id = id and cm.learner_id = auth.uid() and cm.status = 'active')
    or public.is_school_admin(school_id)
    or public.can_teach_class(id)
  );
drop policy if exists "Learners and assigned staff can view class memberships" on public.class_memberships;
create policy "Learners and assigned staff can view class memberships" on public.class_memberships
  for select to authenticated using (
    learner_id = auth.uid() or public.can_teach_class(class_id)
    or public.can_moderate_class(class_id)
  );
drop policy if exists "Teachers and school administrators can view assignments" on public.teacher_assignments;
create policy "Teachers and school administrators can view assignments" on public.teacher_assignments
  for select to authenticated using (
    teacher_id = auth.uid()
    or exists (select 1 from public.school_classes sc
      where sc.id = class_id and public.is_school_admin(sc.school_id))
  );
drop policy if exists "Applicants and school administrators can view staff applications" on public.staff_applications;
create policy "Applicants and school administrators can view staff applications" on public.staff_applications
  for select to authenticated using (
    user_id = auth.uid()
    or exists (select 1 from public.schools s
      where lower(trim(s.name)) = lower(trim(school_name)) and public.is_school_admin(s.id))
  );
drop policy if exists "Learners and administrators can view school join requests" on public.school_join_requests;
create policy "Learners and administrators can view school join requests" on public.school_join_requests
  for select to authenticated using (
    user_id = auth.uid()
    or exists (select 1 from public.schools s
      where lower(trim(s.name)) = lower(trim(school_name)) and public.is_school_admin(s.id))
  );
drop policy if exists "Participants can view tutor link requests" on public.tutor_connections;
create policy "Participants can view tutor link requests" on public.tutor_connections
  for select to authenticated using (tutor_id = auth.uid() or learner_id = auth.uid());
drop policy if exists "Users can request a tutor link" on public.tutor_connections;
create policy "Users can request a tutor link" on public.tutor_connections
  for insert to authenticated with check (
    requested_by = auth.uid()
    and (requested_by = tutor_id or requested_by = learner_id)
    and exists (select 1 from public.profiles p where p.id = tutor_id and p.role = 'tutor')
  );

drop policy if exists "Learners can access their questions and assigned staff can help" on public.learner_questions;
create policy "Learners can access their questions and assigned staff can help"
  on public.learner_questions for select to authenticated
  using (user_id = auth.uid() or public.can_view_learner_questions(user_id, subject));
drop policy if exists "Learners can add their own questions" on public.learner_questions;
create policy "Learners can add their own questions" on public.learner_questions
  for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "Learners can update their own questions" on public.learner_questions;
create policy "Learners can update their own questions" on public.learner_questions
  for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "Learners can remove their own questions" on public.learner_questions;
create policy "Learners can remove their own questions" on public.learner_questions
  for delete to authenticated using (user_id = auth.uid());

drop policy if exists "Post authors moderators and classmates can read posts" on public.subject_posts;
create policy "Post authors moderators and classmates can read posts" on public.subject_posts
  for select to authenticated using (
    author_id = auth.uid()
    or public.can_moderate_subject(class_id, subject)
    or (moderation_status = 'approved' and exists (
      select 1 from public.class_memberships cm
      join public.school_classes sc on sc.id = cm.class_id
      join public.school_memberships sm on sm.school_id = sc.school_id
        and sm.user_id = cm.learner_id and sm.member_role = 'learner' and sm.status = 'active'
      where cm.class_id = subject_posts.class_id and cm.learner_id = auth.uid() and cm.status = 'active'
    ))
  );
drop policy if exists "Class members can submit posts for review" on public.subject_posts;
create policy "Class members can submit posts for review" on public.subject_posts
  for insert to authenticated with check (
    author_id = auth.uid()
    and moderation_status = 'pending'
    and exists (select 1 from public.class_memberships cm
      join public.school_classes sc on sc.id = cm.class_id
      join public.school_memberships sm on sm.school_id = sc.school_id
        and sm.user_id = cm.learner_id and sm.member_role = 'learner' and sm.status = 'active'
      where cm.class_id = subject_posts.class_id and cm.learner_id = auth.uid() and cm.status = 'active')
  );
drop policy if exists "Moderators can inspect reports and users can create them" on public.subject_post_reports;
create policy "Moderators can inspect reports and users can create them" on public.subject_post_reports
  for select to authenticated using (
    reporter_id = auth.uid()
    or exists (select 1 from public.subject_posts sp
      where sp.id = post_id and public.can_moderate_subject(sp.class_id, sp.subject))
  );
drop policy if exists "Class members can report a post" on public.subject_post_reports;
create policy "Class members can report a post" on public.subject_post_reports
  for insert to authenticated with check (
    reporter_id = auth.uid()
    and public.can_view_subject_post(post_id)
  );

revoke all on public.schools, public.school_memberships, public.school_classes,
  public.class_memberships, public.teacher_assignments, public.staff_applications,
  public.school_join_requests, public.tutor_connections, public.learner_questions,
  public.subject_posts, public.subject_post_reports from anon, authenticated;
grant select on public.schools, public.school_memberships, public.school_classes,
  public.class_memberships, public.teacher_assignments, public.staff_applications,
  public.school_join_requests, public.tutor_connections to authenticated;
grant select, insert, update, delete on public.learner_questions to authenticated;
grant select (id, class_id, subject, body, moderation_status, created_at)
  on public.subject_posts to authenticated;
grant insert (class_id, subject, body) on public.subject_posts to authenticated;
grant select, insert on public.subject_post_reports to authenticated;
grant select on public.profiles to authenticated;
grant update (full_name, grade, province, maths_language, student_number)
  on public.profiles to authenticated;

revoke all on function public.approve_teacher_application(uuid, uuid) from public, anon, authenticated;
grant execute on function public.approve_teacher_application(uuid, uuid) to authenticated;
revoke all on function public.approve_school_join_request(uuid, uuid) from public, anon, authenticated;
grant execute on function public.approve_school_join_request(uuid, uuid) to authenticated;
revoke all on function public.respond_to_tutor_link(uuid, boolean) from public, anon, authenticated;
grant execute on function public.respond_to_tutor_link(uuid, boolean) to authenticated;
revoke all on function public.request_tutor_link_by_email(text) from public, anon, authenticated;
grant execute on function public.request_tutor_link_by_email(text) to authenticated;
revoke all on function public.my_tutor_connections() from public, anon, authenticated;
grant execute on function public.my_tutor_connections() to authenticated;
revoke all on function public.tutor_learner_records(uuid) from public, anon, authenticated;
grant execute on function public.tutor_learner_records(uuid) to authenticated;
revoke all on function public.is_school_admin(uuid) from public, anon;
revoke all on function public.can_teach_class(uuid, text) from public, anon;
revoke all on function public.can_moderate_class(uuid) from public, anon;
revoke all on function public.can_moderate_subject(uuid, text) from public, anon;
revoke all on function public.can_view_learner_questions(uuid, text) from public, anon;
revoke all on function public.can_view_subject_post(uuid) from public, anon;
grant execute on function public.is_school_admin(uuid) to authenticated;
grant execute on function public.can_teach_class(uuid, text) to authenticated;
grant execute on function public.can_moderate_class(uuid) to authenticated;
grant execute on function public.can_moderate_subject(uuid, text) to authenticated;
grant execute on function public.can_view_learner_questions(uuid, text) to authenticated;
grant execute on function public.can_view_subject_post(uuid) to authenticated;
revoke all on function public.create_profile_for_new_user() from public, anon, authenticated;
revoke all on function public.school_progress_summary(uuid) from public, anon, authenticated;
grant execute on function public.school_progress_summary(uuid) to authenticated;
revoke all on function public.get_subject_post_author(uuid) from public, anon, authenticated;
grant execute on function public.get_subject_post_author(uuid) to authenticated;
revoke all on function public.moderate_subject_post(uuid, text) from public, anon, authenticated;
grant execute on function public.moderate_subject_post(uuid, text) to authenticated;
revoke all on function public.delete_own_subject_post(uuid) from public, anon, authenticated;
grant execute on function public.delete_own_subject_post(uuid) to authenticated;

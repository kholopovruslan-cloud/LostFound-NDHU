-- Add v3 pilot features without replacing the v2 reports, requests, or photo bucket.
alter table public.reports
  add column if not exists is_visible boolean not null default true,
  add column if not exists updated_at timestamptz not null default now();

create table if not exists public.app_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.app_admins enable row level security;
revoke all on public.app_admins from anon, authenticated;
grant select on public.app_admins to authenticated;
drop policy if exists "Admins can see assigned admin accounts" on public.app_admins;
create policy "Admins can see assigned admin accounts" on public.app_admins
  for select to authenticated using (user_id = auth.uid());

create or replace function public.is_app_admin()
returns boolean language sql stable security definer set search_path = public, pg_temp
as $$ select exists(select 1 from public.app_admins where user_id = auth.uid()) $$;
revoke all on function public.is_app_admin() from public;
grant execute on function public.is_app_admin() to authenticated;
grant execute on function public.is_app_admin() to anon;

-- Authenticated direct reads are limited by RLS to the report owner or an assigned moderator.
grant select on public.reports to authenticated;
drop policy if exists "Owners and moderators read full reports" on public.reports;
create policy "Owners and moderators read full reports" on public.reports
  for select to authenticated using (auth.uid() = user_id or public.is_app_admin());
drop policy if exists "Moderators update reports" on public.reports;
create policy "Moderators update reports" on public.reports
  for update to authenticated using (public.is_app_admin()) with check (public.is_app_admin());

create or replace view public.public_reports as
select id,user_id,status,title,category,description,location_name,
 case when auth.uid()=user_id then latitude else round(latitude::numeric,3)::double precision end as latitude,
 case when auth.uid()=user_id then longitude else round(longitude::numeric,3)::double precision end as longitude,
 photo_urls,created_at,is_resolved
from public.reports where is_visible = true;
grant select on public.public_reports to anon,authenticated;

create table if not exists public.report_flags (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.reports(id) on delete cascade,
  reporter_id uuid not null references auth.users(id) on delete cascade,
  reason text not null check (char_length(reason) between 2 and 400),
  status text not null default 'open' check (status in ('open','reviewed','dismissed')),
  created_at timestamptz not null default now(),
  unique(report_id, reporter_id)
);
create index if not exists report_flags_status_idx on public.report_flags(status,created_at desc);
alter table public.report_flags enable row level security;
grant select,insert,update on public.report_flags to authenticated;
drop policy if exists "Members create own flags" on public.report_flags;
create policy "Members create own flags" on public.report_flags for insert to authenticated
  with check (reporter_id = auth.uid() and exists(select 1 from public.reports r where r.id=report_id and r.user_id<>auth.uid() and r.is_visible));
drop policy if exists "Moderators review flags" on public.report_flags;
create policy "Moderators review flags" on public.report_flags for all to authenticated
  using (public.is_app_admin()) with check (public.is_app_admin());

-- A conversation exists only for an accepted return request. RLS independently checks both participants.
create or replace function public.can_access_return_chat(p_request_id uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp
as $$ select exists(
  select 1 from public.return_requests rr join public.reports r on r.id=rr.report_id
  where rr.id=p_request_id and rr.status='accepted'
    and (auth.uid()=rr.requester_id or auth.uid()=r.user_id)
) $$;
revoke all on function public.can_access_return_chat(uuid) from public;
grant execute on function public.can_access_return_chat(uuid) to authenticated;

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  return_request_id uuid not null references public.return_requests(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists messages_conversation_idx on public.messages(return_request_id,created_at);
alter table public.messages enable row level security;
grant select,insert on public.messages to authenticated;
revoke update on public.messages from authenticated;
grant update(read_at) on public.messages to authenticated;
drop policy if exists "Accepted chat participants read messages" on public.messages;
create policy "Accepted chat participants read messages" on public.messages for select to authenticated
  using (public.can_access_return_chat(return_request_id));
drop policy if exists "Accepted chat participants send messages" on public.messages;
create policy "Accepted chat participants send messages" on public.messages for insert to authenticated
  with check (sender_id=auth.uid() and public.can_access_return_chat(return_request_id));
drop policy if exists "Participants mark messages read" on public.messages;
create policy "Participants mark messages read" on public.messages for update to authenticated
  using (public.can_access_return_chat(return_request_id))
  with check (public.can_access_return_chat(return_request_id));

create table if not exists public.recovery_points (
  id uuid primary key default gen_random_uuid(),
  name text not null check(char_length(name) between 2 and 100),
  description text not null default '',
  latitude double precision not null check(latitude between -90 and 90),
  longitude double precision not null check(longitude between -180 and 180),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.recovery_points enable row level security;
grant select on public.recovery_points to anon,authenticated;
grant insert,update,delete on public.recovery_points to authenticated;
drop policy if exists "Everyone can view active recovery points" on public.recovery_points;
create policy "Everyone can view active recovery points" on public.recovery_points for select to anon,authenticated
  using (is_active or public.is_app_admin());
drop policy if exists "Moderators manage recovery points" on public.recovery_points;
create policy "Moderators manage recovery points" on public.recovery_points for all to authenticated
  using (public.is_app_admin()) with check (public.is_app_admin());
insert into public.recovery_points(name,description,latitude,longitude) values
 ('Campus Security Office','Main entrance area · confirm staffed hours with campus security.',23.8909,121.54525),
 ('Student Activities Center','Central campus · agree on a public handover time.',23.89805,121.5429)
on conflict do nothing;

-- Enable Supabase Realtime for accepted return chats.
do $$ begin
  if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='messages') then
    alter publication supabase_realtime add table public.messages;
  end if;
end $$;

create extension if not exists pgcrypto;
create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null check (status in ('lost','found')),
  title text not null check (char_length(title) between 2 and 90),
  category text not null check (category in ('Electronics','Personal items','Keys & access cards','Clothing','Books & stationery','Other')),
  description text not null default '' check (char_length(description)<=600),
  private_detail text not null default '' check (char_length(private_detail)<=300),
  location_name text not null,
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  photo_urls text[] not null default '{}',
  created_at timestamptz not null default now(),
  is_resolved boolean not null default false
);
create index if not exists reports_created_at_idx on public.reports(created_at desc);
create index if not exists reports_status_idx on public.reports(status,is_resolved);
alter table public.reports enable row level security;
revoke all on public.reports from anon,authenticated;
grant insert,update on public.reports to authenticated;
grant select(id,private_detail) on public.reports to authenticated;
drop policy if exists "Members create their own reports" on public.reports;
create policy "Members create their own reports" on public.reports for insert to authenticated with check(auth.uid()=user_id);
drop policy if exists "Members update their own reports" on public.reports;
create policy "Members update their own reports" on public.reports for update to authenticated using(auth.uid()=user_id) with check(auth.uid()=user_id);
drop policy if exists "Owners read private report details" on public.reports;
create policy "Owners read private report details" on public.reports for select to authenticated using(auth.uid()=user_id);
-- Public visitors see approximate coordinates; an authenticated owner sees their exact point.
create or replace view public.public_reports as
select id,user_id,status,title,category,description,location_name,
 case when auth.uid()=user_id then latitude else round(latitude::numeric,3)::double precision end as latitude,
 case when auth.uid()=user_id then longitude else round(longitude::numeric,3)::double precision end as longitude,
 photo_urls,created_at,is_resolved from public.reports;
grant select on public.public_reports to anon,authenticated;
create table if not exists public.return_requests(
 id uuid primary key default gen_random_uuid(),
 report_id uuid not null references public.reports(id) on delete cascade,
 requester_id uuid not null references auth.users(id) on delete cascade,
 message text not null check(char_length(message) between 1 and 500),
 status text not null default 'pending' check(status in ('pending','accepted','declined')),
 created_at timestamptz not null default now(),
 unique(report_id,requester_id)
);
create index if not exists return_requests_report_idx on public.return_requests(report_id);
alter table public.return_requests enable row level security;
grant select,insert,update on public.return_requests to authenticated;
revoke update on public.return_requests from authenticated;
grant update(status) on public.return_requests to authenticated;
create or replace function public.owns_report(p_report_id uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp
as $$ select exists(select 1 from public.reports where id=p_report_id and user_id=auth.uid()) $$;
create or replace function public.can_request_return(p_report_id uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp
as $$ select exists(select 1 from public.reports where id=p_report_id and user_id<>auth.uid() and not is_resolved) $$;
revoke all on function public.owns_report(uuid) from public;
revoke all on function public.can_request_return(uuid) from public;
grant execute on function public.owns_report(uuid) to authenticated;
grant execute on function public.can_request_return(uuid) to authenticated;
drop policy if exists "Requesters create own return requests" on public.return_requests;
create policy "Requesters create own return requests" on public.return_requests for insert to authenticated with check(auth.uid()=requester_id and public.can_request_return(report_id));
drop policy if exists "Participants read return requests" on public.return_requests;
create policy "Participants read return requests" on public.return_requests for select to authenticated using(auth.uid()=requester_id or public.owns_report(report_id));
drop policy if exists "Owners update request status" on public.return_requests;
create policy "Owners update request status" on public.return_requests for update to authenticated using(public.owns_report(report_id)) with check(public.owns_report(report_id));
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('item-photos','item-photos',true,8388608,array['image/jpeg','image/png','image/webp']) on conflict(id) do update set public=true,file_size_limit=8388608,allowed_mime_types=array['image/jpeg','image/png','image/webp'];
drop policy if exists "Public can read item photos" on storage.objects;
create policy "Public can read item photos" on storage.objects for select using(bucket_id='item-photos');
drop policy if exists "Members upload photos in own folder" on storage.objects;
create policy "Members upload photos in own folder" on storage.objects for insert to authenticated with check(bucket_id='item-photos' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists "Members update photos in own folder" on storage.objects;
create policy "Members update photos in own folder" on storage.objects for update to authenticated using(bucket_id='item-photos' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists "Members delete photos in own folder" on storage.objects;
create policy "Members delete photos in own folder" on storage.objects for delete to authenticated using(bucket_id='item-photos' and (storage.foldername(name))[1]=auth.uid()::text);


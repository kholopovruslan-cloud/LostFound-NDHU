-- v5 return workflow: private claims, two-party handover, and time-based archive.

alter table public.reports
  add column if not exists archived_at timestamptz;

-- Keep updated_at meaningful when an owner edits or renews a report, while
-- moderation and return completion do not silently renew an old listing.
create or replace function public.touch_report_updated_at()
returns trigger language plpgsql set search_path = public, pg_temp
as $$
begin
  if row(new.status,new.title,new.category,new.description,new.private_detail,
         new.location_name,new.latitude,new.longitude,new.photo_urls,new.archived_at)
     is distinct from
     row(old.status,old.title,old.category,old.description,old.private_detail,
         old.location_name,old.latitude,old.longitude,old.photo_urls,old.archived_at) then
    new.updated_at := now();
  end if;
  return new;
end;
$$;
drop trigger if exists reports_touch_updated_at on public.reports;
create trigger reports_touch_updated_at before update on public.reports
for each row execute function public.touch_report_updated_at();

create or replace function public.require_report_verification_detail()
returns trigger language plpgsql set search_path = public, pg_temp
as $$
begin
  if char_length(btrim(coalesce(new.private_detail,''))) < 3 then
    raise exception 'Add a private identifying detail before publishing or editing this report';
  end if;
  return new;
end;
$$;
drop trigger if exists reports_require_verification_detail on public.reports;
create trigger reports_require_verification_detail before insert or update of private_detail on public.reports
for each row execute function public.require_report_verification_detail();

alter table public.return_requests
  add column if not exists verification_response text not null default ''
    check (char_length(verification_response) <= 400),
  add column if not exists meeting_recovery_point_id uuid references public.recovery_points(id),
  add column if not exists meeting_at timestamptz,
  add column if not exists meeting_proposed_by uuid references auth.users(id),
  add column if not exists reporter_handover_confirmed_at timestamptz,
  add column if not exists requester_handover_confirmed_at timestamptz;

alter table public.return_requests drop constraint if exists return_requests_status_check;
alter table public.return_requests add constraint return_requests_status_check
  check (status in ('pending','accepted','declined','meeting_proposed','meeting_agreed',
                    'handover_pending_confirmation','returned'));
create index if not exists return_requests_active_report_idx
  on public.return_requests(report_id,status);

create or replace function public.can_request_return(p_report_id uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp
as $$ select exists(select 1 from public.reports where id=p_report_id and user_id<>auth.uid()
  and is_visible and not is_resolved and private_detail<>'' and archived_at is null
  and updated_at > now() - interval '45 days') $$;
revoke all on function public.can_request_return(uuid) from public;
grant execute on function public.can_request_return(uuid) to authenticated;

-- Existing request rows remain readable; v5 UI requires a verification response
-- for every new request before inserting it.
revoke update on public.return_requests from authenticated;

create or replace function public.can_access_return_chat(p_request_id uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp
as $$ select exists(
  select 1 from public.return_requests rr join public.reports r on r.id=rr.report_id
  where rr.id=p_request_id
    and rr.status in ('accepted','meeting_proposed','meeting_agreed',
                      'handover_pending_confirmation','returned')
    and (auth.uid()=rr.requester_id or auth.uid()=r.user_id)
) $$;
revoke all on function public.can_access_return_chat(uuid) from public;
grant execute on function public.can_access_return_chat(uuid) to authenticated;

create or replace function public.can_send_return_chat(p_request_id uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp
as $$ select exists(
  select 1 from public.return_requests rr join public.reports r on r.id=rr.report_id
  where rr.id=p_request_id
    and rr.status in ('accepted','meeting_proposed','meeting_agreed','handover_pending_confirmation')
    and (auth.uid()=rr.requester_id or auth.uid()=r.user_id)
) $$;
revoke all on function public.can_send_return_chat(uuid) from public;
grant execute on function public.can_send_return_chat(uuid) to authenticated;

drop policy if exists "Accepted chat participants send messages" on public.messages;
create policy "Active return participants send messages" on public.messages for insert to authenticated
  with check (sender_id=auth.uid() and public.can_send_return_chat(return_request_id));

-- Users must not bypass two-party return confirmation with a direct UPDATE.
revoke update on public.reports from authenticated;
grant update(status,title,category,description,private_detail,location_name,latitude,longitude,photo_urls,archived_at,is_visible)
  on public.reports to authenticated;

create or replace function public.renew_report_listing(p_report_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp
as $$
begin
  update public.reports set archived_at=null,updated_at=now()
  where id=p_report_id and user_id=auth.uid() and not is_resolved;
  if not found then raise exception 'Listing unavailable or cannot be renewed'; end if;
end;
$$;
revoke all on function public.renew_report_listing(uuid) from public;
grant execute on function public.renew_report_listing(uuid) to authenticated;

drop policy if exists "Requesters create own return requests" on public.return_requests;
create policy "Members create own return requests" on public.return_requests for insert to authenticated
  with check (auth.uid()=requester_id and char_length(btrim(verification_response)) between 3 and 400
    and public.can_request_return(report_id));

create or replace function public.review_return_request(p_request_id uuid,p_accept boolean)
returns public.return_requests language plpgsql security definer set search_path = public, pg_temp
as $$
declare v_request public.return_requests;
begin
  select rr.* into v_request from public.return_requests rr
  join public.reports r on r.id=rr.report_id
  where rr.id=p_request_id and r.user_id=auth.uid() and rr.status='pending'
  for update of rr;
  if not found then raise exception 'Request unavailable or you are not the report author'; end if;
  update public.return_requests set status=case when p_accept then 'accepted' else 'declined' end
  where id=p_request_id returning * into v_request;
  return v_request;
end;
$$;
revoke all on function public.review_return_request(uuid,boolean) from public;
grant execute on function public.review_return_request(uuid,boolean) to authenticated;

create or replace function public.propose_return_meeting(
  p_request_id uuid,p_recovery_point_id uuid,p_meeting_at timestamptz
) returns public.return_requests language plpgsql security definer set search_path = public, pg_temp
as $$
declare v_request public.return_requests;
begin
  if p_meeting_at <= now() or p_meeting_at > now() + interval '60 days' then
    raise exception 'Choose a future handover time within 60 days';
  end if;
  if not exists(select 1 from public.recovery_points where id=p_recovery_point_id and is_active) then
    raise exception 'Choose an active NDHU Recovery Point';
  end if;
  select rr.* into v_request from public.return_requests rr
  join public.reports r on r.id=rr.report_id
  where rr.id=p_request_id and rr.status='accepted'
    and (auth.uid()=rr.requester_id or auth.uid()=r.user_id)
  for update of rr;
  if not found then raise exception 'This return request cannot accept a meeting proposal'; end if;
  update public.return_requests set status='meeting_proposed',
    meeting_recovery_point_id=p_recovery_point_id,meeting_at=p_meeting_at,
    meeting_proposed_by=auth.uid(),reporter_handover_confirmed_at=null,
    requester_handover_confirmed_at=null
  where id=p_request_id returning * into v_request;
  return v_request;
end;
$$;
revoke all on function public.propose_return_meeting(uuid,uuid,timestamptz) from public;
grant execute on function public.propose_return_meeting(uuid,uuid,timestamptz) to authenticated;

create or replace function public.respond_return_meeting(p_request_id uuid,p_accept boolean)
returns public.return_requests language plpgsql security definer set search_path = public, pg_temp
as $$
declare v_request public.return_requests;
begin
  select rr.* into v_request from public.return_requests rr
  join public.reports r on r.id=rr.report_id
  where rr.id=p_request_id and rr.status='meeting_proposed'
    and rr.meeting_proposed_by<>auth.uid()
    and (auth.uid()=rr.requester_id or auth.uid()=r.user_id)
  for update of rr;
  if not found then raise exception 'Meeting proposal unavailable'; end if;
  update public.return_requests set status=case when p_accept then 'meeting_agreed' else 'accepted' end,
    meeting_recovery_point_id=case when p_accept then meeting_recovery_point_id else null end,
    meeting_at=case when p_accept then meeting_at else null end,
    meeting_proposed_by=case when p_accept then meeting_proposed_by else null end
  where id=p_request_id returning * into v_request;
  return v_request;
end;
$$;
revoke all on function public.respond_return_meeting(uuid,boolean) from public;
grant execute on function public.respond_return_meeting(uuid,boolean) to authenticated;

create or replace function public.confirm_return_handover(p_request_id uuid)
returns public.return_requests language plpgsql security definer set search_path = public, pg_temp
as $$
declare v_request public.return_requests; v_reporter_id uuid; v_now timestamptz:=now();
begin
  select rr.* into v_request from public.return_requests rr
  join public.reports r on r.id=rr.report_id
  where rr.id=p_request_id and rr.status in ('meeting_agreed','handover_pending_confirmation')
    and (auth.uid()=rr.requester_id or auth.uid()=r.user_id)
  for update of rr;
  if not found then raise exception 'This handover is not ready for confirmation'; end if;
  select r.user_id into v_reporter_id from public.reports r where r.id=v_request.report_id;
  if auth.uid()=v_reporter_id then
    update public.return_requests set reporter_handover_confirmed_at=coalesce(reporter_handover_confirmed_at,v_now)
      where id=p_request_id returning * into v_request;
  else
    update public.return_requests set requester_handover_confirmed_at=coalesce(requester_handover_confirmed_at,v_now)
      where id=p_request_id returning * into v_request;
  end if;
  if v_request.reporter_handover_confirmed_at is not null and v_request.requester_handover_confirmed_at is not null then
    update public.return_requests set status='returned' where id=p_request_id returning * into v_request;
    update public.reports set is_resolved=true where id=v_request.report_id;
  else
    update public.return_requests set status='handover_pending_confirmation' where id=p_request_id returning * into v_request;
  end if;
  return v_request;
end;
$$;
revoke all on function public.confirm_return_handover(uuid) from public;
grant execute on function public.confirm_return_handover(uuid) to authenticated;

-- Keep the existing public columns in place and append lifecycle metadata.
create or replace view public.public_reports as
select id,user_id,status,title,category,description,location_name,
 case when auth.uid()=user_id then latitude else round(latitude::numeric,3)::double precision end as latitude,
 case when auth.uid()=user_id then longitude else round(longitude::numeric,3)::double precision end as longitude,
 photo_urls,created_at,is_resolved,updated_at,archived_at,(private_detail<>'') as can_verify_claims,
 (not is_resolved and archived_at is null and updated_at <= now() - interval '30 days'
   and not exists(select 1 from public.return_requests rr where rr.report_id=r.id
     and rr.status in ('accepted','meeting_proposed','meeting_agreed','handover_pending_confirmation'))) as is_stale,
 (archived_at is not null or (updated_at <= now() - interval '45 days' and not exists(
   select 1 from public.return_requests rr where rr.report_id=r.id
   and rr.status in ('accepted','meeting_proposed','meeting_agreed','handover_pending_confirmation')))) as is_archived
from public.reports r where is_visible=true and archived_at is null
 and (updated_at > now() - interval '45 days' or exists (
   select 1 from public.return_requests rr where rr.report_id=r.id
   and rr.status in ('accepted','meeting_proposed','meeting_agreed','handover_pending_confirmation')
 ));
grant select on public.public_reports to anon,authenticated;

do $$ begin
  if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='return_requests') then
    alter publication supabase_realtime add table public.return_requests;
  end if;
end $$;

-- Also report auto-archive metadata to owners, who read the base table in My Items.
grant select (archived_at,updated_at) on public.reports to authenticated;


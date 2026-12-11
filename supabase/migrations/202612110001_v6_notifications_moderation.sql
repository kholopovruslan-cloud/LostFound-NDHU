-- v6 shared notifications, moderator stale queue, and recovery point editing.
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('match','return_request','return_status')),
  actor_id uuid references auth.users(id) on delete set null,
  report_id uuid references public.reports(id) on delete cascade,
  related_report_id uuid references public.reports(id) on delete cascade,
  return_request_id uuid references public.return_requests(id) on delete cascade,
  payload jsonb not null default '{}'::jsonb,
  event_key text not null unique,
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists notifications_recipient_created_idx on public.notifications(recipient_id,created_at desc);
alter table public.notifications enable row level security;
revoke all on public.notifications from anon, authenticated;
grant select on public.notifications to authenticated;
grant update(read_at) on public.notifications to authenticated;
drop policy if exists "Members read own notifications" on public.notifications;
create policy "Members read own notifications" on public.notifications for select to authenticated using (recipient_id=auth.uid());
drop policy if exists "Members mark own notifications read" on public.notifications;
create policy "Members mark own notifications read" on public.notifications for update to authenticated using (recipient_id=auth.uid()) with check (recipient_id=auth.uid());

create or replace function public.create_report_match_notifications()
returns trigger language plpgsql security definer set search_path = public, pg_temp
as $$
declare candidate record; match_score integer; shared_words integer; km double precision; word text;
begin
  for candidate in
    select r.id,r.user_id,r.title,r.category,r.status,r.created_at,r.latitude,r.longitude
    from public.reports r
    where r.id<>new.id and r.user_id<>new.user_id and r.status<>new.status
      and not r.is_resolved and r.is_visible and r.archived_at is null
      and r.updated_at>now()-interval '45 days'
      and abs(extract(epoch from (r.created_at-new.created_at)))<30*86400
    order by (
      (case when r.category=new.category then 20 else 0 end)
      + least(12,(select count(distinct a.word)::integer
          from regexp_split_to_table(lower(new.title),'[^[:alnum:]]+') a(word)
          join regexp_split_to_table(lower(r.title),'[^[:alnum:]]+') b(word) using(word)
          where char_length(a.word)>2)*6)
      + (case when 111.0*sqrt(power(new.latitude-r.latitude,2)+power((new.longitude-r.longitude)*cos(radians((new.latitude+r.latitude)/2)),2))<0.5 then 8
              when 111.0*sqrt(power(new.latitude-r.latitude,2)+power((new.longitude-r.longitude)*cos(radians((new.latitude+r.latitude)/2)),2))<2 then 4 else 0 end)
    ) desc, r.created_at desc
    limit 3
  loop
    select count(distinct a.word)::integer into shared_words
    from regexp_split_to_table(lower(new.title), '[^[:alnum:]]+') a(word)
    join regexp_split_to_table(lower(candidate.title), '[^[:alnum:]]+') b(word) using(word)
    where char_length(a.word)>2;
    if new.category<>candidate.category and shared_words=0 then continue; end if;
    km:=111.0*sqrt(power(new.latitude-candidate.latitude,2)+power((new.longitude-candidate.longitude)*cos(radians((new.latitude+candidate.latitude)/2)),2));
    match_score:=least(98,58+(case when new.category=candidate.category then 20 else 0 end)+least(12,shared_words*6)+(case when km<0.5 then 8 when km<2 then 4 else 0 end));
    if match_score<58 then continue; end if;
    insert into public.notifications(recipient_id,kind,actor_id,report_id,related_report_id,payload,event_key)
      values(candidate.user_id,'match',new.user_id,candidate.id,new.id,jsonb_build_object('score',match_score,'title',new.title),'match:'||new.id||':'||candidate.id||':'||candidate.user_id)
      on conflict(event_key) do nothing;
    insert into public.notifications(recipient_id,kind,actor_id,report_id,related_report_id,payload,event_key)
      values(new.user_id,'match',candidate.user_id,new.id,candidate.id,jsonb_build_object('score',match_score,'title',candidate.title),'match:'||candidate.id||':'||new.id||':'||new.user_id)
      on conflict(event_key) do nothing;
  end loop;
  return new;
end;
$$;
drop trigger if exists reports_create_match_notifications on public.reports;
create trigger reports_create_match_notifications after insert on public.reports for each row execute function public.create_report_match_notifications();

create or replace function public.create_return_notifications()
returns trigger language plpgsql security definer set search_path = public, pg_temp
as $$
declare owner_id uuid; recipient uuid; actor uuid; title_text text;
begin
  select user_id,title into owner_id,title_text from public.reports where id=new.report_id;
  if tg_op='INSERT' then
    recipient:=owner_id; actor:=new.requester_id;
    insert into public.notifications(recipient_id,kind,actor_id,report_id,return_request_id,payload,event_key)
      values(recipient,'return_request',actor,new.report_id,new.id,jsonb_build_object('status',new.status,'title',title_text),'request:'||new.id||':created') on conflict(event_key) do nothing;
    return new;
  end if;
  if new.status is distinct from old.status then
    actor:=auth.uid();
    if actor=new.requester_id then recipient:=owner_id; elsif actor=owner_id then recipient:=new.requester_id; else recipient:=null; end if;
    if recipient is not null then
      insert into public.notifications(recipient_id,kind,actor_id,report_id,return_request_id,payload,event_key)
        values(recipient,'return_status',actor,new.report_id,new.id,jsonb_build_object('status',new.status,'previous_status',old.status,'title',title_text),'return:'||new.id||':'||gen_random_uuid()::text) on conflict(event_key) do nothing;
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists return_requests_create_notifications on public.return_requests;
create trigger return_requests_create_notifications after insert or update of status on public.return_requests for each row execute function public.create_return_notifications();

create or replace function public.list_moderator_stale_reports()
returns table(id uuid,title text,status text,location_name text,updated_at timestamptz,days_since_update integer)
language plpgsql security definer set search_path = public, pg_temp
as $$
begin
  if not public.is_app_admin() then raise exception 'Moderator access required'; end if;
  return query select r.id,r.title,r.status,r.location_name,r.updated_at,
    floor(extract(epoch from (now()-r.updated_at))/86400)::integer
  from public.reports r
  where not r.is_resolved and r.is_visible and r.archived_at is null
    and r.updated_at<=now()-interval '30 days'
    and not exists(select 1 from public.return_requests rr where rr.report_id=r.id and rr.status in ('accepted','meeting_proposed','meeting_agreed','handover_pending_confirmation'))
  order by r.updated_at asc;
end;
$$;
revoke all on function public.list_moderator_stale_reports() from public;
grant execute on function public.list_moderator_stale_reports() to authenticated;

create or replace function public.moderator_archive_listing(p_report_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp
as $$ begin
  if not public.is_app_admin() then raise exception 'Moderator access required'; end if;
  update public.reports set archived_at=now() where id=p_report_id and not is_resolved;
  if not found then raise exception 'Listing unavailable'; end if;
end; $$;
revoke all on function public.moderator_archive_listing(uuid) from public;
grant execute on function public.moderator_archive_listing(uuid) to authenticated;

create or replace function public.moderator_renew_listing(p_report_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp
as $$ begin
  if not public.is_app_admin() then raise exception 'Moderator access required'; end if;
  update public.reports set archived_at=null,updated_at=now() where id=p_report_id and not is_resolved;
  if not found then raise exception 'Listing unavailable'; end if;
end; $$;
revoke all on function public.moderator_renew_listing(uuid) from public;
grant execute on function public.moderator_renew_listing(uuid) to authenticated;

do $$ begin
  if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='notifications') then
    alter publication supabase_realtime add table public.notifications;
  end if;
end $$;

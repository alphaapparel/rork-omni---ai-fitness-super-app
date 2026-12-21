-- Omni account data. Every row belongs to one signed-in user (Rork Auth id in user_id).
create table habits (
  id uuid primary key,
  user_id text not null default user_id(),
  name text not null,
  emoji text not null default '✅',
  cadence text not null default 'daily' check (cadence in ('daily','weekly')),
  weekly_times int check (weekly_times is null or weekly_times between 1 and 7),
  amount text,
  is_recovery boolean not null default false,
  created_at timestamptz not null default now()
);
create table habit_logs (
  id uuid primary key,
  user_id text not null default user_id(),
  habit_id uuid not null references habits(id) on delete cascade,
  day text not null check (day ~ '^\d{4}-\d{2}-\d{2}$'),
  unique (habit_id, day)
);
create table runs (
  id uuid primary key,
  user_id text not null default user_id(),
  ran_at timestamptz not null,
  miles double precision not null check (miles >= 0 and miles < 500),
  duration_seconds int not null check (duration_seconds >= 0)
);
create table friends (
  id uuid primary key,
  user_id text not null default user_id(),
  name text not null,
  username text not null,
  hue double precision not null default 0
);
create table feed_items (
  id uuid primary key,
  user_id text not null default user_id(),
  friend jsonb not null,
  kind text not null check (kind in ('pr','workout','run','rankUp','goal')),
  title text not null,
  occurred_at timestamptz not null default now(),
  plus_ones int not null default 0 check (plus_ones >= 0),
  plus_oned_by_me boolean not null default false
);
create table challenges (
  id uuid primary key,
  user_id text not null default user_id(),
  title text not null,
  metric text not null check (metric in ('liftRatio','miles','workouts')),
  ends_on timestamptz not null,
  entries jsonb not null default '[]'
);
create table check_ins (
  id uuid primary key,
  user_id text not null default user_id(),
  taken_at timestamptz not null,
  photo_paths text[] not null default '{}',
  read jsonb
);
create table date_goals (
  id uuid primary key,
  user_id text not null default user_id(),
  name text not null,
  emoji text not null default '🎯',
  goal_date timestamptz not null,
  target_kg double precision not null check (target_kg > 20 and target_kg < 500)
);
create table lift_goals (
  id uuid primary key,
  user_id text not null default user_id(),
  lift text not null,
  target_kg double precision not null check (target_kg > 0 and target_kg < 1000),
  goal_date timestamptz not null
);
create table privacy_settings (
  user_id text primary key default user_id(),
  activity text not null default 'friends' check (activity in ('friends','onlyMe')),
  share_goal_weight boolean not null default false
);
create table score_days (
  user_id text not null default user_id(),
  day text not null check (day ~ '^\d{4}-\d{2}-\d{2}$'),
  parts jsonb not null,
  total int not null check (total between 0 and 100),
  primary key (user_id, day)
);

do $$
declare t text;
begin
  foreach t in array array['habits','habit_logs','runs','friends','feed_items','challenges','check_ins','date_goals','lift_goals','privacy_settings','score_days']
  loop
    execute format('alter table %I enable row level security', t);
    execute format('create policy "own rows" on %I for all to authenticated using (user_id = user_id()) with check (user_id = user_id())', t);
    execute format('grant select, insert, update, delete on %I to authenticated', t);
  end loop;
end $$;

-- A log may only point at a habit its owner owns.
drop policy "own rows" on habit_logs;
create policy "own logs read" on habit_logs for select to authenticated using (user_id = user_id());
create policy "own logs delete" on habit_logs for delete to authenticated using (user_id = user_id());
create policy "own logs write" on habit_logs for insert to authenticated
  with check (user_id = user_id() and exists (select 1 from habits h where h.id = habit_id and h.user_id = user_id()));
create policy "own logs update" on habit_logs for update to authenticated
  using (user_id = user_id())
  with check (user_id = user_id() and exists (select 1 from habits h where h.id = habit_id and h.user_id = user_id()));

-- Deletes every row the signed-in user owns (the app then asks Rork to retire the account).
create function delete_my_data() returns void
language plpgsql security definer set search_path = public as $$
begin
  if user_id() is null then raise exception 'not signed in'; end if;
  delete from habit_logs where user_id = user_id();
  delete from habits where user_id = user_id();
  delete from runs where user_id = user_id();
  delete from friends where user_id = user_id();
  delete from feed_items where user_id = user_id();
  delete from challenges where user_id = user_id();
  delete from check_ins where user_id = user_id();
  delete from date_goals where user_id = user_id();
  delete from lift_goals where user_id = user_id();
  delete from privacy_settings where user_id = user_id();
  delete from score_days where user_id = user_id();
end $$;
revoke all on function delete_my_data() from public, anon;
grant execute on function delete_my_data() to authenticated;

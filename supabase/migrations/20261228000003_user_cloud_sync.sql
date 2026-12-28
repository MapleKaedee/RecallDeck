create table if not exists public.user_decks (
  user_id uuid not null references auth.users(id) on delete cascade,
  sync_id text not null,
  name text not null,
  slug text,
  created_at_ms bigint not null check (created_at_ms >= 0),
  updated_at_ms bigint not null check (updated_at_ms >= 0),
  deleted_at_ms bigint,
  server_updated_at timestamptz not null default now(),
  primary key (user_id, sync_id)
);

create table if not exists public.user_cards (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  deck_sync_id text not null,
  term text not null,
  reading text not null,
  meaning text not null,
  word_class text not null default '',
  example text not null default '',
  translation text not null default '',
  state text not null default 'new' check (state in ('new', 'learning', 'review')),
  due_at_ms bigint,
  interval_days integer not null default 0 check (interval_days >= 0),
  ease_factor double precision not null default 2.5,
  review_count integer not null default 0 check (review_count >= 0),
  created_at_ms bigint not null check (created_at_ms >= 0),
  updated_at_ms bigint not null check (updated_at_ms >= 0),
  deleted_at_ms bigint,
  server_updated_at timestamptz not null default now(),
  primary key (user_id, id),
  foreign key (user_id, deck_sync_id)
    references public.user_decks(user_id, sync_id)
    on delete cascade
);

create table if not exists public.user_review_logs (
  user_id uuid not null references auth.users(id) on delete cascade,
  sync_id text not null,
  card_id text not null,
  deck_sync_id text not null,
  rating integer not null check (rating between 1 and 4),
  duration_ms integer not null default 0 check (duration_ms >= 0),
  reviewed_at_ms bigint not null check (reviewed_at_ms >= 0),
  server_created_at timestamptz not null default now(),
  primary key (user_id, sync_id),
  foreign key (user_id, card_id)
    references public.user_cards(user_id, id)
    on delete cascade,
  foreign key (user_id, deck_sync_id)
    references public.user_decks(user_id, sync_id)
    on delete cascade
);

create index if not exists user_cards_user_deck_sync_idx
  on public.user_cards (user_id, deck_sync_id);

create index if not exists user_review_logs_user_deck_sync_idx
  on public.user_review_logs (user_id, deck_sync_id);

create index if not exists user_review_logs_user_card_idx
  on public.user_review_logs (user_id, card_id);

alter table public.user_decks enable row level security;
alter table public.user_cards enable row level security;
alter table public.user_review_logs enable row level security;

revoke all on table public.user_decks from anon, authenticated;
revoke all on table public.user_cards from anon, authenticated;
revoke all on table public.user_review_logs from anon, authenticated;

grant usage on schema public to authenticated;
grant select, insert, update, delete on table public.user_decks to authenticated;
grant select, insert, update, delete on table public.user_cards to authenticated;
grant select, insert, update, delete on table public.user_review_logs to authenticated;

create policy "Users manage own user_decks"
  on public.user_decks
  for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "Users manage own user_cards"
  on public.user_cards
  for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "Users manage own user_review_logs"
  on public.user_review_logs
  for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

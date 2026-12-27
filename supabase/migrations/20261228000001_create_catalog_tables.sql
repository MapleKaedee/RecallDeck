create table if not exists public.catalog_decks (
  id bigint generated always as identity primary key,
  slug text not null unique,
  name text not null,
  description text not null default '',
  level text not null,
  card_count integer not null default 0 check (card_count >= 0),
  author_name text not null default 'RecallDeck',
  is_official boolean not null default true,
  status text not null default 'published' check (status in ('published', 'pending', 'archived')),
  version integer not null default 1 check (version >= 1),
  download_count integer not null default 0 check (download_count >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.catalog_cards (
  id bigint generated always as identity primary key,
  deck_slug text not null references public.catalog_decks(slug) on delete cascade,
  card_key text not null unique,
  term text not null,
  reading text not null,
  meaning text not null,
  word_class text not null default '',
  example text not null default '',
  translation text not null default '',
  position integer not null default 0 check (position >= 0),
  created_at timestamptz not null default now()
);

create index if not exists catalog_decks_published_level_idx
  on public.catalog_decks (level, id)
  where status = 'published';

create index if not exists catalog_cards_deck_slug_position_idx
  on public.catalog_cards (deck_slug, position, id);

alter table public.catalog_decks enable row level security;
alter table public.catalog_cards enable row level security;

revoke all on table public.catalog_decks from anon, authenticated;
revoke all on table public.catalog_cards from anon, authenticated;
grant usage on schema public to anon, authenticated;
grant select on table public.catalog_decks to anon, authenticated;
grant select on table public.catalog_cards to anon, authenticated;

drop policy if exists "Public read published catalog decks" on public.catalog_decks;
create policy "Public read published catalog decks"
  on public.catalog_decks
  for select
  to anon, authenticated
  using (status = 'published');

drop policy if exists "Public read cards of published catalog decks" on public.catalog_cards;
create policy "Public read cards of published catalog decks"
  on public.catalog_cards
  for select
  to anon, authenticated
  using (
    exists (
      select 1
      from public.catalog_decks d
      where d.slug = catalog_cards.deck_slug
        and d.status = 'published'
    )
  );

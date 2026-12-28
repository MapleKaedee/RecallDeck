create table if not exists public.user_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('creator', 'admin')),
  created_at timestamptz not null default now()
);

alter table public.user_roles enable row level security;

revoke all on table public.user_roles from anon, authenticated;
grant select on table public.user_roles to authenticated;

drop policy if exists "Users read own role" on public.user_roles;
create policy "Users read own role"
  on public.user_roles
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

alter table public.catalog_decks
  add column if not exists author_id uuid references auth.users(id) on delete set null,
  add column if not exists rejection_reason text not null default '';

alter table public.catalog_decks
  drop constraint if exists catalog_decks_status_check;

alter table public.catalog_decks
  add constraint catalog_decks_status_check
  check (status in ('pending', 'published', 'rejected', 'archived'));

create index if not exists catalog_decks_author_id_created_at_idx
  on public.catalog_decks (author_id, created_at desc);

create index if not exists catalog_decks_status_created_at_idx
  on public.catalog_decks (status, created_at desc);

revoke all on table public.catalog_decks from anon, authenticated;
revoke all on table public.catalog_cards from anon, authenticated;
grant usage on schema public to anon, authenticated;

grant select on table public.catalog_decks to anon;
grant select on table public.catalog_cards to anon;

grant select, insert, update, delete on table public.catalog_decks to authenticated;
grant select, insert, delete on table public.catalog_cards to authenticated;

drop policy if exists "Public read published catalog decks" on public.catalog_decks;
drop policy if exists "Anon read published catalog decks" on public.catalog_decks;
drop policy if exists "Authenticated read accessible catalog decks" on public.catalog_decks;
drop policy if exists "Creators submit pending catalog decks" on public.catalog_decks;
drop policy if exists "Creators delete own unapproved catalog decks" on public.catalog_decks;
drop policy if exists "Admins moderate catalog decks" on public.catalog_decks;

create policy "Anon read published catalog decks"
  on public.catalog_decks
  for select
  to anon
  using (status = 'published');

create policy "Authenticated read accessible catalog decks"
  on public.catalog_decks
  for select
  to authenticated
  using (
    status = 'published'
    or (select auth.uid()) = author_id
    or exists (
      select 1
      from public.user_roles r
      where r.user_id = (select auth.uid())
        and r.role = 'admin'
    )
  );

create policy "Creators submit pending catalog decks"
  on public.catalog_decks
  for insert
  to authenticated
  with check (
    (select auth.uid()) = author_id
    and is_official = false
    and status = 'pending'
    and rejection_reason = ''
  );

create policy "Creators delete own unapproved catalog decks"
  on public.catalog_decks
  for delete
  to authenticated
  using (
    (select auth.uid()) = author_id
    and is_official = false
    and status in ('pending', 'rejected')
  );

create policy "Admins moderate catalog decks"
  on public.catalog_decks
  for update
  to authenticated
  using (
    exists (
      select 1
      from public.user_roles r
      where r.user_id = (select auth.uid())
        and r.role = 'admin'
    )
  )
  with check (
    exists (
      select 1
      from public.user_roles r
      where r.user_id = (select auth.uid())
        and r.role = 'admin'
    )
    and status in ('pending', 'published', 'rejected', 'archived')
  );

drop policy if exists "Public read cards of published catalog decks" on public.catalog_cards;
drop policy if exists "Anon read cards of published catalog decks" on public.catalog_cards;
drop policy if exists "Authenticated read accessible catalog cards" on public.catalog_cards;
drop policy if exists "Creators insert cards into own pending decks" on public.catalog_cards;
drop policy if exists "Creators delete cards of own unapproved decks" on public.catalog_cards;

create policy "Anon read cards of published catalog decks"
  on public.catalog_cards
  for select
  to anon
  using (
    exists (
      select 1
      from public.catalog_decks d
      where d.slug = catalog_cards.deck_slug
        and d.status = 'published'
    )
  );

create policy "Authenticated read accessible catalog cards"
  on public.catalog_cards
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.catalog_decks d
      where d.slug = catalog_cards.deck_slug
        and (
          d.status = 'published'
          or d.author_id = (select auth.uid())
        )
    )
    or exists (
      select 1
      from public.user_roles r
      where r.user_id = (select auth.uid())
        and r.role = 'admin'
    )
  );

create policy "Creators insert cards into own pending decks"
  on public.catalog_cards
  for insert
  to authenticated
  with check (
    exists (
      select 1
      from public.catalog_decks d
      where d.slug = catalog_cards.deck_slug
        and d.author_id = (select auth.uid())
        and d.is_official = false
        and d.status = 'pending'
    )
  );

create policy "Creators delete cards of own unapproved decks"
  on public.catalog_cards
  for delete
  to authenticated
  using (
    exists (
      select 1
      from public.catalog_decks d
      where d.slug = catalog_cards.deck_slug
        and d.author_id = (select auth.uid())
        and d.is_official = false
        and d.status in ('pending', 'rejected')
    )
  );

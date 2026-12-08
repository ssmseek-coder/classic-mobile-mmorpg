-- ASGARD server-operated bot registry.
-- Bots are not Auth users and never occupy public.characters or public.inventory.
create table if not exists public.bot_registry (
  id text primary key check (id ~ '^bot:[a-z0-9:_-]{3,80}$'),
  name text not null check (char_length(name) between 3 and 20),
  zone text not null default 'moradon' check (zone = 'moradon'),
  channel smallint not null default 1 check (channel between 1 and 16),
  role text not null default 'town' check (role in ('town', 'patrol', 'farm', 'pk', 'priest')),
  enabled boolean not null default false,
  nation smallint not null check (nation in (1, 2)),
  race smallint not null check (race between 1 and 14),
  cls smallint not null check (cls between 1 and 15),
  level smallint not null default 1 check (level between 1 and 80),
  face smallint not null default 0 check (face between 0 and 7),
  hair smallint not null default 0 check (hair between 0 and 6),
  sr integer,
  gear jsonb not null default '[]'::jsonb check (jsonb_typeof(gear) = 'array'),
  origin_x real not null default 760,
  origin_y real not null default 0,
  origin_z real not null default 560,
  radius real not null default 12 check (radius between 2 and 80),
  speed real not null default 0.2 check (speed between 0.05 and 1.5),
  phase double precision not null default 0,
  state jsonb not null default '{}'::jsonb check (jsonb_typeof(state) = 'object'),
  last_tick timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists bot_registry_active_zone_idx
  on public.bot_registry (zone, channel) where enabled = true;

alter table public.bot_registry enable row level security;
revoke all on table public.bot_registry from public, anon, authenticated;
grant all on table public.bot_registry to service_role;

comment on table public.bot_registry is
  'Server-managed visual ASGARD player bots. No fake Auth users or characters rows.';

-- Premium Garage: brands, car_models, profiles.car_model_id
-- Run in Supabase SQL Editor if not using migrations.

-- BRANDS (markalar)
create table if not exists public.brands (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  logo_url text,
  created_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.brands enable row level security;

create policy "Public read brands"
  on public.brands for select using (true);

-- CAR_MODELS (modeller; "model" reserved word için car_models)
create table if not exists public.car_models (
  id uuid primary key default gen_random_uuid(),
  brand_id uuid not null references public.brands (id) on delete cascade,
  name text not null,
  image_url text,
  created_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.car_models enable row level security;

create policy "Public read car_models"
  on public.car_models for select using (true);

-- PROFILES: seçili aracı göstermek için car_model_id
alter table public.profiles
  add column if not exists car_model_id uuid references public.car_models (id) on delete set null;

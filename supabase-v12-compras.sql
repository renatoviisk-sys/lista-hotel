-- v12: COMPRAS (peças e materiais de manutenção), ligadas ao reparo e ao apto
create table if not exists public.compras (
  id             bigint generated always as identity primary key,
  item           text not null,
  qtd            integer not null default 1,
  hotel          text,
  apt            text,
  manutencao_id  bigint references public.manutencoes(id) on delete set null,
  obs            text,
  pedido_por     text,
  pedido_em      date not null default current_date,
  comprado_por   text,
  comprado_em    date,
  criado_em      timestamptz not null default now()
);
create index if not exists compras_pendentes_idx on public.compras (comprado_em, manutencao_id);
alter table public.compras enable row level security;
drop policy if exists equipe_tudo on public.compras;
create policy equipe_tudo on public.compras for all to authenticated
  using (public.e_aprovado()) with check (public.e_aprovado());
do $$ begin
  begin alter publication supabase_realtime add table public.compras; exception when duplicate_object then null; end;
end $$;
select count(*) as compras from public.compras;

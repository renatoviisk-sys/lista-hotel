-- v10: reservas manuais (overbooking etc.) e troca in-house configurável
create table if not exists public.reservas_manuais (
  id         bigint generated always as identity primary key,
  hotel      text not null,
  apt        text not null,
  entrada    date not null,
  saida      date not null,
  hospede    text,
  pessoas    integer,
  obs        text,
  criado_por text,
  cancelada  boolean not null default false,
  criado_em  timestamptz not null default now()
);
alter table public.reservas_manuais enable row level security;
drop policy if exists anon_all_reservas on public.reservas_manuais;
create policy anon_all_reservas on public.reservas_manuais for all to anon using (true) with check (true);
do $$ begin
  begin alter publication supabase_realtime add table public.reservas_manuais; exception when duplicate_object then null; end;
end $$;
-- chegada criada por uma reserva manual (para poder desfazer ao cancelar)
alter table public.entradas add column if not exists reserva_id bigint;
-- troca in-house a cada N dias
insert into public.config (chave, valor) values ('troca_inhouse_dias', 2)
  on conflict (chave) do update set valor = excluded.valor;
select (select count(*) from public.reservas_manuais) reservas,
       (select valor from public.config where chave='troca_inhouse_dias') dias_inhouse;

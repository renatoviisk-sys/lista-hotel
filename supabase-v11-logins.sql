-- v11: LOGIN INDIVIDUAL + financeiro só para gerente/dono
-- Papéis: dono (Renato: vê tudo e cria usuários), gerente (vê tudo), equipe (sem financeiro).
-- Antes de rodar: em Authentication > Sign In / Providers > Email, desligar "Confirm email".
-- Depois de rodar: o primeiro usuário criado no sistema vira o dono.

create extension if not exists pgcrypto with schema extensions;

-- ── PERFIS ───────────────────────────────────────────────────────────────────
create table if not exists public.perfis (
  user_id   uuid primary key references auth.users(id) on delete cascade,
  usuario   text unique,
  nome      text,
  papel     text not null default 'equipe' check (papel in ('dono','gerente','equipe')),
  aprovado  boolean not null default false,
  criado_em timestamptz not null default now()
);
alter table public.perfis enable row level security;

create or replace function public.meu_papel() returns text
language sql stable security definer set search_path = public as $$
  select papel from public.perfis where user_id = auth.uid() and aprovado
$$;
create or replace function public.e_aprovado() returns boolean
language sql stable security definer set search_path = public as $$
  select public.meu_papel() is not null
$$;
create or replace function public.e_gerente() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.meu_papel() in ('gerente','dono'), false)
$$;
create or replace function public.e_dono() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.meu_papel() = 'dono', false)
$$;
create or replace function public.existe_dono() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.perfis where papel = 'dono' and aprovado)
$$;

-- conta nova ganha perfil: a primeira vira dono; as outras entram bloqueadas até o dono liberar
create or replace function public.novo_usuario() returns trigger
language plpgsql security definer set search_path = public as $$
declare tem_dono boolean;
begin
  select public.existe_dono() into tem_dono;
  insert into public.perfis (user_id, usuario, nome, papel, aprovado)
  values (new.id, split_part(new.email, '@', 1),
          coalesce(new.raw_user_meta_data->>'nome', split_part(new.email, '@', 1)),
          case when tem_dono then 'equipe' else 'dono' end,
          not tem_dono)
  on conflict (user_id) do nothing;
  return new;
end $$;
drop trigger if exists ao_criar_usuario on auth.users;
create trigger ao_criar_usuario after insert on auth.users
  for each row execute function public.novo_usuario();

drop policy if exists perfis_ler on public.perfis;
create policy perfis_ler on public.perfis for select to authenticated
  using (user_id = auth.uid() or public.e_dono());
drop policy if exists perfis_dono on public.perfis;
create policy perfis_dono on public.perfis for update to authenticated
  using (public.e_dono()) with check (public.e_dono());

-- dono troca senha e exclui usuários
create or replace function public.admin_definir_senha(uid uuid, senha text) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin
  if not public.e_dono() then raise exception 'Só o dono pode fazer isso'; end if;
  if length(coalesce(senha,'')) < 6 then raise exception 'A senha precisa ter pelo menos 6 caracteres'; end if;
  update auth.users set encrypted_password = extensions.crypt(senha, extensions.gen_salt('bf')) where id = uid;
end $$;
create or replace function public.admin_excluir_usuario(uid uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.e_dono() then raise exception 'Só o dono pode fazer isso'; end if;
  if uid = auth.uid() then raise exception 'Você não pode excluir a si mesmo'; end if;
  delete from auth.users where id = uid;
end $$;

-- ── TRAVAS (RLS) ─────────────────────────────────────────────────────────────
-- tira todas as permissões antigas "anon" e põe: só quem está logado e liberado
do $$
declare r record; t text;
begin
  for r in select schemaname, tablename, policyname from pg_policies
           where schemaname = 'public' and tablename <> 'perfis' loop
    execute format('drop policy %I on %I.%I', r.policyname, r.schemaname, r.tablename);
  end loop;
  for t in select tablename from pg_tables where schemaname = 'public'
           and tablename not in ('perfis','config','ajustes_mes','registro_acoes','hoteis','aptos','config_texto') loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy equipe_tudo on public.%I for all to authenticated using (public.e_aprovado()) with check (public.e_aprovado())', t);
  end loop;
end $$;

-- preços: a equipe só enxerga as configurações de operação
create policy config_ler on public.config for select to authenticated
  using (public.e_gerente() or (public.e_aprovado() and chave in ('papel_minimo','troca_inhouse_dias')));
create policy config_gravar on public.config for all to authenticated
  using (public.e_gerente()) with check (public.e_gerente());
-- ajustes do fechamento: só gerente/dono
create policy ajustes_gerente on public.ajustes_mes for all to authenticated
  using (public.e_gerente()) with check (public.e_gerente());
-- histórico de ações: todos registram, só gerente/dono lê
create policy acoes_inserir on public.registro_acoes for insert to authenticated with check (public.e_aprovado());
create policy acoes_ler on public.registro_acoes for select to authenticated using (public.e_gerente());
-- cadastro de hotéis/aptos e PIN: todos leem, só gerente/dono altera
create policy hoteis_ler on public.hoteis for select to authenticated using (public.e_aprovado());
create policy hoteis_gravar on public.hoteis for all to authenticated using (public.e_gerente()) with check (public.e_gerente());
create policy aptos_ler on public.aptos for select to authenticated using (public.e_aprovado());
create policy aptos_gravar on public.aptos for all to authenticated using (public.e_gerente()) with check (public.e_gerente());
create policy cfgtxt_ler on public.config_texto for select to authenticated using (public.e_aprovado());
create policy cfgtxt_gravar on public.config_texto for all to authenticated using (public.e_gerente()) with check (public.e_gerente());

-- fotos (reparos e enxoval): só logados enviam e apagam; as imagens continuam abrindo pelo link
do $$
declare r record;
begin
  for r in select policyname from pg_policies where schemaname = 'storage' and tablename = 'objects'
           and (coalesce(qual,'') || coalesce(with_check,'')) ~ '(reparos|enxoval)' loop
    execute format('drop policy %I on storage.objects', r.policyname);
  end loop;
end $$;
create policy fotos_ler on storage.objects for select using (bucket_id in ('reparos','enxoval'));
create policy fotos_enviar on storage.objects for insert to authenticated
  with check (bucket_id in ('reparos','enxoval') and public.e_aprovado());
create policy fotos_alterar on storage.objects for update to authenticated
  using (bucket_id in ('reparos','enxoval') and public.e_aprovado());
create policy fotos_apagar on storage.objects for delete to authenticated
  using (bucket_id in ('reparos','enxoval') and public.e_aprovado());

-- funções do sistema: só para quem está logado
do $$
declare r record;
begin
  for r in select p.oid::regprocedure as f from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.prokind = 'f' loop
    execute format('revoke execute on function %s from public, anon', r.f);
    execute format('grant execute on function %s to authenticated', r.f);
  end loop;
end $$;
grant execute on function public.existe_dono() to anon;

select (select count(*) from public.perfis) perfis,
       public.existe_dono() tem_dono,
       (select count(*) from pg_policies where schemaname = 'public') regras;

-- v13: DESEMPENHO das travas de login
-- Com "public.e_aprovado()" direto na regra, o banco conferia o usuário linha por linha.
-- Com "(select public.e_aprovado())" ele confere uma vez só por consulta.
do $$
declare r record; t text;
begin
  for r in select tablename, policyname from pg_policies where schemaname = 'public' loop
    execute format('drop policy %I on public.%I', r.policyname, r.tablename);
  end loop;
  for t in select tablename from pg_tables where schemaname = 'public'
           and tablename not in ('perfis','config','ajustes_mes','registro_acoes','hoteis','aptos','config_texto') loop
    execute format('create policy equipe_tudo on public.%I for all to authenticated using ((select public.e_aprovado())) with check ((select public.e_aprovado()))', t);
  end loop;
end $$;

create policy perfis_ler on public.perfis for select to authenticated
  using (user_id = (select auth.uid()) or (select public.e_dono()));
create policy perfis_dono on public.perfis for update to authenticated
  using ((select public.e_dono())) with check ((select public.e_dono()));

create policy config_ler on public.config for select to authenticated
  using ((select public.e_gerente()) or ((select public.e_aprovado()) and chave in ('papel_minimo','troca_inhouse_dias')));
create policy config_gravar on public.config for all to authenticated
  using ((select public.e_gerente())) with check ((select public.e_gerente()));
create policy ajustes_gerente on public.ajustes_mes for all to authenticated
  using ((select public.e_gerente())) with check ((select public.e_gerente()));
create policy acoes_inserir on public.registro_acoes for insert to authenticated with check ((select public.e_aprovado()));
create policy acoes_ler on public.registro_acoes for select to authenticated using ((select public.e_gerente()));
create policy hoteis_ler on public.hoteis for select to authenticated using ((select public.e_aprovado()));
create policy hoteis_gravar on public.hoteis for all to authenticated using ((select public.e_gerente())) with check ((select public.e_gerente()));
create policy aptos_ler on public.aptos for select to authenticated using ((select public.e_aprovado()));
create policy aptos_gravar on public.aptos for all to authenticated using ((select public.e_gerente())) with check ((select public.e_gerente()));
create policy cfgtxt_ler on public.config_texto for select to authenticated using ((select public.e_aprovado()));
create policy cfgtxt_gravar on public.config_texto for all to authenticated using ((select public.e_gerente())) with check ((select public.e_gerente()));

drop policy if exists fotos_enviar on storage.objects;
drop policy if exists fotos_alterar on storage.objects;
drop policy if exists fotos_apagar on storage.objects;
create policy fotos_enviar on storage.objects for insert to authenticated
  with check (bucket_id in ('reparos','enxoval') and (select public.e_aprovado()));
create policy fotos_alterar on storage.objects for update to authenticated
  using (bucket_id in ('reparos','enxoval') and (select public.e_aprovado()));
create policy fotos_apagar on storage.objects for delete to authenticated
  using (bucket_id in ('reparos','enxoval') and (select public.e_aprovado()));

-- índices para as buscas por dia (Lavanderia, Lista do Dia)
create index if not exists trocas_dia_idx on public.trocas (dia);
create index if not exists limpezas_dia_idx on public.limpezas (dia);
create index if not exists entradas_dia_idx on public.entradas (dia);

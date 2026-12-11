-- v15: cadastro (hotéis, aptos, preços e PIN) só o dono altera; gerente continua lendo
drop policy if exists config_gravar on public.config;
create policy config_gravar on public.config for all to authenticated
  using ((select public.e_dono())) with check ((select public.e_dono()));
drop policy if exists hoteis_gravar on public.hoteis;
create policy hoteis_gravar on public.hoteis for all to authenticated
  using ((select public.e_dono())) with check ((select public.e_dono()));
drop policy if exists aptos_gravar on public.aptos;
create policy aptos_gravar on public.aptos for all to authenticated
  using ((select public.e_dono())) with check ((select public.e_dono()));
drop policy if exists cfgtxt_gravar on public.config_texto;
create policy cfgtxt_gravar on public.config_texto for all to authenticated
  using ((select public.e_dono())) with check ((select public.e_dono()));
select string_agg(tablename||':'||policyname, ', ') from pg_policies where policyname like '%gravar%';

-- primeira contagem de controles (TV/ar): qualquer usuário liberado grava, só se ainda não houver número
create or replace function public.definir_controles(p_hotel text, p_apt text, p_tv integer, p_ar integer) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.e_aprovado() then raise exception 'Sem acesso'; end if;
  update public.aptos set
    controles_tv = case when controles_tv is null and p_tv is not null then p_tv else controles_tv end,
    controles_ar = case when controles_ar is null and p_ar is not null then p_ar else controles_ar end
  where hotel = p_hotel and apt = p_apt;
end $$;
revoke execute on function public.definir_controles(text,text,integer,integer) from public, anon;
grant execute on function public.definir_controles(text,text,integer,integer) to authenticated;

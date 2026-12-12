-- v16: lâmpadas por apto (total cadastrado) e correção do total de controles/lâmpadas pelo próprio apto
alter table public.aptos add column if not exists lampadas integer;

-- grava o total de um item do apto. Sem p_forcar: só a primeira vez (cadastro). Com p_forcar: correção.
create or replace function public.definir_total_apto(p_hotel text, p_apt text, p_campo text, p_valor integer, p_forcar boolean default false)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.e_aprovado() then raise exception 'Sem acesso'; end if;
  if p_campo not in ('controles_tv','controles_ar','lampadas') then raise exception 'Campo inválido'; end if;
  if p_valor is null or p_valor < 0 or p_valor > 99 then raise exception 'Quantidade inválida'; end if;
  execute format('update public.aptos set %I = $1 where hotel = $2 and apt = $3 and ($4 or %I is null)', p_campo, p_campo)
    using p_valor, p_hotel, p_apt, p_forcar;
end $$;
revoke execute on function public.definir_total_apto(text,text,text,integer,boolean) from public, anon;
grant execute on function public.definir_total_apto(text,text,text,integer,boolean) to authenticated;
select count(*) filter (where lampadas is not null) as aptos_com_lampadas from public.aptos;

-- v14: tipo de apto "3 de solteiro" (3s)
do $$
declare r record;
begin
  for r in select conname from pg_constraint
           where conrelid = 'public.aptos'::regclass and contype = 'c' and pg_get_constraintdef(oid) ilike '%config%' loop
    execute format('alter table public.aptos drop constraint %I', r.conname);
  end loop;
end $$;
alter table public.aptos add constraint aptos_config_check check (config in ('c','2s','3s','cs'));
select pg_get_constraintdef(oid) from pg_constraint where conname = 'aptos_config_check';

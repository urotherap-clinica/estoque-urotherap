-- =====================================================================
--  ATUALIZAÇÃO 12: registrar quem cancelou cada procedimento (e quando)
--  Para quem já rodou até a atualização 11: SQL Editor > colar > Run.
-- =====================================================================
set search_path = public, extensions;

alter table procedimentos add column if not exists cancelado_por_nome text;
alter table procedimentos add column if not exists cancelado_em timestamptz;

create or replace function cancelar_procedimento(p_usuario uuid, p_pin text, p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  v := _checar(p_usuario, p_pin); if v is not null then return v; end if;
  update procedimentos set status = 'cancelado', cancelado_por_nome = current_setting('app.usuario_nome', true), cancelado_em = now(), atualizado_em = now()
  where id = p_id and status = 'aberto';
  if not found then return jsonb_build_object('ok', false, 'erro', 'Só procedimentos em andamento podem ser cancelados.'); end if;
  return jsonb_build_object('ok', true);
end $$;

-- procedimentos já cancelados: recupera quem cancelou a partir da auditoria, quando houver registro
update procedimentos p set cancelado_por_nome = a.usuario_nome, cancelado_em = a.criado_em
from (select distinct on (registro_id) registro_id, usuario_nome, criado_em from auditoria
      where tabela = 'procedimentos' and acao = 'UPDATE' and depois->>'status' = 'cancelado' and coalesce(antes->>'status','') <> 'cancelado'
      order by registro_id, criado_em) a
where p.status = 'cancelado' and p.cancelado_por_nome is null and a.registro_id = p.id::text;

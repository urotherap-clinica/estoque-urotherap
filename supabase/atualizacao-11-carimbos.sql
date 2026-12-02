-- =====================================================================
--  ATUALIZAÇÃO 11: carimbos com assinatura para o demonstrativo
--   • Carimbo do médico responsável e carimbo da clínica (imagens PNG)
--   • Só o administrador vê, envia, troca ou remove os carimbos
--  Para quem já rodou até a atualização 10: SQL Editor > colar > Run.
-- =====================================================================
set search_path = public, extensions;

create table if not exists carimbos (
  tipo text primary key check (tipo in ('medico', 'clinica')),
  imagem text not null,                 -- data URL da imagem PNG (fundo transparente)
  atualizado_em timestamptz not null default now(),
  atualizado_por text
);
alter table carimbos enable row level security;
revoke all on carimbos from anon, authenticated;   -- leitura e gravação só pelas funções abaixo

create or replace function ler_carimbos(p_usuario uuid, p_pin text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  v := _checar(p_usuario, p_pin, true); if v is not null then return v; end if;
  return jsonb_build_object('ok', true, 'dados', coalesce((select jsonb_object_agg(tipo, jsonb_build_object(
    'imagem', imagem, 'atualizado_em', atualizado_em, 'atualizado_por', atualizado_por)) from carimbos), '{}'::jsonb));
end $$;

create or replace function salvar_carimbo(p_usuario uuid, p_pin text, p_tipo text, p_imagem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  v := _checar(p_usuario, p_pin, true); if v is not null then return v; end if;
  if p_tipo not in ('medico', 'clinica') then return jsonb_build_object('ok', false, 'erro', 'Tipo de carimbo inválido.'); end if;
  if coalesce(p_imagem, '') = '' then
    delete from carimbos where tipo = p_tipo;
    insert into auditoria (usuario_id, usuario_nome, acao, tabela, registro_id, antes, depois)
    values (p_usuario, current_setting('app.usuario_nome', true), 'DELETE', 'carimbos', p_tipo, null, null);
    return jsonb_build_object('ok', true);
  end if;
  if p_imagem !~ '^data:image/png;base64,' then return jsonb_build_object('ok', false, 'erro', 'Envie a imagem do carimbo em PNG.'); end if;
  if length(p_imagem) > 1500000 then return jsonb_build_object('ok', false, 'erro', 'A imagem do carimbo é grande demais.'); end if;
  insert into carimbos (tipo, imagem, atualizado_em, atualizado_por)
  values (p_tipo, p_imagem, now(), current_setting('app.usuario_nome', true))
  on conflict (tipo) do update set imagem = excluded.imagem, atualizado_em = now(), atualizado_por = excluded.atualizado_por;
  insert into auditoria (usuario_id, usuario_nome, acao, tabela, registro_id, antes, depois)
  values (p_usuario, current_setting('app.usuario_nome', true), 'UPDATE', 'carimbos', p_tipo, null, jsonb_build_object('carimbo', p_tipo));
  return jsonb_build_object('ok', true);
end $$;

grant execute on function ler_carimbos(uuid, text), salvar_carimbo(uuid, text, text, text) to anon, authenticated;

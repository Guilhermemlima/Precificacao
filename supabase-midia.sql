-- ============================================================
--  Precifica 3D → Loja Moldarte 3D
--  Vídeo das peças e galeria de trabalhos feitos.
--
--  Rode este arquivo UMA VEZ no SQL Editor do seu projeto,
--  DEPOIS do supabase-loja.sql.
--  (Supabase → SQL Editor → New query → cole tudo → Run)
-- ============================================================

-- ------------------------------------------------------------
--  Por que um balde novo, e não o mesmo das fotos
--
--  O balde 'loja' aceita no máximo 5 MB e só imagem. Isso não é
--  descuido: foto de produto acima disso só serve para deixar a
--  página lenta, e o limite é o que impede uma foto de 12 MB de
--  entrar sem ninguém perceber.
--
--  Vídeo tem outra natureza — dez segundos de peça girando na mão
--  já passa de 5 MB. Afrouxar o balde das fotos para caber vídeo
--  tiraria a trava das fotos também. Por isso o vídeo tem o seu
--  próprio balde, com o seu próprio limite.
-- ------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'midia',
  'midia',
  true,
  31457280,                                  -- 30 MB por arquivo
  array[
    'video/mp4',
    'video/webm',
    'video/quicktime',                       -- o .mov que o iPhone grava
    'image/jpeg','image/png','image/webp'    -- as fotos da galeria de trabalhos
  ]
)
on conflict (id) do update
  set public = true,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Qualquer pessoa vê (é material de vitrine, público por natureza).
drop policy if exists "midia da loja e publica" on storage.objects;
create policy "midia da loja e publica" on storage.objects
  for select
  to anon, authenticated
  using (bucket_id = 'midia');

-- Escrever, trocar e apagar: só o dono, e só dentro da própria pasta.
-- O caminho é <id-do-usuario>/videos/<arquivo>, então a primeira pasta
-- precisa bater com quem está logado.
drop policy if exists "dono envia midia" on storage.objects;
create policy "dono envia midia" on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'midia'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "dono troca midia" on storage.objects;
create policy "dono troca midia" on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'midia'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "dono apaga midia" on storage.objects;
create policy "dono apaga midia" on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'midia'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- ------------------------------------------------------------
--  A galeria de trabalhos
--
--  A página de brindes precisa mostrar peça feita de verdade: é o
--  que responde "vocês já fizeram isso antes?" sem precisar de
--  palavra nenhuma. Mas essas peças não são produtos à venda — elas
--  foram de um cliente, com a marca dele, e não entram no catálogo.
--
--  Então ela é um documento só (colecao='galeria', uma linha),
--  com a lista de fotos e vídeos e a legenda de cada um. O conteúdo
--  é endereço de arquivo público e texto que você escreveu para ser
--  lido por estranhos: não há nada ali que não seja para aparecer.
--
--  A regra abaixo é a mesma do supabase-loja.sql com a galeria
--  incluída. Está nos dois arquivos de propósito: rodar qualquer um
--  dos dois, em qualquer ordem, deixa a permissão certa.
-- ------------------------------------------------------------

drop policy if exists "loja e publica" on public.dados;
create policy "loja e publica" on public.dados
  for select
  to anon, authenticated
  using (colecao in ('loja', 'galeria') and not apagado);

comment on policy "loja e publica" on public.dados is
  'Leitura sem login apenas dos produtos publicados na loja e da galeria de trabalhos. Nenhuma outra colecao e exposta.';

-- ------------------------------------------------------------
--  Conferência
-- ------------------------------------------------------------

-- 1) O balde existe com o limite e os tipos certos?
select id, public, file_size_limit, allowed_mime_types
from storage.buckets
where id in ('loja', 'midia');

-- 2) A galeria está liberada para leitura pública?
select polname, pg_get_expr(polqual, polrelid) as regra
from pg_policy
where polname = 'loja e publica';

-- 3) O que a galeria tem hoje (vazia até você cadastrar no Precifica):
select id, jsonb_array_length(coalesce(conteudo->'itens', '[]'::jsonb)) as itens
from public.dados
where colecao = 'galeria' and not apagado;

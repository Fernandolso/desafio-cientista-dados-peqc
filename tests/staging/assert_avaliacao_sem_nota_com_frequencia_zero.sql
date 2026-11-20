-- Regra: aluno com 0% de frequência no bimestre não deveria ter nota lançada.
-- Quem não compareceu a nenhuma aula não fez avaliação.
--
-- Por que importa: nota com frequência zero indica lançamento em lote, aluno
-- trocado ou frequência não registrada. As duas leituras afetam políticas
-- diferentes (desempenho e absenteísmo), então o caso precisa ir para a área
-- de negócio, e não ser "corrigido" no pipeline.
--
-- Severidade warn: hoje há 4 casos em 221 mil linhas. Não justifica parar o
-- pipeline, mas precisam ficar visíveis a cada execução.
{{ config(severity='warn') }}

select
    id_aluno,
    id_turma,
    bimestre,
    percentual_frequencia_bimestre,
    nota_lingua_portuguesa,
    nota_ciencias,
    nota_lingua_estrangeira,
    nota_matematica
from {{ ref('stg_educacao__avaliacao') }}
where percentual_frequencia_bimestre = 0
  and (
      nota_lingua_portuguesa is not null
      or nota_ciencias is not null
      or nota_lingua_estrangeira is not null
      or nota_matematica is not null
  )

-- ATENÇÃO, FONTE DE COMPARAÇÃO: este model usa o registro mensal da tabela
-- `frequencia`, que veio com ERRO DE FÓRMULA na origem (falta o fator 100; ver
-- macro corrigir_percentual_frequencia). O valor foi reconstruído por hipótese,
-- cobre só até julho e não se correlaciona com a frequência do boletim. A fonte
-- RECOMENDADA para decisões é a `avaliacao` (int_educacao__frequencia_bimestral_aluno).
--
-- Frequência do aluno por escola e período de apuração (mês), pelo registro mensal.
-- Grão: 1 linha por aluno x escola x período.
--
-- Por que este passo existe: a fonte tem 1 linha por disciplina e, às vezes,
-- por turma (8% dos alunos aparecem em mais de uma turma). Antes de calcular a
-- média anual, colapsamos para "quanto o aluno frequentou aquela escola naquele
-- período", com peso igual para as 4 disciplinas.
--
-- Premissas:
--   * A escola vem da própria linha de frequência, NÃO da tabela de turma: na EDA
--     o par aluno+turma da frequência quase nunca coincide com o vínculo
--     aluno-turma, e a escola deduzida pela turma discorda da escola registrada
--     na frequência em 99,7% dos casos.
--   * Registros impossíveis (faltas > dias letivos) são excluídos da média, não
--     zerados: zerar inventaria absenteísmo que não aconteceu.
--   * Aluno em 2 escolas no mesmo período (transferência no meio do mês) gera
--     uma linha por escola; cada escola responde pelo período em que teve o aluno.

with frequencia as (

    select *
    from {{ ref('stg_educacao__frequencia') }}
    where percentual_frequencia is not null

),

agregado as (

    select
        id_aluno,
        id_escola,
        data_inicio_periodo,
        max(data_fim_periodo) as data_fim_periodo,
        max(dias_corridos_periodo) as dias_corridos_periodo,
        avg(percentual_frequencia) as percentual_frequencia_periodo,
        count(*) as qtd_registros,
        count(distinct codigo_disciplina) as qtd_disciplinas,
        count(distinct id_turma) as qtd_turmas
    from frequencia
    group by id_aluno, id_escola, data_inicio_periodo

)

select * from agregado

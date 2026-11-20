-- ATENÇÃO, FONTE DE COMPARAÇÃO: este model usa o registro mensal da tabela
-- `frequencia`, que veio com ERRO DE FÓRMULA na origem (falta o fator 100; ver
-- macro corrigir_percentual_frequencia). O valor foi reconstruído por hipótese,
-- cobre só até julho e não se correlaciona com a frequência do boletim. A fonte
-- RECOMENDADA para decisões é a `avaliacao` (int_educacao__frequencia_bimestral_aluno).
--
-- Frequência anual do aluno em cada escola pelo registro mensal, com classificação
-- de absenteísmo.
-- Grão: 1 linha por aluno x escola no ano letivo.
--
-- Combina 3 fontes: frequência (métrica), aluno (faixa etária) e escola (bairro).
--
-- Decisões:
--   * Média ponderada pelos dias corridos de cada período: os períodos da fonte
--     têm tamanhos diferentes (de 3 a 31 dias). Média simples daria a 9 dias de
--     maio o mesmo peso de um mês inteiro. Dias corridos são uma aproximação dos
--     dias letivos, que a fonte não informa.
--   * Elegibilidade: o aluno só entra no denominador da taxa com pelo menos
--     var('min_dias_observados') dias apurados. Quem chegou na última semana
--     teria uma média instável, que distorceria a taxa da escola.
--   * Joins:
--       - aluno: LEFT JOIN. Frequência sem cadastro não deve sumir da contagem
--         da escola; a faixa vira 'nao_informada'. Hoje não há órfãos (teste de
--         relationships em staging), então o LEFT é uma proteção.
--       - escola: LEFT JOIN pelo mesmo motivo; um órfão fica com bairro nulo e é
--         barrado pelo not_null do schema, em vez de desaparecer em silêncio
--         com um INNER JOIN.

with periodos as (

    select * from {{ ref('int_educacao__frequencia_mensal_aluno_periodo') }}

),

alunos as (

    select * from {{ ref('stg_educacao__aluno') }}

),

escolas as (

    select * from {{ ref('stg_educacao__escola') }}

),

frequencia_anual as (

    select
        id_aluno,
        id_escola,
        sum(percentual_frequencia_periodo * dias_corridos_periodo)
            / sum(dias_corridos_periodo) as percentual_frequencia_anual,
        sum(dias_corridos_periodo) as dias_observados,
        count(*) as qtd_periodos,
        min(data_inicio_periodo) as data_primeiro_periodo,
        max(data_fim_periodo) as data_ultimo_periodo
    from periodos
    group by id_aluno, id_escola

),

final as (

    select
        frequencia_anual.id_aluno,
        frequencia_anual.id_escola,
        escolas.id_bairro_escola,
        coalesce(alunos.faixa_etaria, 'nao_informada') as faixa_etaria,
        alunos.ordem_faixa_etaria,
        frequencia_anual.percentual_frequencia_anual,
        frequencia_anual.dias_observados,
        frequencia_anual.qtd_periodos,
        frequencia_anual.data_primeiro_periodo,
        frequencia_anual.data_ultimo_periodo,
        frequencia_anual.dias_observados >= {{ var('min_dias_observados') }}
            as flag_elegivel_taxa,
        (
            frequencia_anual.dias_observados >= {{ var('min_dias_observados') }}
            and frequencia_anual.percentual_frequencia_anual
                < {{ var('limiar_absenteismo_cronico') }}
        ) as flag_absenteismo_cronico
    from frequencia_anual
    left join alunos
        on frequencia_anual.id_aluno = alunos.id_aluno
    left join escolas
        on frequencia_anual.id_escola = escolas.id_escola

)

select * from final

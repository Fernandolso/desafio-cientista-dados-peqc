-- FONTE PRINCIPAL de frequência: o boletim (tabela `avaliacao`).
-- Grão: 1 linha por aluno com frequência bimestral preenchida.
--
-- Por que é a fonte principal (detalhes no README, "Fontes de frequência"):
--   * Já vem em percentual de 0 a 100. O registro mensal (`frequencia`) veio com
--     erro de fórmula e só pôde ser reconstruído por hipótese.
--   * Cobre os 4 bimestres. O registro mensal praticamente acaba em julho.
--   * Preserva o padrão esperado por idade (creche e pré-escola com mais
--     faltas); no registro mensal esse padrão desaparece.
--
-- Decisões:
--   * Frequência anual = média simples dos bimestres. Os bimestres têm tamanho
--     parecido e a fonte não informa dias letivos, então pesos iguais.
--   * Aluno em mais de uma turma no mesmo bimestre (538 casos): primeiro faz a
--     média das turmas dentro do bimestre, para cada bimestre valer o mesmo.
--   * Bimestre com frequência nula fica fora da média (não vira zero).
--   * Elegível com var('min_bimestres_observados') bimestre(s): um bimestre já
--     cobre cerca de 2 meses de aula, o suficiente para uma média estável.
--   * Escola: LEFT JOIN com a escola principal. Aluno sem registro mensal fica
--     com escola nula (visível e monitorado por teste), em vez de sumir.

with avaliacoes as (

    select *
    from {{ ref('stg_educacao__avaliacao') }}
    where percentual_frequencia_bimestre is not null

),

por_bimestre as (

    select
        id_aluno,
        bimestre,
        avg(percentual_frequencia_bimestre) as percentual_frequencia_bimestre
    from avaliacoes
    group by id_aluno, bimestre

),

anual as (

    select
        id_aluno,
        avg(percentual_frequencia_bimestre) as percentual_frequencia_anual,
        count(*) as qtd_bimestres,
        min(bimestre) as primeiro_bimestre,
        max(bimestre) as ultimo_bimestre
    from por_bimestre
    group by id_aluno

),

escola_principal as (

    select * from {{ ref('int_educacao__escola_principal_aluno') }}

),

alunos as (

    select * from {{ ref('stg_educacao__aluno') }}

),

final as (

    select
        anual.id_aluno,
        escola_principal.id_escola,
        escola_principal.id_bairro_escola,
        coalesce(alunos.faixa_etaria, 'nao_informada') as faixa_etaria,
        alunos.ordem_faixa_etaria,
        anual.percentual_frequencia_anual,
        anual.qtd_bimestres,
        anual.primeiro_bimestre,
        anual.ultimo_bimestre,
        anual.qtd_bimestres >= {{ var('min_bimestres_observados') }}
            as flag_elegivel_taxa,
        (
            anual.qtd_bimestres >= {{ var('min_bimestres_observados') }}
            and anual.percentual_frequencia_anual
                < {{ var('limiar_absenteismo_cronico') }}
        ) as flag_absenteismo_cronico
    from anual
    left join escola_principal
        on anual.id_aluno = escola_principal.id_aluno
    left join alunos
        on anual.id_aluno = alunos.id_aluno

)

select * from final

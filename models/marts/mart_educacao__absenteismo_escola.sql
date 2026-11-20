-- Absenteísmo crônico por escola no ano letivo.
-- Pergunta: quais escolas têm a maior proporção de alunos com frequência anual
-- abaixo de 75%?
-- Grão: 1 linha por escola com frequência em alguma das duas fontes.
--
-- DUAS FONTES, UMA RECOMENDADA (ver README, "Fontes de frequência"):
--   * Colunas principais e ranking: boletim (`avaliacao`), a fonte RECOMENDADA.
--     Aluno contado na sua escola principal.
--   * Colunas `*_registro_mensal`: registro mensal (`frequencia`), que veio com
--     ERRO DE FÓRMULA na origem e foi reconstruído por hipótese. Ficam só para
--     comparação: uma escola no topo pelas duas fontes é um sinal mais robusto.
--   * `diferenca_taxas_pp` mostra o tamanho da divergência em cada escola.
--
-- Decisões:
--   * As taxas são calculadas a partir dos alunos, nunca como média de taxas:
--     média de taxas daria a uma escola de 12 alunos o peso de uma de 700.
--   * Escolas com menos de var('min_alunos_ranking') alunos elegíveis recebem
--     flag e ficam fora do ranking: com 12 alunos, 1 aluno muda a taxa em 8 pontos.
--   * pct_alunos_0_5 dá contexto: creche e pré-escola têm frequência
--     estruturalmente menor (no boletim, 47% dos registros da faixa 0-5 ficam
--     abaixo de 75%), então escolas com muitas crianças pequenas tendem ao topo.

with principal as (

    select *
    from {{ ref('int_educacao__frequencia_bimestral_aluno') }}
    where id_escola is not null

),

registro_mensal as (

    select * from {{ ref('int_educacao__frequencia_mensal_aluno_escola') }}

),

escolas as (

    select * from {{ ref('stg_educacao__escola') }}

),

agregado_principal as (

    select
        id_escola,
        count(*) as qtd_alunos_com_frequencia,
        sum(case when flag_elegivel_taxa then 1 else 0 end) as qtd_alunos_elegiveis,
        sum(case when flag_absenteismo_cronico then 1 else 0 end)
            as qtd_alunos_absenteismo_cronico,
        avg(case when flag_elegivel_taxa then percentual_frequencia_anual end)
            as frequencia_media_alunos,
        sum(case when flag_elegivel_taxa and faixa_etaria = '0-5' then 1 else 0 end)
            as qtd_alunos_elegiveis_0_5
    from principal
    group by id_escola

),

agregado_registro as (

    select
        id_escola,
        sum(case when flag_elegivel_taxa then 1 else 0 end)
            as qtd_alunos_elegiveis_registro_mensal,
        sum(case when flag_absenteismo_cronico then 1 else 0 end)
            as qtd_alunos_absenteismo_cronico_registro_mensal
    from registro_mensal
    group by id_escola

),

combinado as (

    select
        escolas.id_escola,
        escolas.id_bairro_escola,
        coalesce(agregado_principal.qtd_alunos_com_frequencia, 0)
            as qtd_alunos_com_frequencia,
        coalesce(agregado_principal.qtd_alunos_elegiveis, 0) as qtd_alunos_elegiveis,
        coalesce(agregado_principal.qtd_alunos_absenteismo_cronico, 0)
            as qtd_alunos_absenteismo_cronico,
        agregado_principal.frequencia_media_alunos,
        coalesce(agregado_principal.qtd_alunos_elegiveis_0_5, 0)
            as qtd_alunos_elegiveis_0_5,
        coalesce(agregado_registro.qtd_alunos_elegiveis_registro_mensal, 0)
            as qtd_alunos_elegiveis_registro_mensal,
        coalesce(agregado_registro.qtd_alunos_absenteismo_cronico_registro_mensal, 0)
            as qtd_alunos_absenteismo_cronico_registro_mensal
    from escolas
    left join agregado_principal
        on escolas.id_escola = agregado_principal.id_escola
    left join agregado_registro
        on escolas.id_escola = agregado_registro.id_escola
    where agregado_principal.id_escola is not null
       or agregado_registro.id_escola is not null

),

taxas as (

    select
        *,
        round(100.0 * qtd_alunos_absenteismo_cronico
            / nullif(qtd_alunos_elegiveis, 0), 2) as taxa_absenteismo_cronico,
        round(100.0 * qtd_alunos_absenteismo_cronico_registro_mensal
            / nullif(qtd_alunos_elegiveis_registro_mensal, 0), 2)
            as taxa_absenteismo_cronico_registro_mensal,
        round(100.0 * qtd_alunos_elegiveis_0_5
            / nullif(qtd_alunos_elegiveis, 0), 2) as pct_alunos_0_5,
        qtd_alunos_elegiveis < {{ var('min_alunos_ranking') }} as flag_amostra_pequena
    from combinado

),

final as (

    select
        id_escola,
        id_bairro_escola,
        -- fonte principal: boletim (avaliacao)
        cast(qtd_alunos_com_frequencia as {{ dbt.type_bigint() }}) as qtd_alunos_com_frequencia,
        cast(qtd_alunos_elegiveis as {{ dbt.type_bigint() }}) as qtd_alunos_elegiveis,
        cast(qtd_alunos_absenteismo_cronico as {{ dbt.type_bigint() }})
            as qtd_alunos_absenteismo_cronico,
        cast(taxa_absenteismo_cronico as {{ type_double() }}) as taxa_absenteismo_cronico,
        cast(round(frequencia_media_alunos, 2) as {{ type_double() }}) as frequencia_media_alunos,
        cast(pct_alunos_0_5 as {{ type_double() }}) as pct_alunos_0_5,
        flag_amostra_pequena,
        case
            when not flag_amostra_pequena then
                rank() over (
                    order by
                        case when not flag_amostra_pequena then taxa_absenteismo_cronico end
                            desc nulls last
                )
        end as ranking_absenteismo,
        -- fonte de comparação: registro mensal (frequencia), com erro de fórmula
        cast(qtd_alunos_elegiveis_registro_mensal as {{ dbt.type_bigint() }})
            as qtd_alunos_elegiveis_registro_mensal,
        cast(qtd_alunos_absenteismo_cronico_registro_mensal as {{ dbt.type_bigint() }})
            as qtd_alunos_absenteismo_cronico_registro_mensal,
        cast(taxa_absenteismo_cronico_registro_mensal as {{ type_double() }})
            as taxa_absenteismo_cronico_registro_mensal,
        cast(round(taxa_absenteismo_cronico - taxa_absenteismo_cronico_registro_mensal, 2)
            as {{ type_double() }}) as diferenca_taxas_pp,
        cast({{ var('limiar_absenteismo_cronico') }} as {{ type_double() }})
            as limiar_absenteismo_utilizado
    from taxas

)

select * from final

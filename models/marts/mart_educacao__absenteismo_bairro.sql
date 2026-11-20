-- Absenteísmo crônico por bairro da escola (o recorte de "região" disponível).
-- Grão: 1 linha por bairro (hash) com escolas que têm frequência.
--
-- Mesmas duas fontes do mart de escolas: colunas principais pelo boletim
-- (`avaliacao`, RECOMENDADA) e colunas `*_registro_mensal` pelo registro mensal
-- (`frequencia`, com ERRO DE FÓRMULA na origem), só para comparação.
--
-- Agrega a partir dos alunos, e não do mart de escolas, para evitar média de
-- taxas. Na fonte principal cada aluno conta uma vez (na escola principal); no
-- registro mensal, uma vez por escola frequentada.
--
-- Limitação: o bairro é um hash e não pode ser ligado a
-- datario.dados_mestres.bairro, então não há nome, área de planejamento ou
-- população. O mart responde "quais bairros", não "onde ficam".

with principal as (

    select *
    from {{ ref('int_educacao__frequencia_bimestral_aluno') }}
    where id_escola is not null

),

registro_mensal as (

    select * from {{ ref('int_educacao__frequencia_mensal_aluno_escola') }}

),

agregado_principal as (

    select
        id_bairro_escola,
        count(distinct id_escola) as qtd_escolas,
        sum(case when flag_elegivel_taxa then 1 else 0 end) as qtd_alunos_elegiveis,
        sum(case when flag_absenteismo_cronico then 1 else 0 end)
            as qtd_alunos_absenteismo_cronico,
        avg(case when flag_elegivel_taxa then percentual_frequencia_anual end)
            as frequencia_media_alunos,
        sum(case when flag_elegivel_taxa and faixa_etaria = '0-5' then 1 else 0 end)
            as qtd_alunos_elegiveis_0_5
    from principal
    group by id_bairro_escola

),

agregado_registro as (

    select
        id_bairro_escola,
        sum(case when flag_elegivel_taxa then 1 else 0 end)
            as qtd_alunos_elegiveis_registro_mensal,
        sum(case when flag_absenteismo_cronico then 1 else 0 end)
            as qtd_alunos_absenteismo_cronico_registro_mensal
    from registro_mensal
    group by id_bairro_escola

),

combinado as (

    select
        coalesce(agregado_principal.id_bairro_escola, agregado_registro.id_bairro_escola)
            as id_bairro_escola,
        coalesce(agregado_principal.qtd_escolas, 0) as qtd_escolas,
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
    from agregado_principal
    full outer join agregado_registro
        on agregado_principal.id_bairro_escola = agregado_registro.id_bairro_escola

),

final as (

    select
        id_bairro_escola,
        cast(qtd_escolas as {{ dbt.type_bigint() }}) as qtd_escolas,
        -- fonte principal: boletim (avaliacao)
        cast(qtd_alunos_elegiveis as {{ dbt.type_bigint() }}) as qtd_alunos_elegiveis,
        cast(qtd_alunos_absenteismo_cronico as {{ dbt.type_bigint() }})
            as qtd_alunos_absenteismo_cronico,
        cast(round(100.0 * qtd_alunos_absenteismo_cronico
            / nullif(qtd_alunos_elegiveis, 0), 2) as {{ type_double() }})
            as taxa_absenteismo_cronico,
        cast(round(frequencia_media_alunos, 2) as {{ type_double() }})
            as frequencia_media_alunos,
        cast(round(100.0 * qtd_alunos_elegiveis_0_5
            / nullif(qtd_alunos_elegiveis, 0), 2) as {{ type_double() }})
            as pct_alunos_0_5,
        qtd_alunos_elegiveis < {{ var('min_alunos_ranking') }} as flag_amostra_pequena,
        -- fonte de comparação: registro mensal (frequencia), com erro de fórmula
        cast(qtd_alunos_elegiveis_registro_mensal as {{ dbt.type_bigint() }})
            as qtd_alunos_elegiveis_registro_mensal,
        cast(qtd_alunos_absenteismo_cronico_registro_mensal as {{ dbt.type_bigint() }})
            as qtd_alunos_absenteismo_cronico_registro_mensal,
        cast(round(100.0 * qtd_alunos_absenteismo_cronico_registro_mensal
            / nullif(qtd_alunos_elegiveis_registro_mensal, 0), 2) as {{ type_double() }})
            as taxa_absenteismo_cronico_registro_mensal
    from combinado

)

select
    *,
    cast(round(taxa_absenteismo_cronico - taxa_absenteismo_cronico_registro_mensal, 2)
        as {{ type_double() }}) as diferenca_taxas_pp
from final

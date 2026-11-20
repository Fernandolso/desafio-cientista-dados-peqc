-- Quanto do absenteísmo crônico está concentrado nos bairros com maior taxa?
-- Útil para decidir se a busca ativa deve ser territorial (poucos bairros
-- concentram o problema) ou difusa (o problema está espalhado pela rede).
with ordenado as (
    select
        id_bairro_escola,
        taxa_absenteismo_cronico,
        qtd_alunos_absenteismo_cronico,
        sum(qtd_alunos_absenteismo_cronico) over (
            order by taxa_absenteismo_cronico desc
            rows between unbounded preceding and current row
        ) as cronicos_acumulados,
        sum(qtd_alunos_absenteismo_cronico) over () as cronicos_total,
        row_number() over (order by taxa_absenteismo_cronico desc) as posicao,
        count(*) over () as qtd_bairros
    from {{ ref('mart_educacao__absenteismo_bairro') }}
    where not flag_amostra_pequena
)
select
    posicao,
    qtd_bairros,
    id_bairro_escola,
    taxa_absenteismo_cronico,
    round(100.0 * cronicos_acumulados / cronicos_total, 1) as pct_cronicos_acumulado
from ordenado
order by posicao

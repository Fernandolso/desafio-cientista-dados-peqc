-- Consulta de apoio para a análise do README (compilar com `dbt compile`).
-- Top 15 escolas por taxa de absenteísmo crônico, excluindo amostras pequenas.
select
    ranking_absenteismo,
    id_escola,
    id_bairro_escola,
    qtd_alunos_elegiveis,
    qtd_alunos_absenteismo_cronico,
    taxa_absenteismo_cronico,
    frequencia_media_alunos,
    pct_alunos_0_5
from {{ ref('mart_educacao__absenteismo_escola') }}
where not flag_amostra_pequena
order by ranking_absenteismo
limit 15

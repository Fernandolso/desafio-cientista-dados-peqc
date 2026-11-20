-- Regra de reconciliação: os totais dos marts batem com as bases de alunos,
-- nas duas fontes.
--   Principal (boletim): soma de qtd_alunos_elegiveis / _absenteismo_cronico
--     nos marts = alunos elegíveis / crônicos com escola principal em
--     int_educacao__frequencia_bimestral_aluno.
--   Comparação (registro mensal): soma das colunas *_registro_mensal
--     = pares aluno x escola em int_educacao__frequencia_mensal_aluno_escola.
--
-- Por que importa: é o teste que pega fan-out (join que multiplica linhas) ou
-- perda silenciosa (filtro/join que descarta escolas) entre o intermediate e o
-- mart. Os testes de cada coluna passariam com o total errado; só a comparação
-- entre camadas pega. O gestor vê o número do mart, então ele precisa bater com
-- a base.

with base as (

    select 'principal' as fonte,
        sum(case when flag_elegivel_taxa then 1 else 0 end) as elegiveis,
        sum(case when flag_absenteismo_cronico then 1 else 0 end) as cronicos
    from {{ ref('int_educacao__frequencia_bimestral_aluno') }}
    where id_escola is not null

    union all

    select 'registro_mensal' as fonte,
        sum(case when flag_elegivel_taxa then 1 else 0 end),
        sum(case when flag_absenteismo_cronico then 1 else 0 end)
    from {{ ref('int_educacao__frequencia_mensal_aluno_escola') }}

),

marts as (

    select 'escola' as mart, 'principal' as fonte,
        sum(qtd_alunos_elegiveis) as elegiveis,
        sum(qtd_alunos_absenteismo_cronico) as cronicos
    from {{ ref('mart_educacao__absenteismo_escola') }}
    union all
    select 'escola', 'registro_mensal',
        sum(qtd_alunos_elegiveis_registro_mensal),
        sum(qtd_alunos_absenteismo_cronico_registro_mensal)
    from {{ ref('mart_educacao__absenteismo_escola') }}
    union all
    select 'bairro', 'principal',
        sum(qtd_alunos_elegiveis),
        sum(qtd_alunos_absenteismo_cronico)
    from {{ ref('mart_educacao__absenteismo_bairro') }}
    union all
    select 'bairro', 'registro_mensal',
        sum(qtd_alunos_elegiveis_registro_mensal),
        sum(qtd_alunos_absenteismo_cronico_registro_mensal)
    from {{ ref('mart_educacao__absenteismo_bairro') }}

)

select
    marts.mart,
    marts.fonte,
    base.elegiveis as base_elegiveis,
    marts.elegiveis as mart_elegiveis,
    base.cronicos as base_cronicos,
    marts.cronicos as mart_cronicos
from marts
inner join base
    on marts.fonte = base.fonte
where marts.elegiveis <> base.elegiveis
   or marts.cronicos <> base.cronicos

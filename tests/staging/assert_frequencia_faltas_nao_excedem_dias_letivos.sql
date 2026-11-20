-- Regra: um aluno não pode faltar mais dias do que os dias letivos do período
-- (faltas / dias_letivos <= 1).
--
-- Por que importa: um registro assim é impossível e indica erro de lançamento
-- na origem (ex.: faltas contadas por aula e dias letivos contados por dia).
-- Esses registros ficam fora da média de frequência (percentual NULL em
-- staging). Se forem poucos, o efeito é desprezível; se crescerem, a métrica de
-- absenteísmo passa a ignorar uma parte relevante dos alunos.
--
-- Hoje: 1.857 de 2,7 milhões (0,07%). O teste falha se a proporção passar de
-- var('tolerancia_frequencia_invalida') (0,1%) e retorna exemplos para
-- investigação.

with resumo as (

    select
        count(*) as total_registros,
        sum(case when flag_faltas_excedem_dias_letivos then 1 else 0 end)
            as registros_invalidos
    from {{ ref('stg_educacao__frequencia') }}

)

select
    total_registros,
    registros_invalidos,
    registros_invalidos * 1.0 / total_registros as proporcao_invalida
from resumo
where registros_invalidos * 1.0 / total_registros
    > {{ var('tolerancia_frequencia_invalida') }}

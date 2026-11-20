-- Regra: as duas fontes de frequência do mesmo aluno devem contar a mesma
-- história. Num sistema íntegro, quem falta muito no registro mensal também
-- tem frequência baixa no boletim (correlação alta entre as duas medidas).
--
-- Por que existe: na EDA, a correlação por aluno entre o boletim (`avaliacao`)
-- e o registro mensal (`frequencia`, com erro de fórmula) deu ~0. É o motivo de
-- o boletim ser a fonte principal dos marts. Este teste mantém a divergência
-- VISÍVEL a cada execução, em vez de ela ficar só no README: quando a origem
-- corrigir a extração, o aviso some sozinho e a decisão pode ser revista.
--
-- Severidade warn: a divergência é conhecida e documentada, e o pipeline segue.
-- Retorna 1 linha (aviso) quando a correlação fica abaixo de 0,5.
{{ config(severity='warn') }}

with mensal_por_aluno as (

    select
        id_aluno,
        sum(percentual_frequencia_anual * dias_observados)
            / sum(dias_observados) as frequencia_registro_mensal
    from {{ ref('int_educacao__frequencia_mensal_aluno_escola') }}
    group by id_aluno

),

comparacao as (

    select
        boletim.percentual_frequencia_anual as frequencia_boletim,
        mensal.frequencia_registro_mensal
    from {{ ref('int_educacao__frequencia_bimestral_aluno') }} as boletim
    inner join mensal_por_aluno as mensal
        on boletim.id_aluno = mensal.id_aluno

),

resumo as (

    select
        count(*) as alunos_comparados,
        corr(frequencia_boletim, frequencia_registro_mensal) as correlacao
    from comparacao

)

select
    alunos_comparados,
    round(correlacao, 3) as correlacao
from resumo
where correlacao < 0.5 or correlacao is null

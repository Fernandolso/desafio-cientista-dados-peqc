-- Regra: quando a frequência de um aluno é lançada em um período, ela é lançada
-- para todas as disciplinas do currículo (as 4 do dicionário de disciplinas).
--
-- Por que importa: a frequência do período é a média das disciplinas. Se uma
-- disciplina faltar, a média passa a depender de quais disciplinas foram
-- lançadas (um aluno que falta só em Matemática pareceria assíduo se Matemática
-- não fosse lançada). Lançamento incompleto também é um sinal precoce de falha
-- na extração da origem.

with disciplinas_esperadas as (

    select count(*) as qtd from {{ ref('seed_disciplinas') }}

),

lancamentos as (

    select
        id_aluno,
        id_turma,
        data_inicio_periodo,
        count(distinct codigo_disciplina) as qtd_disciplinas
    from {{ ref('stg_educacao__frequencia') }}
    group by id_aluno, id_turma, data_inicio_periodo

)

select lancamentos.*
from lancamentos
cross join disciplinas_esperadas
where lancamentos.qtd_disciplinas <> disciplinas_esperadas.qtd

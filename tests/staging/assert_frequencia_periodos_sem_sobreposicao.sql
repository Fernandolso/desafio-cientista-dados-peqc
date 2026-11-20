-- Regra: para o mesmo aluno, turma e disciplina, os períodos de apuração não se
-- sobrepõem. Cada dia letivo é apurado uma única vez.
--
-- Por que importa: a média anual pondera cada período pelos seus dias. Dois
-- períodos sobrepostos contariam os mesmos dias duas vezes, dando peso extra a
-- um trecho do ano e distorcendo a frequência anual. A deduplicação em staging
-- trata chaves idênticas, mas não pega um período 01/03-31/03 junto de outro
-- 15/03-15/04; esta regra pega.

with periodos as (

    select
        id_aluno,
        id_turma,
        codigo_disciplina,
        data_inicio_periodo,
        data_fim_periodo,
        lead(data_inicio_periodo) over (
            partition by id_aluno, id_turma, codigo_disciplina
            order by data_inicio_periodo
        ) as inicio_proximo_periodo
    from {{ ref('stg_educacao__frequencia') }}

)

select *
from periodos
where inicio_proximo_periodo <= data_fim_periodo

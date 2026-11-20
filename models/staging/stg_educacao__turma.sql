-- Vínculo aluno-turma (matrícula): 1 linha por aluno.
-- Apesar do nome, a fonte não descreve a turma (sem série/turno); é a foto do
-- vínculo de cada aluno no ano letivo. Observações da EDA que limitam o uso:
--   * mediana de 2 alunos por turma, o que não é realista para turmas escolares;
--   * o par aluno+turma quase nunca coincide com o da tabela de frequência.
-- Por isso a frequência não é ligada à escola por meio desta tabela.

with fonte as (

    select * from {{ source('educacao', 'turma') }}

),

tratado as (

    select
        {{ bytes_to_hex('id_aluno') }} as id_aluno,
        cast(id_turma as {{ dbt.type_bigint() }}) as id_turma,
        cast(ano as {{ dbt.type_bigint() }}) as ano_letivo
    from fonte
    where id_aluno is not null
      and id_turma is not null

)

select * from tratado

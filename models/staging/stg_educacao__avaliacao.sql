-- Avaliação: 1 linha por aluno x turma x bimestre.
-- Limpeza:
--   * bimestre chega como texto ('1'..'4') -> inteiro.
--   * colunas disciplina_N renomeadas para o nome da disciplina (mapa da
--     documentação da fonte; o mesmo vocabulário está em seeds/seed_disciplinas).
--   * deduplicação: 34 chaves repetidas. Na maioria, uma linha completa e outra
--     toda nula (lançamento em branco). Prioridade: frequência preenchida >
--     mais notas preenchidas > menor frequência (conservador, como em frequência).
--   * nota_lingua_estrangeira está 100% nula nesta extração: a coluna é mantida
--     para não quebrar o contrato quando vier preenchida, e um teste avisa.

with fonte as (

    select * from {{ source('educacao', 'avaliacao') }}

),

tipado as (

    select
        {{ bytes_to_hex('id_aluno') }} as id_aluno,
        cast(id_turma as {{ dbt.type_bigint() }}) as id_turma,
        {{ dbt.safe_cast('trim(bimestre)', api.Column.translate_type('integer')) }} as bimestre,
        cast(frequencia as {{ type_double() }}) as percentual_frequencia_bimestre,
        cast(disciplina_1 as {{ type_double() }}) as nota_lingua_portuguesa,
        cast(disciplina_2 as {{ type_double() }}) as nota_ciencias,
        cast(disciplina_3 as {{ type_double() }}) as nota_lingua_estrangeira,
        cast(disciplina_4 as {{ type_double() }}) as nota_matematica
    from fonte
    where id_aluno is not null

),

deduplicado as (

    select *
    from tipado
    where true
    qualify row_number() over (
        partition by id_aluno, id_turma, bimestre
        order by
            case when percentual_frequencia_bimestre is null then 1 else 0 end,
            (case when nota_lingua_portuguesa is null then 0 else 1 end
             + case when nota_ciencias is null then 0 else 1 end
             + case when nota_lingua_estrangeira is null then 0 else 1 end
             + case when nota_matematica is null then 0 else 1 end) desc,
            percentual_frequencia_bimestre asc
    ) = 1

)

select * from deduplicado

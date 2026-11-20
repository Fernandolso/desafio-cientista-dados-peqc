-- Frequência: 1 linha por aluno x turma x disciplina x período de apuração.
-- Limpeza:
--   1. Tipagem: datas texto -> DATE (safe_cast: lixo vira NULL e é pego por teste).
--   2. Deduplicação: a fonte tem 1.483 linhas idênticas e 1.093 chaves com valores
--      diferentes (tipicamente um registro com 100 e outro menor). Ficamos com a
--      MENOR frequência: é a escolha conservadora para medir absenteísmo, e um
--      "100" duplicado tem cara de valor padrão de lançamento.
--   3. Correção do percentual (macro corrigir_percentual_frequencia): o campo da
--      fonte é 100 - faltas/dias, sem o fator 100. Recalculamos
--      100 * (1 - faltas/dias). Razão > 1 (faltas > dias) vira NULL + flag.

with fonte as (

    select * from {{ source('educacao', 'frequencia') }}

),

tipado as (

    select
        cast(id_escola as {{ dbt.type_bigint() }}) as id_escola,
        {{ bytes_to_hex('id_aluno') }} as id_aluno,
        cast(id_turma as {{ dbt.type_bigint() }}) as id_turma,
        lower(trim(disciplina)) as codigo_disciplina,
        {{ dbt.safe_cast('data_inicio', api.Column.translate_type('date')) }} as data_inicio_periodo,
        {{ dbt.safe_cast('data_fim', api.Column.translate_type('date')) }} as data_fim_periodo,
        cast(frequencia as {{ type_double() }}) as frequencia_bruta
    from fonte
    where id_aluno is not null

),

deduplicado as (

    select *
    from tipado
    where true
    qualify row_number() over (
        partition by id_aluno, id_turma, codigo_disciplina, data_inicio_periodo
        order by frequencia_bruta asc
    ) = 1

),

final as (

    select
        {{ dbt_utils.generate_surrogate_key([
            'id_aluno', 'id_turma', 'codigo_disciplina', 'data_inicio_periodo'
        ]) }} as id_frequencia,
        id_escola,
        id_aluno,
        id_turma,
        codigo_disciplina,
        data_inicio_periodo,
        data_fim_periodo,
        {{ dbt.datediff('data_inicio_periodo', 'data_fim_periodo', 'day') }} + 1
            as dias_corridos_periodo,
        frequencia_bruta,
        {{ razao_faltas_dias('frequencia_bruta') }} as razao_faltas_dias_letivos,
        {{ corrigir_percentual_frequencia('frequencia_bruta') }} as percentual_frequencia,
        {{ razao_faltas_dias('frequencia_bruta') }} > 1 as flag_faltas_excedem_dias_letivos
    from deduplicado

)

select * from final

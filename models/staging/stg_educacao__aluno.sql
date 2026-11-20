-- Cadastro de alunos: 1 linha por aluno.
-- Limpeza:
--   * id_aluno: BYTES -> hex minúsculo (chave legível e comparável).
--   * id_turma descartado: é idêntico ao vínculo da tabela `turma` (EDA:
--     97.044 pares iguais, nenhuma diferença); manter duas cópias abriria espaço
--     para divergência. A matrícula fica em stg_educacao__turma.
--   * faixa_etaria: espaços removidos, vazio -> NULL, mais uma coluna de ordem
--     para ordenação correta em relatórios ('11-14' < '6-10' em ordem alfabética).
--   * bairro (hash) mantido como inteiro; 0,07% nulo (monitorado por teste).

with fonte as (

    select * from {{ source('educacao', 'aluno') }}

),

tratado as (

    select
        {{ bytes_to_hex('id_aluno') }} as id_aluno,
        nullif(trim(faixa_etaria), '') as faixa_etaria,
        case trim(faixa_etaria)
            when '0-5' then 1
            when '6-10' then 2
            when '11-14' then 3
            when '15-17' then 4
            when '18+' then 5
        end as ordem_faixa_etaria,
        cast(bairro as {{ dbt.type_bigint() }}) as id_bairro_residencia
    from fonte
    where id_aluno is not null

)

select * from tratado

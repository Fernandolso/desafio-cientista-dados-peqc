-- Cadastro de escolas: 1 linha por escola.
-- A fonte só tem id e bairro (hash). Tipo e região, citados no enunciado, não
-- existem nesta extração; o recorte territorial possível é o bairro da escola.

with fonte as (

    select * from {{ source('educacao', 'escola') }}

),

tratado as (

    select
        cast(id_escola as {{ dbt.type_bigint() }}) as id_escola,
        cast(bairro as {{ dbt.type_bigint() }}) as id_bairro_escola
    from fonte
    where id_escola is not null

)

select * from tratado

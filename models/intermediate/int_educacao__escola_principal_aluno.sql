-- Escola principal do aluno no ano letivo.
-- Grão: 1 linha por aluno com algum registro de frequência.
--
-- Por que existe: a tabela `avaliacao` (fonte principal de frequência) não traz
-- a escola, e a tabela `turma` não serve de ponte (o par aluno+turma é
-- inconsistente entre as tabelas, ver EDA). A única ligação confiável
-- aluno -> escola está nas linhas do registro mensal (`frequencia`).
--
-- Decisões:
--   * Usa só as CHAVES e as DATAS do registro mensal, não o valor de frequência
--     (que tem o erro de fórmula). Por isso parte do staging, e não do
--     intermediate mensal, que descarta registros com valor impossível.
--   * Escola principal = a escola com mais dias registrados no ano. 96,4% dos
--     alunos têm uma escola só; para os transferidos (3,6%), fica a escola onde
--     passaram mais tempo. Empate: a escola do período mais recente.
--   * A alternativa "escola mais recente" premiaria quem chegou no fim do
--     semestre; "dividir o aluno entre escolas" não funciona com uma frequência
--     bimestral que não diz em qual escola cada bimestre aconteceu.

with periodos as (

    -- 1 linha por aluno x escola x período (as 4 disciplinas e as turmas
    -- repetem o mesmo período)
    select distinct
        id_aluno,
        id_escola,
        data_inicio_periodo,
        data_fim_periodo,
        dias_corridos_periodo
    from {{ ref('stg_educacao__frequencia') }}

),

dias_por_escola as (

    select
        id_aluno,
        id_escola,
        sum(dias_corridos_periodo) as dias_registrados,
        max(data_fim_periodo) as data_ultimo_periodo
    from periodos
    group by id_aluno, id_escola

),

ranqueado as (

    select
        id_aluno,
        id_escola,
        dias_registrados,
        count(*) over (partition by id_aluno) as qtd_escolas_no_ano,
        row_number() over (
            partition by id_aluno
            order by dias_registrados desc, data_ultimo_periodo desc, id_escola
        ) as ordem
    from dias_por_escola

),

escolas as (

    select * from {{ ref('stg_educacao__escola') }}

),

final as (

    select
        ranqueado.id_aluno,
        ranqueado.id_escola,
        escolas.id_bairro_escola,
        ranqueado.dias_registrados as dias_na_escola_principal,
        ranqueado.qtd_escolas_no_ano
    from ranqueado
    left join escolas
        on ranqueado.id_escola = escolas.id_escola
    where ranqueado.ordem = 1

)

select * from final

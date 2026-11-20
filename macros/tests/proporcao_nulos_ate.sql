{#
  Teste genérico: falha quando a proporção de nulos na coluna passa de
  `max_proporcao`. `not_null` é binário demais para campos em que alguma
  ausência é esperada (ex.: bairro não informado, nota não lançada); este teste
  aceita a ausência conhecida e alerta se ela crescer.
#}
{% test proporcao_nulos_ate(model, column_name, max_proporcao) %}

with contagem as (
    select
        count(*) as total,
        sum(case when {{ column_name }} is null then 1 else 0 end) as nulos
    from {{ model }}
)

select
    total,
    nulos,
    nulos * 1.0 / nullif(total, 0) as proporcao_nulos
from contagem
where nulos * 1.0 / nullif(total, 0) > {{ max_proporcao }}

{% endtest %}

{#
  A fonte documenta: frequencia = 100 - (faltas_disciplina / dias_letivos).
  Falta o fator 100 na razão, então o campo fica entre ~97 e 100 e não é um
  percentual. Recuperamos a razão (100 - frequencia) e recalculamos:

      percentual = 100 * (1 - faltas/dias_letivos)

  Quando faltas > dias letivos (razão > 1) o registro é impossível e vira NULL;
  esses casos são sinalizados em staging e monitorados por teste.
#}
{% macro razao_faltas_dias(column) %}
    (100 - {{ column }})
{% endmacro %}

{% macro corrigir_percentual_frequencia(column) %}
    case
        when {{ razao_faltas_dias(column) }} between 0 and 1
            then 100 * (1 - {{ razao_faltas_dias(column) }})
    end
{% endmacro %}

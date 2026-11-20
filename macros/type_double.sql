{# Ponto flutuante de precisão dupla em qualquer adapter.
   dbt.type_float() vira FLOAT (4 bytes) no DuckDB; aqui garantimos 8 bytes. #}
{% macro type_double() %}
    {{ return(adapter.dispatch('type_double', 'rmi_educacao')()) }}
{% endmacro %}

{% macro default__type_double() %}double{% endmacro %}

{% macro bigquery__type_double() %}float64{% endmacro %}

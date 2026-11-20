{#
  O id_aluno chega como BYTES (hash binário de 17 bytes), embora a documentação
  da fonte diga STRING. Convertemos para hexadecimal minúsculo para que a chave
  seja legível, comparável e testável. A macro usa dispatch para funcionar no
  BigQuery (alvo principal) e no DuckDB (execução local).
#}
{% macro bytes_to_hex(column) %}
    {{ return(adapter.dispatch('bytes_to_hex', 'rmi_educacao')(column)) }}
{% endmacro %}

{% macro default__bytes_to_hex(column) %}
    lower(hex({{ column }}))
{% endmacro %}

{% macro bigquery__bytes_to_hex(column) %}
    to_hex({{ column }})
{% endmacro %}

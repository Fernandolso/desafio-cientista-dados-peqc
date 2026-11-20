{#
  Hook on-run-end (configurado em dbt_project.yml): ao fim de cada run, test ou
  build, imprime um resumo por status e lista os avisos e erros com o número de
  linhas afetadas. Os avisos conhecidos (órfãos de turma, Inglês nulo, notas
  com frequência zero, divergência entre as fontes de frequência) ficam
  visíveis no fim do log, sem precisar rolar a saída inteira.

  Só escreve no log: não grava tabela, porque o BigQuery Sandbox não aceita DML.
  Devolve SQL vazio, então o dbt não executa nada no banco.
#}
{% macro resumo_execucao(results) %}
    {% if execute and results %}
        {% set contagem = {} %}
        {% for resultado in results %}
            {% set status = resultado.status | string | lower %}
            {% do contagem.update({status: contagem.get(status, 0) + 1}) %}
        {% endfor %}
        {% set partes = [] %}
        {% for status, quantidade in contagem.items() | sort %}
            {% do partes.append(status ~ "=" ~ quantidade) %}
        {% endfor %}
        {{ log("Resumo da execução (hook on-run-end): " ~ partes | join(", "), info=True) }}
        {% for resultado in results %}
            {% set status = resultado.status | string | lower %}
            {% if status in ["warn", "error", "fail"] %}
                {{ log("  [" ~ status | upper ~ "] " ~ resultado.node.name
                       ~ " (" ~ (resultado.failures if resultado.failures is not none else "-")
                       ~ " linhas)", info=True) }}
            {% endif %}
        {% endfor %}
    {% endif %}
{% endmacro %}

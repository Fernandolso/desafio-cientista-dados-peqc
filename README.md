# Desafio RMI: absenteísmo crônico na rede municipal

Este projeto tem como objetivo transformar os dados educacionais anonimizados do Registro Municipal Integrado (RMI)
em tabelas analíticas de **absenteísmo crônico por escola e por bairro**, utilizando o dbt (data build tool) sobre o
BigQuery. Além da modelagem, o trabalho apresenta uma estratégia de testes voltada para as regras de negócio e um
notebook de análise exploratória, que fundamenta as decisões tomadas ao longo do projeto.

### Resumo

A análise exploratória revelou que a tabela `frequencia` apresenta um **erro de fórmula** na origem: o percentual foi
calculado sem o fator 100, de modo que, da forma como é disponibilizado, nenhum aluno ficaria abaixo do limite de 75%.
Embora o valor tenha sido reconstruído, essa reconstrução permanece uma hipótese, cobre apenas o período até julho e
não apresenta correlação com a frequência registrada no boletim.

Diante disso, adotou-se como **fonte principal o boletim** (tabela `avaliacao`), cujo percentual já é disponibilizado
corretamente, é descrito na documentação da fonte como campo original, abrange os quatro bimestres e preserva o padrão
esperado por faixa etária. O registro mensal foi mantido nos marts apenas como comparação.

Os resultados indicam que **10,4%** dos alunos elegíveis estão em situação de absenteísmo crônico. Observa-se que o
problema é **difuso entre as escolas e fortemente associado à faixa etária**: a taxa chega a 50% na creche e na
pré-escola, enquanto entre os alunos de 15 a 17 anos é de apenas 3%.

O projeto é composto por 11 models (5 de staging, 4 intermediate e 2 marts), 1 seed, **123 testes de dados e 3 testes
unitários**, além de contratos nos marts, freshness, exposure, hook e integração contínua (CI). A execução do
`dbt build` no BigQuery foi concluída sem erros, e o projeto também pode ser executado localmente com DuckDB, sem
necessidade de uma conta no Google Cloud Platform (GCP).

---

## Sumário
1. [Como reproduzir](#como-reproduzir)
2. [Estrutura e lineage](#estrutura-e-lineage)
3. [O que os dados mostraram](#o-que-os-dados-mostraram)
4. [Fontes de frequência: o erro encontrado e a recomendação](#fontes-de-frequência-o-erro-encontrado-e-a-recomendação)
5. [Decisões de modelagem](#decisões-de-modelagem)
6. [Estratégia de testes](#estratégia-de-testes)
7. [Análise dos resultados](#análise-dos-resultados)
8. [Trade-offs e limitações](#trade-offs-e-limitações)
9. [O que faria com mais tempo](#o-que-faria-com-mais-tempo)

---

## Como reproduzir

### Pré-requisitos
- Python 3.10+, Git e o [Google Cloud CLI](https://cloud.google.com/sdk/docs/install) (`gcloud`, `bq`)
- Um projeto GCP com BigQuery (o Sandbox gratuito basta)

### 1. Carregar os dados brutos no BigQuery
```bash
gcloud auth login
gcloud config set project SEU_PROJETO
gcloud auth application-default login        # credencial usada pelo dbt

# baixar os Parquets (não versionados) para data/
gsutil cp gs://case_vagas/rmi/*.parquet data/

bq --location=US mk --dataset SEU_PROJETO:raw
bq load --source_format=PARQUET raw.aluno      data/aluno.parquet
bq load --source_format=PARQUET raw.escola     data/escola.parquet
bq load --source_format=PARQUET raw.turma      data/turma.parquet
bq load --source_format=PARQUET raw.avaliacao  data/avaliacao.parquet
bq load --source_format=PARQUET raw.frequencia data/frequencia.parquet
```

### 2. Rodar o dbt
```bash
python -m venv .venv
source .venv/bin/activate            # Windows: .venv\Scripts\activate
pip install -r requirements.txt

export GCP_PROJECT_ID=SEU_PROJETO    # Windows: set GCP_PROJECT_ID=SEU_PROJETO
dbt deps
dbt debug                            # confere a conexão
dbt build                            # seed + models + testes, na ordem do DAG
dbt source freshness                 # freshness pelo metadado das tabelas
dbt docs generate && dbt docs serve  # documentação e lineage navegáveis
```
O `profiles.yml` fica na raiz do repositório e não contém segredos. Os models são criados nos datasets
`dbt_dev_staging`, `dbt_dev_intermediate`, `dbt_dev_marts` e `dbt_dev_seeds`.

No BigQuery Sandbox, uma chamada à API às vezes fica sem resposta e o dbt esperava indefinidamente. Duas medidas
reduzem isso: o `profiles.yml` usa `job_creation_timeout_seconds: 60`, `job_retries: 3` e `threads: 2` (a consulta
travada é cancelada e refeita), e o `persist_docs` fica só nos marts. O log mostrou que um dos travamentos acontecia
ao copiar descrições para as views, uma chamada sem limite de tempo.

### Alternativa sem GCP (DuckDB)
Com os Parquets em `data/`, `dbt build --target local` roda o projeto inteiro localmente, lendo os arquivos direto
(ver `external_location` em `models/staging/_educacao__sources.yml`). Duas macros com `adapter.dispatch`
(`bytes_to_hex`, `type_double`) cuidam das diferenças de dialeto. O notebook `notebooks/eda.ipynb` também usa
DuckDB.

### Comandos úteis
```bash
dbt build --select staging                     # só a camada de staging e seus testes
dbt test  --select test_type:unit              # só os unit tests
dbt build --select +exposure:analise_absenteismo_cronico   # o que a análise consome
dbt build --vars '{limiar_absenteismo_cronico: 80}'        # simular outro limiar
```

---

## Estrutura e lineage

A estrutura do repositório está organizada da seguinte forma:

```
├── dbt_project.yml       configuração do projeto, vars, materializações e hook
├── profiles.yml          conexões: dev (BigQuery), ci (GitHub Actions), local (DuckDB)
├── packages.yml          dbt_utils e dbt_expectations
├── requirements.txt      dependências Python
├── models/
│   ├── staging/          (views) stg_educacao__{aluno,escola,turma,frequencia,avaliacao}
│   ├── intermediate/     (views)
│   │   ├── int_educacao__frequencia_bimestral_aluno       fonte principal (boletim)
│   │   ├── int_educacao__escola_principal_aluno           ponte aluno -> escola
│   │   └── int_educacao__frequencia_mensal_aluno_{periodo,escola}   comparação
│   └── marts/            (tables + contrato) mart_educacao__absenteismo_{escola,bairro}
├── tests/                testes singulares de regra de negócio
├── macros/               correção da frequência, dispatch de dialeto, teste customizado, hook
├── seeds/                dicionário de disciplinas
├── analyses/             consultas de apoio à análise (compiladas pelo dbt)
├── docs/                 documentação original da fonte (evidência do erro de fórmula)
├── notebooks/eda.ipynb   análise exploratória
├── data/                 Parquets baixados do bucket (não versionados)
└── .github/workflows/    CI
```

O diagrama a seguir apresenta o lineage do projeto, isto é, o caminho percorrido pelos dados desde as fontes até os
marts.

```mermaid
flowchart LR
  subgraph raw["raw (BigQuery)"]
    A[aluno]; E[escola]; T[turma]; F[frequencia]; V[avaliacao]
  end
  S[(seed_disciplinas)]
  A --> sA[stg_educacao__aluno]
  E --> sE[stg_educacao__escola]
  T --> sT[stg_educacao__turma]
  F --> sF[stg_educacao__frequencia]
  V --> sV[stg_educacao__avaliacao]
  S -. relationships .-> sF
  sF --> eP[int_educacao__escola_principal_aluno]
  sE --> eP
  sV --> iB["int_educacao__frequencia_bimestral_aluno<br/>FONTE PRINCIPAL"]
  eP --> iB
  sA --> iB
  sF --> iP[int_educacao__frequencia_mensal_aluno_periodo]
  iP --> iM["int_educacao__frequencia_mensal_aluno_escola<br/>comparação (erro de fórmula)"]
  sA --> iM
  sE --> iM
  iB --> mE[mart_educacao__absenteismo_escola]
  iM -. colunas *_registro_mensal .-> mE
  iB --> mB[mart_educacao__absenteismo_bairro]
  iM -. colunas *_registro_mensal .-> mB
  mE --> X{{exposure: analise_absenteismo_cronico}}
  mB --> X
```

Destaca-se que a tabela `frequencia` é utilizada por dois caminhos distintos: as chaves e as datas definem a escola
principal de cada aluno, sem utilizar o valor que contém o erro, enquanto o valor corrigido alimenta apenas as colunas
de comparação. A tabela `stg_educacao__turma`, por sua vez, não alimenta os marts, pois é inconsistente com a
frequência; ela permanece no staging, testada, documentando o problema.

### Convenções
| Item | Convenção |
|---|---|
| Nomes de models | `stg_<fonte>__<tabela>`, `int_<dominio>__<entidade>_<grão>`, `mart_<dominio>__<assunto>` |
| Colunas | snake_case em português; `id_` (chaves), `qtd_` (contagens), `pct_`/`taxa_`/`percentual_` (0-100), `flag_` (booleanos), `data_` (datas); sufixo `_registro_mensal` = fonte de comparação |
| CTEs | `fonte → tipado → deduplicado → final`; um `select * from final` no fim |
| YAML | um `_<dominio>__<camada>.yml` por pasta; sources separadas |

### Materializações
| Camada | Materialização | Por quê |
|---|---|---|
| staging | `view` | Barata, sempre reflete o `raw`; o volume (2,7 mi linhas) não justifica tabela |
| intermediate | `view` | Precisa ser testável (por isso não é `ephemeral`); só os marts leem |
| marts | `table` | É o que painéis consultam: leitura rápida e custo previsível. `incremental` não compensa para uma carga anual de ~500 linhas, e o BigQuery Sandbox não aceita DML (`MERGE`) |

Configurações globais em `dbt_project.yml`: `persist_docs` nos marts (as descrições do YAML viram descrições de
tabelas e colunas no BigQuery), `labels` (rastreio de custo por projeto/domínio), `tags` por camada e um hook
`on-run-end` que resume avisos e erros no fim de cada execução.

---

## O que os dados mostraram

Resumo do [`notebooks/eda.ipynb`](notebooks/eda.ipynb), que traz as consultas e gráficos.

**O enunciado não bate com a extração:**
| Enunciado | Dados reais |
|---|---|
| `escola` com tipo e região | só `id_escola` e `bairro` em hash |
| `turma` com série, turno e ano | só o vínculo aluno-turma, com `ano = 2000` |
| frequência diária | frequência por **período** (mensal) × disciplina, e outra por bimestre no boletim |
| `id_aluno` STRING | **BYTES** (17 bytes) |
| tabela pública `datario.dados_mestres.bairro` | o bairro é hash (e o do aluno usa salt diferente do da escola): **não há como ligar** |

**Problemas de qualidade encontrados:**
1. **Erro de fórmula na tabela `frequencia`** (detalhes na próxima seção).
2. **Duplicatas:** 1.483 linhas idênticas e 1.093 chaves conflitantes em `frequencia`; 34 chaves repetidas em
   `avaliacao`.
3. **1.857 registros impossíveis** (faltas > dias letivos), 0,07% do total.
4. **`turma` inconsistente com `frequencia`:** 99,99% dos pares aluno+turma da frequência não existem em `turma`,
   e as turmas de `turma` têm mediana de 2 alunos. Já `frequencia` tem escolas de 12 a 722 alunos, tamanhos
   plausíveis.
5. **A tabela `frequencia` acaba em 17/07:** de agosto em diante há menos de 1% dos alunos.
6. **Inglês 100% nulo** na avaliação; ~16% de nulos nas outras notas; 4 notas lançadas com 0% de frequência.
7. **As duas fontes de frequência não se correlacionam** (correlação ≈ 0,00 por aluno).

---

## Fontes de frequência: o erro encontrado e a recomendação

Esta seção apresenta as duas medidas de frequência disponíveis para o mesmo aluno e justifica a escolha da fonte
utilizada nos marts. A tabela a seguir resume as diferenças entre elas.

| | Registro mensal (`frequencia`) | Boletim (`avaliacao`) |
|---|---|---|
| Grão | aluno × turma × disciplina × mês | aluno × turma × bimestre |
| Como a documentação da fonte descreve | campo **calculado**: `100 - (faltas / dias_letivos)` | **campo original** da tabela de avaliação |
| Qualidade do valor | **erro de fórmula**: falta o fator 100, valores entre 97,3 e 100 | percentual de 0 a 100, sem correção |
| Período coberto | só até julho | os 4 bimestres |
| Padrão por idade (% dos pares aluno × bimestre abaixo de 75%, bimestres 1 e 2; ver EDA, seção 7) | 3% a 4% em todas as faixas | 45% na faixa 0-5, 6% na faixa 15-17 |
| Escola | na própria linha | não tem: vem da escola principal do aluno |

**O erro.** De acordo com a documentação da fonte, o campo `frequencia` é calculado como `100 - (faltas / dias_letivos)`,
ou seja, sem multiplicar a razão por 100. Dessa forma, o "percentual" nunca fica abaixo de 97%, e o critério de 75%
não identificaria nenhum aluno. Observa-se, no entanto, que os valores de `100 - frequencia` correspondem a frações
simples (1/9, 1/18, 2/15), isto é, contagens de faltas sobre contagens de dias, o que permite reconstruir o percentual
como `100 × (1 − faltas/dias)`. Embora a reconstrução produza uma distribuição plausível, ela **permanece uma
hipótese**, ainda não confirmada pela origem. A documentação original está disponível em
[`docs/fonte_rmi_schema.yml`](docs/fonte_rmi_schema.yml).

**A divergência.** Mesmo após a correção, o registro mensal apresenta correlação próxima de zero com o boletim, aluno a
aluno, e não revela diferença entre as faixas etárias. Em um sistema íntegro, espera-se que o aluno com muitas faltas
em um registro também apresente muitas faltas no outro, e que a creche e a pré-escola tenham frequência menor. A
interpretação mais provável é que o processo de anonimização tenha embaralhado os valores do registro mensal em relação
ao aluno.

**A recomendação: utilizar o boletim.** Por esses motivos, os marts calculam as colunas principais e o ranking a partir
do boletim, e mantêm o registro mensal nas colunas `*_registro_mensal` apenas para comparação, com o aviso indicado na
descrição de cada coluna. Adicionalmente, o teste `assert_fontes_de_frequencia_concordam` emite um aviso a cada
execução enquanto a correlação permanecer abaixo de 0,5. Assim, quando a origem corrigir a extração, o aviso deixará de
aparecer e a decisão poderá ser revista.

---

## Decisões de modelagem

### Staging: limpeza 1:1 com a fonte
- **Tipagem:** `id_aluno` BYTES → hex (macro `bytes_to_hex`); datas texto → `DATE` com `safe_cast` (um valor
  inválido vira NULL e é barrado pelo `not_null`); `bimestre` texto → inteiro.
- **Nomes:** `disciplina_1..4` viram `nota_lingua_portuguesa`, `nota_ciencias`, etc.; `bairro` vira
  `id_bairro_residencia` ou `id_bairro_escola`, porque são hashes diferentes.
- **Deduplicação** com `qualify row_number()`. Na frequência fica a **menor** frequência (conservador para
  absenteísmo; um "100" duplicado parece valor padrão). Na avaliação, a linha mais completa.
- **Correção da frequência** em macro (`corrigir_percentual_frequencia`), preservando o valor bruto e a razão para
  auditoria. Registros impossíveis viram NULL + `flag_faltas_excedem_dias_letivos`, e não 0%: zerar inventaria
  faltas que não aconteceram.
- **Redundância removida:** `aluno.id_turma` é idêntico à tabela `turma` (verificado), então só uma cópia fica.

### Intermediate: fonte principal
**`int_educacao__escola_principal_aluno`** (1 linha por aluno): o boletim não traz escola, e a tabela `turma` não
serve de ponte. A escola principal é a de **mais dias registrados** no registro mensal (empate: a mais recente).
Usa só chaves e datas, nunca o valor com erro. 96,4% dos alunos têm uma escola só.

**`int_educacao__frequencia_bimestral_aluno`** (1 linha por aluno), a **fonte principal**:
- **Frequência anual = média simples dos bimestres.** Os bimestres têm tamanho parecido, e a fonte não traz dias
  letivos.
- **Aluno em 2 turmas no mesmo bimestre** (538 casos): primeiro a média dentro do bimestre, para cada bimestre
  pesar igual. O unit test cobre esse caso.
- **Bimestre com frequência nula fica fora da média**, não vira zero.
- **Elegível com 1 bimestre** (`var('min_bimestres_observados')`): um bimestre já cobre ~2 meses de aula.
- **Crônico:** elegível e com frequência anual **abaixo** de 75% (estritamente menor, garantido no unit test).
- **Joins:** `LEFT JOIN` com escola principal e aluno. Um órfão fica visível (escola nula, monitorada por teste), em
  vez de sumir com um `INNER JOIN`.

### Intermediate: fonte de comparação (registro mensal)
**`int_educacao__frequencia_mensal_aluno_periodo`** (aluno × escola × período): média das 4 disciplinas.

**`int_educacao__frequencia_mensal_aluno_escola`** (aluno × escola no ano):
- **Média ponderada pelos dias** de cada período, porque os períodos vão de 3 a 31 dias. No unit test, 60% em março
  (31 dias) e 100% em 1-9 de maio dão 69% ponderado; a média simples daria 80%.
- **Elegível com ≥ 28 dias observados.** Ficam de fora 381 pares aluno-escola (0,4%), metade deles a parte curta
  de uma transferência.
- **A escola vem da linha de frequência**, não da tabela `turma`: a escola deduzida pela turma discorda em 99,7%
  dos casos.

### Marts: a pergunta do gestor
**`mart_educacao__absenteismo_escola`**: *quais escolas concentram alunos com frequência anual < 75%?*
**`mart_educacao__absenteismo_bairro`**: o mesmo, pelo bairro da escola (o único recorte territorial disponível).
- **Colunas principais e ranking pelo boletim**; colunas `*_registro_mensal` só para comparação;
  `diferenca_taxas_pp` mostra a divergência em cada escola.
- As taxas são calculadas **a partir dos alunos**, nunca como média de taxas de escola.
- Escolas e bairros com < 30 alunos elegíveis recebem `flag_amostra_pequena` e ficam **fora do ranking** (com 12
  alunos, um aluno muda a taxa em 8 pontos).
- `pct_alunos_0_5` dá contexto: a faixa etária é o fator que mais pesa na taxa (ver a análise).
- Os limiares são `vars` em `dbt_project.yml`, e o limiar usado sai no próprio mart (`limiar_absenteismo_utilizado`),
  para o número nunca circular sem o critério.

---

## Estratégia de testes

O princípio é **testar o que, se quebrar, muda uma decisão**: chaves de join, colunas de métrica e regras do
domínio. Colunas descritivas que nenhum cálculo usa não recebem teste. Para problemas que já existem na origem,
a severidade é graduada: aviso sempre, erro se piorar além de um limite.

### Testes genéricos (117 no total)
| Teste | Onde | Por que importa |
|---|---|---|
| `unique` + `not_null` | PKs de staging, intermediates e marts | Uma chave duplicada multiplica linhas em todo join seguinte |
| `unique_combination_of_columns` | grão de `frequencia`, `avaliacao` e dos intermediates mensais | Garante que a deduplicação funcionou e que o grão declarado é o real |
| `relationships` | frequência → aluno, escola e seed de disciplinas; avaliação → aluno, turma; escola principal → escola; mart → escola | Um órfão sumiria do mart ou ficaria sem bairro |
| `relationships` com `warn_if: >0` / `error_if: >2000` | avaliação → turma | 183 órfãos conhecidos na origem: o aviso fica visível, e o build quebra se o número decolar |
| `accepted_values` | `faixa_etaria`, `bimestre`, `ano_letivo` | Domínio fechado: um valor novo exige revisar a lógica (ex.: um 2º ano letivo exige particionar por ano) |
| `accepted_range` | percentuais (0-100), notas (0-10), dias do período (1-31), bimestres (1-4) | Valores fisicamente impossíveis |
| `expression_is_true` | `data_inicio <= data_fim`; `crônicos ≤ elegíveis ≤ alunos` nas duas fontes; percentual nulo só com flag | Coerência interna |
| `expect_table_row_count_to_be_between` | 5 sources + mart de escolas | Volume: pega carga parcial ou duplicada antes de qualquer métrica |
| **`proporcao_nulos_ate`** (customizado, `macros/tests/`) | bairro, frequência e notas da avaliação, escola principal | `not_null` é binário demais quando alguma ausência é esperada: aceita o patamar conhecido e alerta se crescer |
| `at_least_one` (warn) | nota de Inglês | A coluna veio 100% nula: problema da extração, a ser reportado à origem |

### Testes de regra de negócio (singulares, `tests/`)
| Teste | Regra | Por que importa |
|---|---|---|
| `assert_frequencia_faltas_nao_excedem_dias_letivos` | faltas ≤ dias letivos, com tolerância de 0,1% | Registros impossíveis saem da média; se crescerem, a métrica passa a ignorar alunos. Hoje: 0,07% |
| `assert_frequencia_periodos_sem_sobreposicao` | períodos do mesmo aluno/turma/disciplina não se sobrepõem | A média é ponderada por dias: sobreposição contaria os mesmos dias duas vezes |
| `assert_frequencia_todas_disciplinas_no_periodo` | todo lançamento tem as 4 disciplinas do seed | A média do período depende de quais disciplinas foram lançadas |
| `assert_avaliacao_sem_nota_com_frequencia_zero` (warn) | sem nota com 0% de frequência | Indica lançamento em lote ou aluno trocado; vai para a área de negócio, não é "corrigido" no pipeline. Hoje: 4 casos |
| `assert_fontes_de_frequencia_concordam` (warn) | as duas fontes de frequência do aluno têm correlação ≥ 0,5 | Mantém o erro da origem visível a cada execução; some sozinho quando a extração for corrigida |
| `assert_absenteismo_marts_reconciliam_com_alunos` | totais dos marts = bases de alunos, nas duas fontes | Só a comparação entre camadas pega fan-out ou perda silenciosa; testes de coluna passariam com o total errado |

### Outras camadas de proteção
- **3 unit tests** testam a *lógica* com dados sintéticos: média dos bimestres (com aluno em 2 turmas e bimestre
  nulo), escolha da escola principal (com desempate) e média ponderada do registro mensal. Os data tests não pegariam
  um `<=` no lugar de `<`.
- **Contratos** nos marts (`contract.enforced`): nome e tipo de cada coluna fazem parte da interface. Ao rodar no
  DuckDB, o contrato já pegou um `SUM` que virava `HUGEINT` em vez de inteiro.
- **Freshness** nas sources (warn 30 dias, erro 90), pelo metadado de última modificação do BigQuery.
- **Hook `on-run-end`** (`macros/resumo_execucao.sql`): lista os avisos e erros no fim do log. Só escreve no log,
  porque o Sandbox não aceita DML.
- **CI** (`.github/workflows/dbt_ci.yml`): todo push no `master` e todo PR rodam `dbt parse` nos targets `local`
  (DuckDB) e `ci` (BigQuery), sem precisar de credenciais. Com o secret `GCP_SA_KEY` configurado, roda também
  `dbt build` completo num dataset isolado por execução (`dbt_ci_<run_id>_*`), que é apagado no fim.

  Para habilitar o build no BigQuery:
  1. Crie uma conta de serviço no projeto GCP com os papéis **BigQuery Data Editor** e **BigQuery Job User**
     (ela precisa criar e apagar datasets e ler o dataset `raw`).
  2. Gere uma chave JSON para essa conta (IAM → Contas de serviço → Chaves → Adicionar chave).
  3. No GitHub, em *Settings → Secrets and variables → Actions*, crie o secret `GCP_SA_KEY` com o conteúdo do JSON.
  4. Opcional: crie a variável `GCP_PROJECT_ID` se o projeto não for o padrão do `profiles.yml`.

### Resultado atual
`dbt build`: **PASS 135 · WARN 4 · ERROR 0**. Os 4 avisos são intencionais e documentados: órfãos de turma, Inglês
nulo, notas com frequência zero e a divergência entre as fontes de frequência.

---

## Análise dos resultados

Esta seção apresenta os principais resultados obtidos a partir dos marts. Ressalta-se que os valores foram aleatorizados
pelos organizadores do desafio; portanto, os números ilustram o tipo de resposta que o mart oferece, e não a situação
real da rede. Todos os resultados a seguir utilizam a fonte principal (boletim).

**Rede.** Foram analisados 68.735 alunos com frequência registrada no boletim, todos elegíveis, distribuídos em 521
escolas, com frequência média de 87,4%. Desse total, **7.162 alunos (10,4%) encontram-se em situação de absenteísmo
crônico**. Pelo registro mensal, mesmo após a correção do erro, a taxa seria de 3,0%, o que demonstra que a escolha da
fonte altera o tamanho do problema em mais de três vezes.

**Faixa etária.** A tabela a seguir revela que a faixa etária é o fator de maior peso na taxa.

| Faixa | Alunos elegíveis | Em absenteísmo crônico |
|---|---|---|
| 0-5 (creche e pré-escola) | 3.829 | 50,2% |
| 6-10 | 5.016 | 21,9% |
| 11-14 | 5.724 | 17,4% |
| 15-17 | 47.300 | 3,3% |
| 18+ (Educação de Jovens e Adultos) | 6.866 | 22,8% |

Observa-se que a faixa de 15 a 17 anos concentra 69% dos alunos do boletim e reduz a média da rede; fora dela, a taxa
é de 26%.

**Escolas.** Entre as 421 escolas com pelo menos 30 alunos elegíveis, a taxa varia de 6,8% a 14,0% entre os percentis
10 e 90, com mediana de 10,7% e máximo de 23,3%, e não há escola sem nenhum caso. Isso indica que o problema é
**difuso**: as 42 escolas com as maiores taxas (10% da rede) reúnem 9% dos alunos em absenteísmo crônico e 6% dos
alunos, o que representa uma concentração pequena. Além disso, a taxa da escola acompanha a proporção de crianças de 0
a 5 anos (correlação de 0,30), enquanto o tamanho da escola não apresenta relação com a taxa (correlação de -0,08).

**Bairros.** Entre os 130 bairros com amostra suficiente, a mediana é de 10,5%. Os 13 bairros com as maiores taxas
(10%) reúnem 5,6% dos alunos em absenteísmo crônico, o que também não indica concentração territorial.

**Comparação entre as fontes.** As duas fontes também divergem nos rankings: das 42 escolas com as maiores taxas pelo
boletim, apenas 3 estão entre as primeiras pelo registro mensal, número próximo ao que seria esperado ao acaso (cerca
de 4). A correlação entre as taxas das escolas pelas duas fontes é de -0,02. Dessa forma, a escolha das escolas pelo
registro mensal direcionaria a busca ativa para locais diferentes.

**Leitura para o gestor.** Em suma, os dados sustentam uma estratégia **por etapa de ensino**, e não por uma lista de
escolas: a creche e a pré-escola, o ensino fundamental e a Educação de Jovens e Adultos (EJA) concentram as maiores
taxas, enquanto a faixa de 15 a 17 anos está bem abaixo da média. O ranking de escolas pode ser utilizado para
priorizar a atuação dentro de cada etapa, desde que interpretado em conjunto com a coluna `pct_alunos_0_5`, uma vez que
uma escola com muitas crianças pequenas tende a ocupar as primeiras posições pela sua composição, e não
necessariamente pela sua gestão. As consultas utilizadas estão disponíveis em `analyses/`.

**Limitações da análise.** A partir destes dados, não é possível concluir a causa do absenteísmo, identificar os
bairros pelo nome (devido ao hash) nem obter qualquer resultado sobre o 2º semestre pelo registro mensal, que se
encerra em julho.

---

## Trade-offs e limitações

1. **Fonte de frequência.** O boletim é a fonte principal, e o registro mensal fica como comparação (seção
   [Fontes de frequência](#fontes-de-frequência-o-erro-encontrado-e-a-recomendação)).
   - **A favor do boletim:** valor original, sem correção; ano inteiro; padrão por idade plausível.
   - **Custo:** a escola vem da escola principal do aluno, uma regra inferida. Para os 3,6% de alunos transferidos,
     a frequência do ano inteiro conta só para a escola onde passaram mais tempo.
   - **Mitigação:** manter as duas fontes no mart deixa a divergência visível e mensurável, e o teste de
     concordância avisa a cada execução. **É o primeiro ponto que eu validaria com o dono dos dados.**
2. **A correção da fórmula é uma hipótese forte**, sustentada pelas frações simples e pela distribuição
   resultante, mas não confirmada pela origem. Por isso o valor corrigido não é a fonte principal.
3. **Média simples dos bimestres.** Sem o calendário letivo, todos os bimestres pesam igual.
4. **Sem nome de bairro nem região:** o hash impede ligar com `datario.dados_mestres.bairro`.
5. **Tabela `turma` não utilizada nos marts.** Ela é inconsistente com a frequência; fica em staging, testada,
   documentando o problema.
6. **Views em staging/intermediate:** a cada build, os testes releem a frequência (2,7 mi linhas). No volume atual é
   barato; com histórico de vários anos, `stg_educacao__frequencia` viraria `incremental` particionada por data.

---

## O que faria com mais tempo

- **Validar com a origem** a fórmula da frequência e qual fonte é a oficial, e documentar a resposta.
- **Mart escola × faixa etária**, para comparar escolas dentro da mesma etapa de ensino, já que a faixa etária é o
  fator que mais pesa na taxa.
- **Calendário letivo como seed** (dias letivos por período e por bimestre), trocando as aproximações por pesos
  reais.
- **Mart de desempenho** (`avaliacao` em formato longo × disciplina), cruzando nota e frequência para identificar
  risco de reprovação por falta, o caso de uso mais acionável para a escola.
- **Série temporal:** um mart aluno × bimestre para detectar quem *começou* a faltar (alerta precoce), e não só quem
  fechou o ano abaixo de 75%.
- **Observabilidade:** `store_failures` em uma tabela de auditoria (fora do Sandbox) e alertas dos `warn` para o
  canal da equipe.
- **Lint de SQL** (sqlfluff) no CI e `dbt-project-evaluator` para checar as convenções automaticamente.

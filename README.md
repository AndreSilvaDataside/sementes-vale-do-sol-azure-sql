# Sementes Vale do Sol — Azure SQL + Protheus

Empresa fictícia de **beneficiamento e industrialização de sementes** (soja, milho e trigo), distribuidora de médio porte do agronegócio, com matriz em São José dos Campos/SP e sem filiais.
O banco fica no **Azure SQL Database** e simula os dados que o **TOTVS Protheus** gravaria, mais uma camada analítica.

**Escopo:** Estoque/PCP (beneficiamento), TSI (tratamento de sementes industrial) e Expedição, para a **safra 25/26**.

> **Status:** projeto de estudo/teste. Os scripts ainda não foram executados de ponta a ponta no Azure.

## Estrutura

```
infra/
  01-criar-azure-sql.ps1     cria servidor + banco (Entra ID, custo mínimo) e grava infra/ambiente.json
scripts/
  executar-sql.ps1           roda os scripts de sql/ em ordem via sqlcmd (login Entra)
sql/
  00-schemas.sql             schemas stg e dw
  01-protheus-ddl.sql        tabelas no padrão Protheus (empresa 01, sufixo 010)
  02-protheus-massa-dados.sql massa fictícia da safra 25/26 (reexecutável)
  03-stg-procedures.sql      stg.usp_carga_staging (cópia das tabelas Protheus)
  04-dw-ddl.sql              dimensões, fatos e view de saldo por lote
  05-dw-procedures.sql       dw.usp_carga_dw (stg -> dw)
  99-executar-carga-dw.sql   executa a carga e mostra indicadores de conferência
```

## Como executar

### 1. Pré-requisitos

| Ferramenta | Para quê | Instalação (Windows) |
|---|---|---|
| PowerShell 5.1+ | rodar os scripts | já vem no Windows |
| [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli-windows) | criar os recursos no Azure | `winget install -e --id Microsoft.AzureCLI` ou o [instalador MSI](https://aka.ms/installazurecliwindowsx64) |
| [go-sqlcmd](https://github.com/microsoft/go-sqlcmd) | executar os scripts SQL com login Entra ID | `winget install -e --id Microsoft.Sqlcmd` ou o MSI das [releases](https://github.com/microsoft/go-sqlcmd/releases) |
| Git | clonar o repositório | `winget install -e --id Git.Git` |

Opcionais para explorar o banco: [SSMS](https://aka.ms/ssms) ou a extensão **SQL Server (mssql)** do VS Code.

Confira a instalação em um terminal novo:

```powershell
az --version
sqlcmd --version
```

**Permissões no Azure:**
- Uma assinatura com um resource group já criado (padrão: `rg-backstage-new-company-test`).
- O papel **Contributor**, ou um papel com permissão em `Microsoft.Sql/*`, nesse resource group.
- Permissão para ler o próprio usuário no Entra ID, o que é o padrão.

### 2. Clonar o repositório

```powershell
git clone https://github.com/AndreSilvaDataside/sementes-vale-do-sol-azure-sql.git
cd sementes-vale-do-sol-azure-sql
```

Se o PowerShell bloquear a execução de scripts, libere só para a sessão atual:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

### 3. Login no Azure

```powershell
az login
az account set --subscription "<nome-ou-id-da-assinatura>"   # se você tiver mais de uma
```

### 4. Criar servidor e banco

```powershell
.\infra\01-criar-azure-sql.ps1
```

O script:
1. Confere o login e o resource group.
2. Cria o servidor `sql-valedosol-xxxxx` com o seu usuário como administrador Entra.
3. Libera no firewall apenas o seu IP público.
4. Cria o banco `sqldb-sementes-valedosol`.
5. Grava os nomes em `infra/ambiente.json`. Esse arquivo fica fora do Git.

É seguro rodar de novo: o que já existe é reaproveitado.

Parâmetros opcionais:

```powershell
.\infra\01-criar-azure-sql.ps1 -ResourceGroup meu-rg -Location brazilsouth -DatabaseName meu-banco
```

Se o seu IP mudar, rode o script de novo para atualizar a regra de firewall.

### 5. Criar as tabelas, gerar os dados e carregar o DW

```powershell
.\scripts\executar-sql.ps1
```

Ele executa os arquivos de `sql/` em ordem, com o login do `az login` (`ActiveDirectoryDefault`). No final mostra indicadores de conferência: rendimento, aprovação de lotes, expedição e a diferença de saldo entre o DW e a SB8, que deve ser zero.

Para gerar de novo a massa de dados e recarregar o DW:

```powershell
.\scripts\executar-sql.ps1 -Arquivos 02-protheus-massa-dados.sql, 99-executar-carga-dw.sql
```

Para só recarregar o DW a partir das tabelas Protheus:

```powershell
.\scripts\executar-sql.ps1 -Arquivos 99-executar-carga-dw.sql
```

### Problemas comuns

| Erro | Causa e solução |
|---|---|
| `az` ou `sqlcmd` não reconhecido | Abra um terminal novo depois de instalar. Se não resolver, confira o PATH. |
| `Cannot open server ... client with IP address ... is not allowed` | Seu IP mudou. Rode de novo `.\infra\01-criar-azure-sql.ps1`. |
| `Database ... is not currently available` (40613) | O banco serverless está retomando da pausa. O script tenta de novo sozinho; se persistir, aguarde 1 minuto. |
| Banco pausado até o fim do mês | O limite gratuito mensal acabou. Ele volta no mês seguinte, ou mude para um tier pago no portal. |
| `Login failed for user '<token-identified principal>'` | Rode `az login` de novo, com o mesmo usuário que criou o servidor. |

### Remover tudo

```powershell
az sql server delete -g rg-backstage-new-company-test -n <nome-do-servidor> --yes
```

## Custos (Azure)

| Recurso | Configuração | Custo |
|---|---|---|
| Servidor lógico | somente Microsoft Entra ID, TLS 1.2 | sem custo |
| Banco | Serverless GP Gen5 com **oferta gratuita** (100 mil vCore-s e 32 GB/mês) | gratuito; ao estourar o limite o banco **pausa** até o mês seguinte |
| Alternativa | Basic 5 DTU, se a oferta gratuita não estiver disponível | ~US$ 5/mês |

O banco serverless entra em pausa quando fica ocioso. A primeira conexão depois disso pode falhar enquanto ele retoma; o `executar-sql.ps1` tenta de novo automaticamente.

## Processo simulado

```
Campo de produção ──► Recebimento (bruta, arm. 01)
                          │
                          ▼
                 OP Beneficiamento ──► Resíduo (arm. 98)
                          │  soja: 2 peneiras = 2 lotes
                          ▼
                 Beneficiada (arm. 02) ──► Laudo (germinação, vigor, pureza, umidade)
                          │                    └─ reprovado ─► Descarte
                          ▼ aprovado
                 OP TSI + insumos (arm. 04) ──► Tratada (arm. 03)
                          │
                          ▼
            Pedido (SC5/SC6) ──► Carga (DAK/DAI) ──► Nota de saída (SF2/SD2)
```

| Cultura | Recebimento | Vendas | Observação |
|---|---|---|---|
| Soja (4 cultivares) | fev–abr/2025 | 15/ago–10/dez/2025 | ~65% dos lotes tratados |
| Milho (2 híbridos) | jul–ago/2025 | dez/2025–mar/2026 | 100% tratado |
| Trigo (2 cultivares) | set–nov/2025 | mar–mai/2026 | ~35% tratado |

## Tabelas Protheus (schema `dbo`)

| Tabela | Conteúdo |
|---|---|
| SB1, SBM, NNR | produtos, grupos, armazéns (01 bruta, 02 beneficiada, 03 tratada, 04 insumos, 98 resíduo) |
| SA1, SA4 | clientes (produtores rurais e revendas), transportadoras |
| SC2 | ordens de produção (`C2_XTIPO` = BEN ou TSI) |
| SD3 | movimentações internas (DE0 recebimento/entrada, RE1 consumo de OP, PR0 produção, RE0 descarte) |
| SB8, SB2 | saldos por lote e por produto/armazém |
| SC5, SC6 | pedidos de venda |
| DAK, DAI | cargas e pedidos da carga |
| SF2, SD2 | notas fiscais de saída |
| **ZA1** | cultivares (customizada) |
| **ZA2** | dados do lote de semente: safra, categoria (C2/S1/S2), peneira, lote de origem, campo, status (customizada) |
| **ZA3** | laudos de laboratório (customizada) |
| **ZA4** | receitas de TSI, com a dose por 100 kg (customizada) |

Seguimos as convenções do DBAccess: datas `AAAAMMDD` em texto, `D_E_L_E_T_`, `R_E_C_N_O_` e `R_E_C_D_E_L_`.

**Simplificações:**
- Só um subconjunto dos campos de cada tabela.
- `R_E_C_N_O_` é `IDENTITY`.
- O recebimento é feito via SD3; no mundo real ele viria da NF de entrada (SD1/SF1, módulo Compras).
- As tabelas `ZA*` representam a customização. O módulo agro nativo do Protheus tem estruturas próprias.

## Modelo analítico (schemas `stg` e `dw`)

- **stg**: cópia 1:1 das tabelas Protheus, só com registros ativos. Simula a extração que um ADF faria.
- **dw**:
  - Dimensões: `dim_data` (com safra jul–jun), `dim_produto`, `dim_lote` (laudo e rastreabilidade até o lote bruto e o campo), `dim_local`, `dim_cliente`, `dim_transportadora`.
  - Fatos: `fato_movimento_estoque`, `fato_beneficiamento` (rendimento, resíduo, lead time), `fato_tsi` (custo da semente x insumos), `fato_expedicao` (volume, receita, margem, prazo, validade restante do teste).
  - View `vw_saldo_lote`: saldo atual por lote, com germinação, vigor e validade.

Todos os nomes, documentos (CPF/CNPJ) e cultivares são fictícios.

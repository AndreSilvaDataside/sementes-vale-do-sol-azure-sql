/* =====================================================================
   Sementes Vale do Sol - Modelo analitico (schema dw)
   Estrela com dimensoes conformadas e 4 fatos:
     fato_movimento_estoque  -> todo movimento de estoque (SD3 + SD2), quantidade e valor com sinal
     fato_beneficiamento     -> uma linha por OP de beneficiamento (rendimento, residuo, lead time)
     fato_tsi                -> uma linha por OP de TSI (custo semente x insumos)
     fato_expedicao          -> uma linha por item de nota de saida (volume, receita, margem, prazo)
   Chave -1 = membro "nao informado".
   ===================================================================== */
DROP VIEW IF EXISTS dw.vw_saldo_lote;
DROP TABLE IF EXISTS
    dw.fato_expedicao, dw.fato_tsi, dw.fato_beneficiamento, dw.fato_movimento_estoque,
    dw.dim_transportadora, dw.dim_cliente, dw.dim_lote, dw.dim_local, dw.dim_produto, dw.dim_data;
GO

CREATE TABLE dw.dim_data (
    sk_data     INT          NOT NULL PRIMARY KEY,   -- AAAAMMDD
    data        DATE         NOT NULL,
    ano         SMALLINT     NOT NULL,
    mes         TINYINT      NOT NULL,
    nome_mes    VARCHAR(10)  NOT NULL,
    ano_mes     CHAR(7)      NOT NULL,               -- 2025-08
    trimestre   TINYINT      NOT NULL,
    dia_semana  VARCHAR(10)  NOT NULL,
    safra       VARCHAR(5)   NOT NULL                -- jul a jun: 25/26
);

CREATE TABLE dw.dim_produto (
    sk_produto      INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    cod_produto     VARCHAR(15) NOT NULL,
    descricao       VARCHAR(30) NOT NULL,
    tipo            VARCHAR(2)  NOT NULL,
    estagio         VARCHAR(15) NOT NULL,            -- BRUTA, BENEFICIADA, TRATADA, INSUMO, RESIDUO
    unidade         VARCHAR(2)  NOT NULL,
    cod_cultivar    VARCHAR(6)  NOT NULL,
    cultivar        VARCHAR(30) NOT NULL,
    cultura         VARCHAR(10) NOT NULL,
    grupo_maturacao VARCHAR(5)  NOT NULL
);

CREATE TABLE dw.dim_local (
    sk_local   INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    cod_local  VARCHAR(2)  NOT NULL,
    descricao  VARCHAR(20) NOT NULL
);

CREATE TABLE dw.dim_lote (
    sk_lote         INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    lote            VARCHAR(10) NOT NULL,
    cod_produto     VARCHAR(15) NOT NULL,
    safra           VARCHAR(5)  NOT NULL,
    categoria       VARCHAR(2)  NOT NULL,
    peneira         VARCHAR(4)  NOT NULL,
    lote_origem     VARCHAR(10) NOT NULL,
    lote_bruto      VARCHAR(10) NOT NULL,            -- rastreabilidade ate o campo
    campo_producao  VARCHAR(20) NOT NULL,
    status          VARCHAR(15) NOT NULL,            -- APROVADO, REPROVADO, NAO SE APLICA
    laudo           VARCHAR(8)  NOT NULL,
    data_laudo      DATE        NULL,
    germinacao      DECIMAL(5,1) NULL,
    vigor           DECIMAL(5,1) NULL,
    pureza          DECIMAL(5,1) NULL,
    umidade         DECIMAL(5,1) NULL,
    validade_teste  DATE        NULL
);

CREATE TABLE dw.dim_cliente (
    sk_cliente    INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    cod_cliente   VARCHAR(6)  NOT NULL,
    loja          VARCHAR(2)  NOT NULL,
    nome          VARCHAR(40) NOT NULL,
    tipo_cliente  VARCHAR(15) NOT NULL,              -- PRODUTOR RURAL, REVENDA
    municipio     VARCHAR(30) NOT NULL,
    uf            VARCHAR(2)  NOT NULL
);

CREATE TABLE dw.dim_transportadora (
    sk_transportadora INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    cod_transportadora VARCHAR(6)  NOT NULL,
    nome               VARCHAR(40) NOT NULL
);

CREATE TABLE dw.fato_movimento_estoque (
    sk_data          INT           NOT NULL,
    sk_produto       INT           NOT NULL,
    sk_local         INT           NOT NULL,
    sk_lote          INT           NOT NULL,
    tipo_movimento   VARCHAR(20)   NOT NULL,         -- RECEBIMENTO, CONSUMO OP, PRODUCAO OP, DESCARTE, ENTRADA INSUMO, EXPEDICAO
    origem           VARCHAR(3)    NOT NULL,         -- SD3, SD2
    documento        VARCHAR(9)    NOT NULL,
    ordem_producao   VARCHAR(14)   NOT NULL,
    quantidade       DECIMAL(18,3) NOT NULL,         -- + entrada / - saida
    valor            DECIMAL(18,2) NOT NULL
);

CREATE TABLE dw.fato_beneficiamento (
    ordem_producao     VARCHAR(11)   NOT NULL PRIMARY KEY,
    sk_data_recebimento INT          NOT NULL,
    sk_data_inicio     INT           NOT NULL,
    sk_data_fim        INT           NOT NULL,
    sk_produto         INT           NOT NULL,       -- semente beneficiada
    sk_lote_bruto      INT           NOT NULL,
    qtd_bruta          DECIMAL(18,3) NOT NULL,
    qtd_planejada      DECIMAL(18,3) NOT NULL,
    qtd_beneficiada    DECIMAL(18,3) NOT NULL,
    qtd_residuo        DECIMAL(18,3) NOT NULL,
    qtd_lotes_gerados  INT           NOT NULL,
    rendimento_pct     DECIMAL(6,2)  NOT NULL,
    lead_time_dias     INT           NOT NULL,       -- recebimento -> fim do beneficiamento
    custo_bruta        DECIMAL(18,2) NOT NULL,
    custo_total        DECIMAL(18,2) NOT NULL
);

CREATE TABLE dw.fato_tsi (
    ordem_producao      VARCHAR(11)   NOT NULL PRIMARY KEY,
    sk_data             INT           NOT NULL,
    sk_produto          INT           NOT NULL,      -- semente tratada
    sk_lote             INT           NOT NULL,      -- lote tratado
    receita             VARCHAR(6)    NOT NULL,
    qtd_tratada         DECIMAL(18,3) NOT NULL,
    volume_insumos      DECIMAL(18,3) NOT NULL,
    custo_semente       DECIMAL(18,2) NOT NULL,
    custo_insumos       DECIMAL(18,2) NOT NULL,
    custo_total         DECIMAL(18,2) NOT NULL,
    dias_laudo_ate_tsi  INT           NULL
);

CREATE TABLE dw.fato_expedicao (
    nota               VARCHAR(9)    NOT NULL,
    serie              VARCHAR(3)    NOT NULL,
    item               VARCHAR(2)    NOT NULL,
    pedido             VARCHAR(6)    NOT NULL,
    carga              VARCHAR(6)    NOT NULL,
    sk_data_pedido     INT           NOT NULL,
    sk_data_expedicao  INT           NOT NULL,
    sk_cliente         INT           NOT NULL,
    sk_produto         INT           NOT NULL,
    sk_lote            INT           NOT NULL,
    sk_transportadora  INT           NOT NULL,
    cfop               VARCHAR(5)    NOT NULL,
    quantidade_kg      DECIMAL(18,3) NOT NULL,
    preco_kg           DECIMAL(18,4) NOT NULL,
    valor              DECIMAL(18,2) NOT NULL,
    custo              DECIMAL(18,2) NOT NULL,
    margem             DECIMAL(18,2) NOT NULL,
    dias_pedido_expedicao INT        NOT NULL,
    dias_validade_restante INT       NULL,           -- validade do teste na data de expedicao
    CONSTRAINT pk_fato_expedicao PRIMARY KEY (nota, serie, item)
);
GO

-- Saldo atual por lote (soma dos movimentos), com qualidade e validade do teste
CREATE VIEW dw.vw_saldo_lote
AS
SELECT p.cultura, p.cultivar, p.estagio, p.cod_produto,
       l.lote, l.categoria, l.peneira, l.status, l.germinacao, l.vigor, l.validade_teste,
       lc.cod_local, lc.descricao AS local,
       saldo_kg   = SUM(f.quantidade),
       valor      = SUM(f.valor)
FROM dw.fato_movimento_estoque f
JOIN dw.dim_produto p ON p.sk_produto = f.sk_produto
JOIN dw.dim_lote    l ON l.sk_lote    = f.sk_lote
JOIN dw.dim_local  lc ON lc.sk_local  = f.sk_local
WHERE f.sk_lote <> -1
GROUP BY p.cultura, p.cultivar, p.estagio, p.cod_produto, l.lote, l.categoria, l.peneira, l.status,
         l.germinacao, l.vigor, l.validade_teste, lc.cod_local, lc.descricao
HAVING ABS(SUM(f.quantidade)) > 0.001;
GO

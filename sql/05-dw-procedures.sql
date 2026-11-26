/* =====================================================================
   Sementes Vale do Sol - Carga do modelo analitico (stg -> dw)
   Carga completa (full refresh): limpa e recarrega dimensoes e fatos.
   Pre-requisito: EXEC stg.usp_carga_staging
   ===================================================================== */
CREATE OR ALTER PROCEDURE dw.usp_carga_dw
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRAN;

    TRUNCATE TABLE dw.fato_expedicao;
    TRUNCATE TABLE dw.fato_tsi;
    TRUNCATE TABLE dw.fato_beneficiamento;
    TRUNCATE TABLE dw.fato_movimento_estoque;
    TRUNCATE TABLE dw.dim_transportadora;
    TRUNCATE TABLE dw.dim_cliente;
    TRUNCATE TABLE dw.dim_lote;
    TRUNCATE TABLE dw.dim_local;
    TRUNCATE TABLE dw.dim_produto;
    TRUNCATE TABLE dw.dim_data;

    /* ---------------- dim_data (2024 a 2027) ---------------- */
    INSERT dw.dim_data VALUES (-1, '19000101', 1900, 1, 'N/D', '1900-01', 1, 'N/D', 'N/D');

    ;WITH d AS (
        SELECT TOP (DATEDIFF(DAY, '20240101', '20271231') + 1)
               data = DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1, CAST('20240101' AS DATE))
        FROM sys.all_objects a CROSS JOIN sys.all_objects b
    )
    INSERT dw.dim_data (sk_data, data, ano, mes, nome_mes, ano_mes, trimestre, dia_semana, safra)
    SELECT CAST(CONVERT(CHAR(8), data, 112) AS INT), data, YEAR(data), MONTH(data),
           CHOOSE(MONTH(data), 'JANEIRO','FEVEREIRO','MARCO','ABRIL','MAIO','JUNHO',
                               'JULHO','AGOSTO','SETEMBRO','OUTUBRO','NOVEMBRO','DEZEMBRO'),
           CONVERT(CHAR(7), data, 126),
           DATEPART(QUARTER, data),
           -- independente de SET DATEFIRST: 01/01/1900 foi segunda-feira
           CHOOSE(DATEDIFF(DAY, '19000101', data) % 7 + 1, 'SEGUNDA','TERCA','QUARTA','QUINTA','SEXTA','SABADO','DOMINGO'),
           CASE WHEN MONTH(data) >= 7
                THEN RIGHT(CAST(YEAR(data) AS VARCHAR(4)), 2) + '/' + RIGHT(CAST(YEAR(data) + 1 AS VARCHAR(4)), 2)
                ELSE RIGHT(CAST(YEAR(data) - 1 AS VARCHAR(4)), 2) + '/' + RIGHT(CAST(YEAR(data) AS VARCHAR(4)), 2) END
    FROM d;

    /* ---------------- dim_produto ---------------- */
    SET IDENTITY_INSERT dw.dim_produto ON;
    INSERT dw.dim_produto (sk_produto, cod_produto, descricao, tipo, estagio, unidade, cod_cultivar, cultivar, cultura, grupo_maturacao)
    VALUES (-1, 'N/D', 'NAO INFORMADO', '', 'N/D', '', '', 'N/D', 'N/D', '');
    SET IDENTITY_INSERT dw.dim_produto OFF;

    INSERT dw.dim_produto (cod_produto, descricao, tipo, estagio, unidade, cod_cultivar, cultivar, cultura, grupo_maturacao)
    SELECT RTRIM(b.B1_COD), RTRIM(b.B1_DESC), RTRIM(b.B1_TIPO),
           CASE RTRIM(b.B1_XESTAG) WHEN 'BRU' THEN 'BRUTA' WHEN 'BEN' THEN 'BENEFICIADA' WHEN 'TSI' THEN 'TRATADA'
                                   WHEN 'INS' THEN 'INSUMO' WHEN 'RES' THEN 'RESIDUO' ELSE 'OUTROS' END,
           RTRIM(b.B1_UM), RTRIM(b.B1_XCULTIV),
           ISNULL(RTRIM(z.ZA1_DESC), 'N/A'), ISNULL(RTRIM(z.ZA1_CULTUR), 'N/A'), ISNULL(RTRIM(z.ZA1_GRPMAT), '')
    FROM stg.SB1010 b
    LEFT JOIN stg.ZA1010 z ON z.ZA1_FILIAL = b.B1_FILIAL AND z.ZA1_COD = b.B1_XCULTIV AND RTRIM(b.B1_XCULTIV) <> '';

    /* ---------------- dim_local ---------------- */
    SET IDENTITY_INSERT dw.dim_local ON;
    INSERT dw.dim_local (sk_local, cod_local, descricao) VALUES (-1, 'ND', 'NAO INFORMADO');
    SET IDENTITY_INSERT dw.dim_local OFF;

    INSERT dw.dim_local (cod_local, descricao)
    SELECT RTRIM(NNR_CODIGO), RTRIM(NNR_DESCRI) FROM stg.NNR010;

    /* ---------------- dim_lote (com laudo e rastreabilidade ate o lote bruto) ---------------- */
    SET IDENTITY_INSERT dw.dim_lote ON;
    INSERT dw.dim_lote (sk_lote, lote, cod_produto, safra, categoria, peneira, lote_origem, lote_bruto, campo_producao, status, laudo)
    VALUES (-1, 'N/D', 'N/D', 'N/D', '', '', '', '', '', 'N/D', '');
    SET IDENTITY_INSERT dw.dim_lote OFF;

    INSERT dw.dim_lote (lote, cod_produto, safra, categoria, peneira, lote_origem, lote_bruto, campo_producao, status,
                        laudo, data_laudo, germinacao, vigor, pureza, umidade, validade_teste)
    SELECT RTRIM(a.ZA2_LOTE), RTRIM(a.ZA2_PRODUT),
           LEFT(a.ZA2_SAFRA, 2) + '/' + SUBSTRING(a.ZA2_SAFRA, 3, 2),
           RTRIM(a.ZA2_CATEG), RTRIM(a.ZA2_PENEIR), RTRIM(a.ZA2_LOTORI),
           CASE WHEN RTRIM(ISNULL(o.ZA2_LOTORI, '')) <> '' THEN RTRIM(o.ZA2_LOTORI)   -- tratado -> beneficiado -> bruto
                WHEN RTRIM(a.ZA2_LOTORI) <> '' THEN RTRIM(a.ZA2_LOTORI)               -- beneficiado -> bruto
                ELSE RTRIM(a.ZA2_LOTE) END,                                           -- o proprio bruto
           RTRIM(a.ZA2_CAMPO),
           CASE a.ZA2_STATUS WHEN 'A' THEN 'APROVADO' WHEN 'R' THEN 'REPROVADO' ELSE 'NAO SE APLICA' END,
           ISNULL(RTRIM(l.ZA3_LAUDO), ''),
           TRY_CONVERT(DATE, NULLIF(RTRIM(l.ZA3_DATA), ''), 112),
           l.ZA3_GERMIN, l.ZA3_VIGOR, l.ZA3_PUREZA, l.ZA3_UMIDAD,
           TRY_CONVERT(DATE, NULLIF(RTRIM(a.ZA2_DTVALT), ''), 112)
    FROM stg.ZA2010 a
    OUTER APPLY (SELECT TOP (1) x.ZA2_LOTORI FROM stg.ZA2010 x
                 WHERE x.ZA2_FILIAL = a.ZA2_FILIAL AND x.ZA2_LOTE = a.ZA2_LOTORI AND RTRIM(a.ZA2_LOTORI) <> '') o
    OUTER APPLY (SELECT TOP (1) z.* FROM stg.ZA3010 z
                 WHERE z.ZA3_FILIAL = a.ZA2_FILIAL
                   AND (z.ZA3_LOTE = a.ZA2_LOTE OR (z.ZA3_LOTE = a.ZA2_LOTORI AND RTRIM(a.ZA2_LOTORI) <> ''))
                 ORDER BY z.ZA3_DATA DESC) l;

    /* ---------------- dim_cliente ---------------- */
    SET IDENTITY_INSERT dw.dim_cliente ON;
    INSERT dw.dim_cliente (sk_cliente, cod_cliente, loja, nome, tipo_cliente, municipio, uf)
    VALUES (-1, 'N/D', '', 'NAO INFORMADO', 'N/D', '', '');
    SET IDENTITY_INSERT dw.dim_cliente OFF;

    INSERT dw.dim_cliente (cod_cliente, loja, nome, tipo_cliente, municipio, uf)
    SELECT RTRIM(A1_COD), RTRIM(A1_LOJA), RTRIM(A1_NOME),
           CASE A1_TIPO WHEN 'L' THEN 'PRODUTOR RURAL' WHEN 'R' THEN 'REVENDA' ELSE 'OUTROS' END,
           RTRIM(A1_MUN), RTRIM(A1_EST)
    FROM stg.SA1010;

    /* ---------------- dim_transportadora ---------------- */
    SET IDENTITY_INSERT dw.dim_transportadora ON;
    INSERT dw.dim_transportadora (sk_transportadora, cod_transportadora, nome) VALUES (-1, 'N/D', 'NAO INFORMADO');
    SET IDENTITY_INSERT dw.dim_transportadora OFF;

    INSERT dw.dim_transportadora (cod_transportadora, nome)
    SELECT RTRIM(A4_COD), RTRIM(A4_NOME) FROM stg.SA4010;

    /* ---------------- fato_movimento_estoque ---------------- */
    INSERT dw.fato_movimento_estoque (sk_data, sk_produto, sk_local, sk_lote, tipo_movimento, origem, documento,
                                      ordem_producao, quantidade, valor)
    SELECT ISNULL(dd.sk_data, -1), ISNULL(p.sk_produto, -1), ISNULL(lc.sk_local, -1), ISNULL(l.sk_lote, -1),
           CASE WHEN d.D3_CF = 'DE0' AND p.estagio = 'INSUMO' THEN 'ENTRADA INSUMO'
                WHEN d.D3_CF = 'DE0' THEN 'RECEBIMENTO'
                WHEN d.D3_CF = 'RE1' THEN 'CONSUMO OP'
                WHEN d.D3_CF = 'PR0' THEN 'PRODUCAO OP'
                WHEN d.D3_CF = 'RE0' THEN 'DESCARTE'
                ELSE RTRIM(d.D3_CF) END,
           'SD3', RTRIM(d.D3_DOC), RTRIM(d.D3_OP),
           CASE WHEN d.D3_TM < '500' THEN d.D3_QUANT ELSE -d.D3_QUANT END,
           CASE WHEN d.D3_TM < '500' THEN d.D3_CUSTO1 ELSE -d.D3_CUSTO1 END
    FROM stg.SD3010 d
    LEFT JOIN dw.dim_data    dd ON dd.sk_data = TRY_CAST(NULLIF(RTRIM(d.D3_EMISSAO), '') AS INT)
    LEFT JOIN dw.dim_produto p  ON p.cod_produto = RTRIM(d.D3_COD)
    LEFT JOIN dw.dim_local   lc ON lc.cod_local = RTRIM(d.D3_LOCAL)
    LEFT JOIN dw.dim_lote    l  ON l.lote = RTRIM(d.D3_LOTECTL) AND l.cod_produto = RTRIM(d.D3_COD)
    WHERE d.D3_ESTORNO <> 'S'
    UNION ALL
    SELECT ISNULL(dd.sk_data, -1), ISNULL(p.sk_produto, -1), ISNULL(lc.sk_local, -1), ISNULL(l.sk_lote, -1),
           'EXPEDICAO', 'SD2', RTRIM(d.D2_DOC), '',
           -d.D2_QUANT, -d.D2_CUSTO1
    FROM stg.SD2010 d
    LEFT JOIN dw.dim_data    dd ON dd.sk_data = TRY_CAST(NULLIF(RTRIM(d.D2_EMISSAO), '') AS INT)
    LEFT JOIN dw.dim_produto p  ON p.cod_produto = RTRIM(d.D2_COD)
    LEFT JOIN dw.dim_local   lc ON lc.cod_local = RTRIM(d.D2_LOCAL)
    LEFT JOIN dw.dim_lote    l  ON l.lote = RTRIM(d.D2_LOTECTL) AND l.cod_produto = RTRIM(d.D2_COD);

    /* ---------------- agregados por OP (base para beneficiamento e TSI) ---------------- */
    DROP TABLE IF EXISTS #op;
    SELECT op          = LEFT(d.D3_OP, 11),
           qtd_bruta   = SUM(CASE WHEN d.D3_CF = 'RE1' AND p.estagio = 'BRUTA'       THEN d.D3_QUANT  ELSE 0 END),
           custo_bruta = SUM(CASE WHEN d.D3_CF = 'RE1' AND p.estagio = 'BRUTA'       THEN d.D3_CUSTO1 ELSE 0 END),
           qtd_ben     = SUM(CASE WHEN d.D3_CF = 'PR0' AND p.estagio = 'BENEFICIADA' THEN d.D3_QUANT  ELSE 0 END),
           custo_ben   = SUM(CASE WHEN d.D3_CF = 'PR0' AND p.estagio = 'BENEFICIADA' THEN d.D3_CUSTO1 ELSE 0 END),
           qtd_res     = SUM(CASE WHEN d.D3_CF = 'PR0' AND p.estagio = 'RESIDUO'     THEN d.D3_QUANT  ELSE 0 END),
           lotes_ben   = COUNT(DISTINCT CASE WHEN d.D3_CF = 'PR0' AND p.estagio = 'BENEFICIADA' THEN d.D3_LOTECTL END),
           custo_sem   = SUM(CASE WHEN d.D3_CF = 'RE1' AND p.estagio = 'BENEFICIADA' THEN d.D3_CUSTO1 ELSE 0 END),
           qtd_ins     = SUM(CASE WHEN d.D3_CF = 'RE1' AND p.estagio = 'INSUMO'      THEN d.D3_QUANT  ELSE 0 END),
           custo_ins   = SUM(CASE WHEN d.D3_CF = 'RE1' AND p.estagio = 'INSUMO'      THEN d.D3_CUSTO1 ELSE 0 END),
           qtd_tsi     = SUM(CASE WHEN d.D3_CF = 'PR0' AND p.estagio = 'TRATADA'     THEN d.D3_QUANT  ELSE 0 END),
           custo_tsi   = SUM(CASE WHEN d.D3_CF = 'PR0' AND p.estagio = 'TRATADA'     THEN d.D3_CUSTO1 ELSE 0 END),
           lote_tsi    = MAX(CASE WHEN d.D3_CF = 'PR0' AND p.estagio = 'TRATADA'     THEN RTRIM(d.D3_LOTECTL) END)
    INTO #op
    FROM stg.SD3010 d
    JOIN dw.dim_produto p ON p.cod_produto = RTRIM(d.D3_COD)
    WHERE RTRIM(d.D3_OP) <> '' AND d.D3_ESTORNO <> 'S'
    GROUP BY LEFT(d.D3_OP, 11);

    /* ---------------- fato_beneficiamento ---------------- */
    INSERT dw.fato_beneficiamento (ordem_producao, sk_data_recebimento, sk_data_inicio, sk_data_fim, sk_produto, sk_lote_bruto,
                                   qtd_bruta, qtd_planejada, qtd_beneficiada, qtd_residuo, qtd_lotes_gerados,
                                   rendimento_pct, lead_time_dias, custo_bruta, custo_total)
    SELECT a.op,
           ISNULL(TRY_CAST(NULLIF(RTRIM(rec.dt), '') AS INT), -1),
           ISNULL(TRY_CAST(NULLIF(RTRIM(c.C2_DATPRI), '') AS INT), -1),
           ISNULL(TRY_CAST(NULLIF(RTRIM(c.C2_DATRF), '') AS INT), -1),
           ISNULL(p.sk_produto, -1), ISNULL(lb.sk_lote, -1),
           a.qtd_bruta, c.C2_QUANT, a.qtd_ben, a.qtd_res, a.lotes_ben,
           CASE WHEN a.qtd_bruta > 0 THEN 100.0 * a.qtd_ben / a.qtd_bruta ELSE 0 END,
           ISNULL(DATEDIFF(DAY, TRY_CONVERT(DATE, NULLIF(RTRIM(rec.dt), ''), 112),
                                TRY_CONVERT(DATE, NULLIF(RTRIM(c.C2_DATRF), ''), 112)), 0),
           a.custo_bruta, a.custo_ben
    FROM stg.SC2010 c
    JOIN #op a ON a.op = c.C2_NUM + c.C2_ITEM + c.C2_SEQUEN
    LEFT JOIN dw.dim_produto p ON p.cod_produto = RTRIM(c.C2_PRODUTO)
    OUTER APPLY (SELECT TOP (1) x.sk_lote FROM dw.dim_lote x WHERE x.lote = RTRIM(c.C2_XLOTORI)) lb
    OUTER APPLY (SELECT dt = MIN(s.D3_EMISSAO) FROM stg.SD3010 s
                 WHERE s.D3_LOTECTL = c.C2_XLOTORI AND s.D3_CF = 'DE0') rec
    WHERE c.C2_XTIPO = 'BEN';

    /* ---------------- fato_tsi ---------------- */
    INSERT dw.fato_tsi (ordem_producao, sk_data, sk_produto, sk_lote, receita, qtd_tratada, volume_insumos,
                        custo_semente, custo_insumos, custo_total, dias_laudo_ate_tsi)
    SELECT a.op,
           ISNULL(TRY_CAST(NULLIF(RTRIM(c.C2_DATRF), '') AS INT), -1),
           ISNULL(p.sk_produto, -1), ISNULL(l.sk_lote, -1),
           RTRIM(c.C2_XRECTSI), a.qtd_tsi, a.qtd_ins, a.custo_sem, a.custo_ins, a.custo_tsi,
           DATEDIFF(DAY, l.data_laudo, TRY_CONVERT(DATE, NULLIF(RTRIM(c.C2_DATRF), ''), 112))
    FROM stg.SC2010 c
    JOIN #op a ON a.op = c.C2_NUM + c.C2_ITEM + c.C2_SEQUEN
    LEFT JOIN dw.dim_produto p ON p.cod_produto = RTRIM(c.C2_PRODUTO)
    LEFT JOIN dw.dim_lote    l ON l.lote = a.lote_tsi AND l.cod_produto = RTRIM(c.C2_PRODUTO)
    WHERE c.C2_XTIPO = 'TSI';

    /* ---------------- fato_expedicao ---------------- */
    INSERT dw.fato_expedicao (nota, serie, item, pedido, carga, sk_data_pedido, sk_data_expedicao, sk_cliente, sk_produto,
                              sk_lote, sk_transportadora, cfop, quantidade_kg, preco_kg, valor, custo, margem,
                              dias_pedido_expedicao, dias_validade_restante)
    SELECT RTRIM(d.D2_DOC), RTRIM(d.D2_SERIE), RTRIM(d.D2_ITEM), RTRIM(d.D2_PEDIDO), ISNULL(RTRIM(f.F2_CARGA), ''),
           ISNULL(TRY_CAST(NULLIF(RTRIM(c5.C5_EMISSAO), '') AS INT), -1),
           ISNULL(TRY_CAST(NULLIF(RTRIM(d.D2_EMISSAO), '') AS INT), -1),
           ISNULL(cl.sk_cliente, -1), ISNULL(p.sk_produto, -1), ISNULL(l.sk_lote, -1), ISNULL(t.sk_transportadora, -1),
           RTRIM(d.D2_CF), d.D2_QUANT, d.D2_PRCVEN, d.D2_TOTAL, d.D2_CUSTO1, d.D2_TOTAL - d.D2_CUSTO1,
           ISNULL(DATEDIFF(DAY, TRY_CONVERT(DATE, NULLIF(RTRIM(c5.C5_EMISSAO), ''), 112),
                                TRY_CONVERT(DATE, NULLIF(RTRIM(d.D2_EMISSAO), ''), 112)), 0),
           DATEDIFF(DAY, TRY_CONVERT(DATE, NULLIF(RTRIM(d.D2_EMISSAO), ''), 112), l.validade_teste)
    FROM stg.SD2010 d
    LEFT JOIN stg.SF2010 f  ON f.F2_FILIAL = d.D2_FILIAL AND f.F2_DOC = d.D2_DOC AND f.F2_SERIE = d.D2_SERIE
                           AND f.F2_CLIENTE = d.D2_CLIENTE AND f.F2_LOJA = d.D2_LOJA
    LEFT JOIN stg.SC5010 c5 ON c5.C5_FILIAL = d.D2_FILIAL AND c5.C5_NUM = d.D2_PEDIDO
    LEFT JOIN dw.dim_cliente       cl ON cl.cod_cliente = RTRIM(d.D2_CLIENTE) AND cl.loja = RTRIM(d.D2_LOJA)
    LEFT JOIN dw.dim_produto       p  ON p.cod_produto = RTRIM(d.D2_COD)
    LEFT JOIN dw.dim_lote          l  ON l.lote = RTRIM(d.D2_LOTECTL) AND l.cod_produto = RTRIM(d.D2_COD)
    LEFT JOIN dw.dim_transportadora t ON t.cod_transportadora = RTRIM(f.F2_TRANSP);

    COMMIT;
END
GO

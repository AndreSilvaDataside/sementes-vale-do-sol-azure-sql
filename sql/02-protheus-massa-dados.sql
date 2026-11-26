/* =====================================================================
   Sementes Vale do Sol - Massa de dados ficticia - Safra 25/26
   Pode ser reexecutado: limpa as tabelas e gera tudo de novo (valores aleatorios).

   Fluxo simulado (por lote):
     1. Recebimento de semente bruta do campo de producao      SD3 DE0  (armazem 01)
     2. OP de beneficiamento: consome bruta, produz beneficiada SC2 + SD3 RE1/PR0 (02) + residuo (98)
        (soja sai classificada em 2 peneiras = 2 lotes)
     3. Laudo de laboratorio: germinacao, vigor, pureza, umidade ZA3 / ZA2
        reprovados sao descartados                              SD3 RE0
     4. OP de TSI: consome beneficiada + insumos, produz tratada SC2 + SD3 RE1/PR0 (03)
        insumos entram mensalmente                              SD3 DE0  (04)
     5. Pedido -> carga -> nota de saida                         SC5/SC6, DAK/DAI, SF2/SD2
     6. Saldos finais por lote e por armazem                     SB8, SB2

   Janelas da safra 25/26:
     SOJA : recebimento fev-abr/2025, vendas 15/ago a 10/dez/2025
     MILHO: recebimento jul-ago/2025, vendas dez/2025 a mar/2026
     TRIGO: recebimento set-nov/2025, vendas mar a mai/2026

   Obs.: recebimento simplificado via SD3 (no Protheus real viria da NF de
   entrada SD1/SF1 do modulo de Compras, fora do escopo).
   ===================================================================== */
SET NOCOUNT ON;
SET XACT_ABORT ON;

DROP TABLE IF EXISTS #n, #cult, #ins, #rec, #mun, #cli, #transp, #bru0, #bru, #opb0, #opb,
    #ben0, #ben, #ben1, #lab, #tsi0, #tsi1, #tsi, #tsiins, #ops, #sd3,
    #venda0, #venda, #itens0, #itens1, #itens2, #ped, #fat0, #fat;

BEGIN TRAN;

TRUNCATE TABLE dbo.SD2010; TRUNCATE TABLE dbo.SF2010; TRUNCATE TABLE dbo.DAI010; TRUNCATE TABLE dbo.DAK010;
TRUNCATE TABLE dbo.SC6010; TRUNCATE TABLE dbo.SC5010; TRUNCATE TABLE dbo.ZA3010; TRUNCATE TABLE dbo.ZA2010;
TRUNCATE TABLE dbo.SB2010; TRUNCATE TABLE dbo.SB8010; TRUNCATE TABLE dbo.SD3010; TRUNCATE TABLE dbo.SC2010;
TRUNCATE TABLE dbo.SA4010; TRUNCATE TABLE dbo.SA1010; TRUNCATE TABLE dbo.ZA4010; TRUNCATE TABLE dbo.SB1010;
TRUNCATE TABLE dbo.ZA1010; TRUNCATE TABLE dbo.NNR010; TRUNCATE TABLE dbo.SBM010;

-- Tabela auxiliar de numeros
SELECT TOP (3000) n = CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS INT)
INTO #n FROM sys.all_objects a CROSS JOIN sys.all_objects b;

/* =====================================================================
   PARAMETROS POR CULTIVAR
   ===================================================================== */
CREATE TABLE #cult (
    cod VARCHAR(6), nome VARCHAR(20), cultura VARCHAR(10), sigla CHAR(2), grpmat VARCHAR(5), pms FLOAT,
    nlotes INT, qmin FLOAT, qmax FLOAT, rec_ini DATE, rec_jan INT,           -- recebimento
    rend_min FLOAT, rend_max FLOAT, rend_pad FLOAT, custo_bru FLOAT,          -- beneficiamento
    germ_min FLOAT, val_meses INT,                                            -- laboratorio
    p_tsi FLOAT, frac_min FLOAT, receita VARCHAR(6),                          -- TSI
    venda_ini DATE, venda_fim DATE, chunk_min FLOAT, chunk_max FLOAT,         -- vendas
    preco_ben FLOAT, preco_tsi FLOAT
);
INSERT #cult VALUES
('VS5810','VSL 5810','SOJA','SJ','5.8',165, 15, 80000,220000,'2025-02-05',80, 0.80,0.90,0.86, 3.10, 80,9, 0.65,0.50,'RSOJA1', '2025-08-15','2025-12-10', 8000,25000,  6.80, 8.40),
('VS6210','VSL 6210','SOJA','SJ','6.2',172, 15, 80000,220000,'2025-02-05',80, 0.80,0.90,0.86, 3.15, 80,9, 0.65,0.50,'RSOJA1', '2025-08-15','2025-12-10', 8000,25000,  6.90, 8.50),
('VS6703','VSL 6703','SOJA','SJ','6.7',180, 15, 80000,220000,'2025-02-05',80, 0.80,0.90,0.86, 3.05, 80,9, 0.65,0.50,'RSOJA1', '2025-08-15','2025-12-10', 8000,25000,  6.70, 8.30),
('VS7115','VSL 7115','SOJA','SJ','7.1',158, 15, 80000,220000,'2025-02-05',80, 0.80,0.90,0.86, 3.20, 80,9, 0.65,0.50,'RSOJA1', '2025-08-15','2025-12-10', 8000,25000,  7.10, 8.70),
('VSM301','VSL M301','MILHO','MI','PREC',330, 8, 40000, 90000,'2025-07-01',50, 0.85,0.92,0.88, 9.50, 85,8, 1.00,1.00,'RMILH1', '2025-12-01','2026-03-10', 2000, 8000, 38.00,42.00),
('VSM455','VSL M455','MILHO','MI','NORM',345, 8, 40000, 90000,'2025-07-01',50, 0.85,0.92,0.88, 9.80, 85,8, 1.00,1.00,'RMILH1', '2025-12-01','2026-03-10', 2000, 8000, 39.50,43.50),
('VST110','VSL AURORA','TRIGO','TR','MED', 38, 8, 60000,150000,'2025-09-15',60, 0.82,0.90,0.86, 1.75, 80,6, 0.35,0.60,'RTRIG1', '2026-03-01','2026-05-31', 8000,20000,  3.60, 4.40),
('VST220','VSL SERRA','TRIGO','TR','PREC', 36, 8, 60000,150000,'2025-09-15',60, 0.82,0.90,0.86, 1.80, 80,6, 0.35,0.60,'RTRIG1', '2026-03-01','2026-05-31', 8000,20000,  3.70, 4.50);

-- Insumos de TSI
CREATE TABLE #ins (cod VARCHAR(15), descr VARCHAR(30), um VARCHAR(2), custo FLOAT);
INSERT #ins VALUES
('INS-FUNG01','FUNGICIDA TS GENERICO','L',95),
('INS-INSE01','INSETICIDA TS GENERICO','L',140),
('INS-POLI01','POLIMERO DE RECOBRIMENTO','L',28),
('INS-INOC01','INOCULANTE LIQUIDO SOJA','L',45),
('INS-PO0001','PO SECANTE GRAFITE','KG',6);

-- Receitas de TSI (dose por 100 kg de semente)
CREATE TABLE #rec (cod VARCHAR(6), item VARCHAR(2), descr VARCHAR(30), cultura VARCHAR(10), insumo VARCHAR(15), dose FLOAT);
INSERT #rec VALUES
('RSOJA1','01','TSI SOJA PADRAO','SOJA','INS-FUNG01',0.20),
('RSOJA1','02','TSI SOJA PADRAO','SOJA','INS-INSE01',0.25),
('RSOJA1','03','TSI SOJA PADRAO','SOJA','INS-POLI01',0.15),
('RSOJA1','04','TSI SOJA PADRAO','SOJA','INS-INOC01',0.20),
('RSOJA1','05','TSI SOJA PADRAO','SOJA','INS-PO0001',0.15),
('RMILH1','01','TSI MILHO PADRAO','MILHO','INS-FUNG01',0.15),
('RMILH1','02','TSI MILHO PADRAO','MILHO','INS-INSE01',0.30),
('RMILH1','03','TSI MILHO PADRAO','MILHO','INS-POLI01',0.10),
('RTRIG1','01','TSI TRIGO PADRAO','TRIGO','INS-FUNG01',0.20),
('RTRIG1','02','TSI TRIGO PADRAO','TRIGO','INS-INSE01',0.10),
('RTRIG1','03','TSI TRIGO PADRAO','TRIGO','INS-POLI01',0.10);

/* =====================================================================
   CADASTROS
   ===================================================================== */
INSERT dbo.SBM010 (BM_FILIAL, BM_GRUPO, BM_DESC) VALUES
('01','0001','SEMENTE BRUTA'),
('01','0002','SEMENTE BENEFICIADA'),
('01','0003','SEMENTE TRATADA TSI'),
('01','0004','INSUMOS TSI'),
('01','0005','RESIDUOS');

INSERT dbo.NNR010 (NNR_FILIAL, NNR_CODIGO, NNR_DESCRI) VALUES
('01','01','SEMENTE BRUTA'),
('01','02','SEMENTE BENEFICIADA'),
('01','03','SEMENTE TRATADA TSI'),
('01','04','INSUMOS TSI'),
('01','98','RESIDUO/DESCARTE');

INSERT dbo.ZA1010 (ZA1_FILIAL, ZA1_COD, ZA1_DESC, ZA1_CULTUR, ZA1_OBTENT, ZA1_GRPMAT, ZA1_RNC, ZA1_PMS)
SELECT '01', cod, nome, cultura, 'OBTENTORA PARCEIRA FICTICIA', grpmat,
       RIGHT('0000000000' + CAST(40000 + ROW_NUMBER() OVER (ORDER BY cod) * 137 AS VARCHAR(10)), 10), pms
FROM #cult;

INSERT dbo.SB1010 (B1_FILIAL, B1_COD, B1_DESC, B1_TIPO, B1_UM, B1_LOCPAD, B1_GRUPO, B1_RASTRO, B1_PRV1, B1_CUSTD, B1_XCULTIV, B1_XESTAG)
SELECT '01', e.prefixo + c.cod, LEFT('SEM ' + c.cultura + ' ' + c.nome + ' ' + e.sufixo, 30), e.tipo, 'KG', e.loc, e.grupo, 'L',
       CASE e.estag WHEN 'BEN' THEN c.preco_ben WHEN 'TSI' THEN c.preco_tsi ELSE 0 END,
       CASE e.estag WHEN 'BRU' THEN c.custo_bru ELSE 0 END,
       c.cod, e.estag
FROM #cult c
CROSS JOIN (VALUES ('BRU','BRU-','BRUTA','MP','01','0001'),
                   ('BEN','BEN-','BENEF','PA','02','0002'),
                   ('TSI','TSI-','TSI',  'PA','03','0003')) e(estag, prefixo, sufixo, tipo, loc, grupo);

INSERT dbo.SB1010 (B1_FILIAL, B1_COD, B1_DESC, B1_TIPO, B1_UM, B1_LOCPAD, B1_GRUPO, B1_RASTRO, B1_CUSTD, B1_XESTAG)
SELECT '01', cod, descr, 'MP', um, '04', '0004', 'N', custo, 'INS' FROM #ins
UNION ALL
SELECT '01', 'RES-BENEF', 'RESIDUO DE BENEFICIAMENTO', 'SP', 'KG', '98', '0005', 'N', 0, 'RES';

INSERT dbo.ZA4010 (ZA4_FILIAL, ZA4_COD, ZA4_ITEM, ZA4_DESC, ZA4_CULTUR, ZA4_INSUMO, ZA4_DOSE)
SELECT '01', cod, item, descr, cultura, insumo, dose FROM #rec;

-- Municipios atendidos
CREATE TABLE #mun (id INT, mun VARCHAR(30), uf CHAR(2));
INSERT #mun VALUES
(1,'SAO JOSE DOS CAMPOS','SP'),(2,'TAUBATE','SP'),(3,'ITAPEVA','SP'),(4,'CAPAO BONITO','SP'),
(5,'ORLANDIA','SP'),(6,'UBERABA','MG'),(7,'UNAI','MG'),(8,'PATOS DE MINAS','MG'),
(9,'RIO VERDE','GO'),(10,'JATAI','GO'),(11,'CRISTALINA','GO'),(12,'DOURADOS','MS'),
(13,'MARACAJU','MS'),(14,'PONTA GROSSA','PR'),(15,'CASTRO','PR'),(16,'GUARAPUAVA','PR');

-- Clientes: 75% produtores rurais (CPF), 25% revendas (CNPJ). Nomes e documentos ficticios.
SELECT k.n,
       revenda = CASE WHEN k.n % 4 = 0 THEN 1 ELSE 0 END,
       nome1 = CHOOSE(1 + (k.n * 7) % 20, 'JOAO','ANTONIO','CARLOS','MARIA','ANA','PAULO','LUIZ','JOSE','MARCOS','PEDRO',
                      'LUCIA','FERNANDO','RICARDO','SANDRA','EDUARDO','ROBERTO','CLAUDIA','RAFAEL','SERGIO','HELENA'),
       sobre1 = CHOOSE(1 + (k.n * 11) % 20, 'OLIVEIRA','SOUZA','PEREIRA','LIMA','CARVALHO','RIBEIRO','ALMEIDA','BARBOSA','ROCHA','DIAS',
                      'MOREIRA','CAMPOS','TEIXEIRA','FREITAS','VIEIRA','MENDES','CASTRO','NUNES','MOURA','BORGES'),
       sobre2 = CHOOSE(1 + (k.n * 3) % 15, 'SILVA','SANTOS','COSTA','MARTINS','ARAUJO','GOMES','MACHADO','LOPES','FARIAS','PINTO',
                      'CORREA','CARDOSO','MELO','REIS','AZEVEDO'),
       pref   = CHOOSE(1 + (k.n / 4) % 4, 'AGROPECUARIA','CEREALISTA','COMERCIAL AGRICOLA','AGRO INSUMOS'),
       mun_id = 1 + (k.n * 5) % 16,
       doc_r1 = ABS(CHECKSUM(NEWID())) % 100000000,
       doc_r2 = ABS(CHECKSUM(NEWID())) % 1000,
       doc_r3 = ABS(CHECKSUM(NEWID())) % 100
INTO #cli
FROM #n k WHERE k.n <= 70;

INSERT dbo.SA1010 (A1_FILIAL, A1_COD, A1_LOJA, A1_NOME, A1_NREDUZ, A1_PESSOA, A1_TIPO, A1_CGC, A1_MUN, A1_EST)
SELECT '01', RIGHT('000000' + CAST(c.n AS VARCHAR(6)), 6), '01',
       LEFT(CASE WHEN c.revenda = 1 THEN c.pref + ' ' + c.sobre1 + ' LTDA'
                 ELSE c.nome1 + ' ' + c.sobre1 + ' ' + c.sobre2 END, 40),
       LEFT(CASE WHEN c.revenda = 1 THEN c.pref + ' ' + c.sobre1 ELSE c.nome1 + ' ' + c.sobre1 END, 20),
       CASE WHEN c.revenda = 1 THEN 'J' ELSE 'F' END,
       CASE WHEN c.revenda = 1 THEN 'R' ELSE 'L' END,
       CASE WHEN c.revenda = 1
            THEN RIGHT('00000000' + CAST(c.doc_r1 AS VARCHAR(8)), 8) + '0001' + RIGHT('00' + CAST(c.doc_r3 AS VARCHAR(2)), 2)
            ELSE RIGHT('00000000' + CAST(c.doc_r1 AS VARCHAR(8)), 8) + RIGHT('000' + CAST(c.doc_r2 AS VARCHAR(3)), 3) END,
       m.mun, m.uf
FROM #cli c JOIN #mun m ON m.id = c.mun_id;

CREATE TABLE #transp (idx INT, cod VARCHAR(6), nome VARCHAR(40), cgc VARCHAR(14));
INSERT #transp VALUES
(1,'000001','TRANSPORTES SERRA AZUL LTDA','11222333000101'),
(2,'000002','RODOVIARIO VALE VERDE LTDA','22333444000102'),
(3,'000003','TRANSLOG CAMPO ABERTO LTDA','33444555000103'),
(4,'000004','EXPRESSO PLANALTO AGRO LTDA','44555666000104'),
(5,'000005','CARGAS HORIZONTE SUL LTDA','55666777000105');
INSERT dbo.SA4010 (A4_FILIAL, A4_COD, A4_NOME, A4_CGC) SELECT '01', cod, nome, cgc FROM #transp;

/* =====================================================================
   1. RECEBIMENTO DE SEMENTE BRUTA
   ===================================================================== */
SELECT c.cod AS cultivar, c.sigla, k.n,
       qtd      = ROUND(c.qmin + (c.qmax - c.qmin) * RAND(CHECKSUM(NEWID())), -2),
       dt       = DATEADD(DAY, ABS(CHECKSUM(NEWID())) % c.rec_jan, c.rec_ini),
       custo_kg = ROUND(c.custo_bru * (0.95 + 0.10 * RAND(CHECKSUM(NEWID()))), 4),
       r_cat    = ABS(CHECKSUM(NEWID())) % 100,
       r_campo  = ABS(CHECKSUM(NEWID())) % 12
INTO #bru0
FROM #cult c JOIN #n k ON k.n <= c.nlotes;

SELECT b.cultivar, b.sigla, b.qtd, b.dt, b.custo_kg,
       lote  = 'B' + b.sigla + RIGHT('0000' + CAST(ROW_NUMBER() OVER (PARTITION BY b.sigla ORDER BY b.dt, b.cultivar, b.n) AS VARCHAR(4)), 4),
       categ = CASE WHEN b.r_cat < 10 THEN 'C2' WHEN b.r_cat < 60 THEN 'S1' ELSE 'S2' END,
       campo = CHOOSE(b.r_campo + 1, 'FAZ. BOA VISTA','FAZ. SANTA RITA','FAZ. SAO BENTO','FAZ. AGUA LIMPA',
                      'FAZ. TRES MARIAS','FAZ. PALMEIRAS','FAZ. RECANTO','FAZ. BELA VISTA',
                      'FAZ. SANTA FE','FAZ. ESPERANCA','FAZ. CAPAO ALTO','FAZ. SERRINHA')
INTO #bru
FROM #bru0 b;

/* =====================================================================
   2. BENEFICIAMENTO (uma OP por lote bruto)
   ===================================================================== */
SELECT b.lote AS lote_bru, b.cultivar, b.sigla, b.categ, b.campo, b.qtd AS qtd_bru, b.custo_kg AS custo_bru_kg,
       c.cultura, c.rend_pad,
       dt_ini = DATEADD(DAY, 3 + ABS(CHECKSUM(NEWID())) % 18, b.dt),
       dur    = 1 + ABS(CHECKSUM(NEWID())) % 3,
       rend   = c.rend_min + (c.rend_max - c.rend_min) * RAND(CHECKSUM(NEWID())),
       split  = CASE WHEN c.cultura = 'SOJA' THEN 0.45 + 0.20 * RAND(CHECKSUM(NEWID())) ELSE 1.0 END,
       r_pen  = ABS(CHECKSUM(NEWID())) % 2
INTO #opb0
FROM #bru b JOIN #cult c ON c.cod = b.cultivar;

SELECT o.*,
       dt_fim      = DATEADD(DAY, o.dur, o.dt_ini),
       qtd_ben     = ROUND(o.qtd_bru * o.rend, 0),
       qtd_res     = o.qtd_bru - ROUND(o.qtd_bru * o.rend, 0),
       custo_total = o.qtd_bru * o.custo_bru_kg + o.qtd_bru * 0.22,   -- R$ 0,22/kg de custo de processo
       pen2        = CASE WHEN o.r_pen = 0 THEN '5.5' ELSE '6.5' END
INTO #opb
FROM #opb0 o;

-- Lotes beneficiados (soja: 2 peneiras por OP)
SELECT o.lote_bru, o.cultivar, o.sigla, o.categ, o.campo, o.dt_fim, x.seq,
       peneira  = CASE WHEN x.seq = 1 THEN CASE WHEN o.split < 1 THEN '6.0' ELSE '' END ELSE o.pen2 END,
       qtd      = CASE WHEN x.seq = 1 THEN ROUND(o.qtd_ben * o.split, 0) ELSE o.qtd_ben - ROUND(o.qtd_ben * o.split, 0) END,
       custo_kg = o.custo_total / o.qtd_ben
INTO #ben0
FROM #opb o CROSS JOIN (VALUES (1), (2)) x(seq)
WHERE x.seq = 1 OR o.split < 1;

SELECT b.*,
       lote_ben = b.sigla + '26' + RIGHT('000' + CAST(ROW_NUMBER() OVER (PARTITION BY b.sigla ORDER BY b.dt_fim, b.lote_bru, b.seq) AS VARCHAR(3)), 3)
INTO #ben
FROM #ben0 b;

/* =====================================================================
   3. LABORATORIO (laudo por lote beneficiado)
   ===================================================================== */
SELECT b.*, c.germ_min, c.val_meses, c.cultura,
       dt_laudo = DATEADD(DAY, 2 + ABS(CHECKSUM(NEWID())) % 6, b.dt_fim),
       germ0    = c.germ_min + 2 + 13 * RAND(CHECKSUM(NEWID()))
                  - CASE WHEN ABS(CHECKSUM(NEWID())) % 10 = 0 THEN 8 ELSE 0 END,   -- ~10% dos lotes com problema
       pureza   = ROUND(98.8 + 1.1 * RAND(CHECKSUM(NEWID())), 1),
       umid     = ROUND(10.5 + 2.3 * RAND(CHECKSUM(NEWID())), 1),
       vig_desc = 3 + 8 * RAND(CHECKSUM(NEWID()))
INTO #lab
FROM #ben b JOIN #cult c ON c.cod = b.cultivar;

SELECT l.*,
       germ    = ROUND(CASE WHEN l.germ0 > 99 THEN 99 ELSE l.germ0 END, 0),
       vigor   = ROUND((CASE WHEN l.germ0 > 99 THEN 99 ELSE l.germ0 END) - l.vig_desc, 0),
       result  = CASE WHEN ROUND(l.germ0, 0) >= l.germ_min THEN 'A' ELSE 'R' END,
       dt_valt = DATEADD(MONTH, l.val_meses, l.dt_laudo),
       laudo   = 'LA' + RIGHT('000000' + CAST(ROW_NUMBER() OVER (ORDER BY l.dt_laudo, l.lote_ben) AS VARCHAR(6)), 6)
INTO #ben1
FROM #lab l;

/* =====================================================================
   4. TSI (tratamento de sementes industrial) dos lotes aprovados
   ===================================================================== */
SELECT b.lote_ben, b.cultivar, b.sigla, b.categ, b.campo, b.peneira, b.qtd AS qtd_ben, b.custo_kg AS custo_ben_kg,
       b.dt_laudo, b.dt_valt, c.receita, c.venda_ini, c.venda_fim,
       trata = CASE WHEN RAND(CHECKSUM(NEWID())) < c.p_tsi THEN 1 ELSE 0 END,
       frac  = c.frac_min + (1 - c.frac_min) * RAND(CHECKSUM(NEWID())),
       desloc = ABS(CHECKSUM(NEWID())) % 60
INTO #tsi0
FROM #ben1 b JOIN #cult c ON c.cod = b.cultivar
WHERE b.result = 'A';

SELECT t.*,
       base = CASE WHEN DATEADD(DAY, 2, t.dt_laudo) > DATEADD(DAY, -15, t.venda_ini)
                   THEN DATEADD(DAY, 2, t.dt_laudo) ELSE DATEADD(DAY, -15, t.venda_ini) END
INTO #tsi1
FROM #tsi0 t WHERE t.trata = 1;

SELECT t.lote_ben, t.cultivar, t.sigla, t.categ, t.campo, t.peneira, t.custo_ben_kg, t.dt_valt, t.receita,
       lote_tsi = t.lote_ben + 'T',
       qtd_tsi  = ROUND(t.qtd_ben * t.frac, 0),
       dt_tsi   = CASE WHEN DATEADD(DAY, t.desloc, t.base) > DATEADD(DAY, -5, t.venda_fim)
                       THEN DATEADD(DAY, -5, t.venda_fim) ELSE DATEADD(DAY, t.desloc, t.base) END
INTO #tsi
FROM #tsi1 t;

-- Consumo de insumos por OP de TSI
SELECT t.lote_ben, t.dt_tsi, r.insumo, i.custo,
       qtd = ROUND(r.dose * t.qtd_tsi / 100.0, 3)
INTO #tsiins
FROM #tsi t JOIN #rec r ON r.cod = t.receita JOIN #ins i ON i.cod = r.insumo;

/* =====================================================================
   NUMERACAO DAS OPs (beneficiamento + TSI, em ordem cronologica)
   ===================================================================== */
SELECT tipo, chave, dt_ini,
       num = RIGHT('000000' + CAST(ROW_NUMBER() OVER (ORDER BY dt_ini, tipo, chave) AS VARCHAR(6)), 6)
INTO #ops
FROM (SELECT 'BEN' AS tipo, lote_bru AS chave, dt_ini FROM #opb
      UNION ALL
      SELECT 'TSI', lote_ben, dt_tsi FROM #tsi) x;

INSERT dbo.SC2010 (C2_FILIAL, C2_NUM, C2_ITEM, C2_SEQUEN, C2_PRODUTO, C2_LOCAL, C2_QUANT, C2_QUJE, C2_PERDA,
                   C2_EMISSAO, C2_DATPRI, C2_DATPRF, C2_DATRF, C2_TPOP, C2_XTIPO, C2_XLOTORI, C2_XRECTSI)
SELECT '01', p.num, '01', '001', 'BEN-' + o.cultivar, '02',
       ROUND(o.qtd_bru * o.rend_pad, 0), o.qtd_ben, o.qtd_res,
       CONVERT(CHAR(8), DATEADD(DAY, -1, o.dt_ini), 112), CONVERT(CHAR(8), o.dt_ini, 112),
       CONVERT(CHAR(8), DATEADD(DAY, 2, o.dt_ini), 112), CONVERT(CHAR(8), o.dt_fim, 112),
       'F', 'BEN', o.lote_bru, ''
FROM #opb o JOIN #ops p ON p.tipo = 'BEN' AND p.chave = o.lote_bru
UNION ALL
SELECT '01', p.num, '01', '001', 'TSI-' + t.cultivar, '03',
       t.qtd_tsi, t.qtd_tsi, 0,
       CONVERT(CHAR(8), DATEADD(DAY, -1, t.dt_tsi), 112), CONVERT(CHAR(8), t.dt_tsi, 112),
       CONVERT(CHAR(8), t.dt_tsi, 112), CONVERT(CHAR(8), t.dt_tsi, 112),
       'F', 'TSI', t.lote_ben, t.receita
FROM #tsi t JOIN #ops p ON p.tipo = 'TSI' AND p.chave = t.lote_ben
ORDER BY 2;

/* =====================================================================
   MOVIMENTOS INTERNOS (SD3)
   ord: 1 entradas, 2 requisicoes, 3 producoes, 4 descartes
   ===================================================================== */
CREATE TABLE #sd3 (ord INT, tm VARCHAR(3), cod VARCHAR(15), qtd FLOAT, cf VARCHAR(3), op VARCHAR(14),
                   loc VARCHAR(2), doc VARCHAR(9), dt DATE, lote VARCHAR(10), dtvalid DATE, custo FLOAT);

-- Recebimento bruto
INSERT #sd3
SELECT 1, '001', 'BRU-' + cultivar, qtd, 'DE0', '', '01',
       'REC' + RIGHT('000000' + CAST(ROW_NUMBER() OVER (ORDER BY dt, lote) AS VARCHAR(6)), 6),
       dt, lote, DATEADD(YEAR, 1, dt), qtd * custo_kg
FROM #bru;

-- OP de beneficiamento: requisicao do bruto
INSERT #sd3
SELECT 2, '999', 'BRU-' + o.cultivar, o.qtd_bru, 'RE1', p.num + '01001', '01', p.num, o.dt_ini, o.lote_bru, NULL,
       o.qtd_bru * o.custo_bru_kg
FROM #opb o JOIN #ops p ON p.tipo = 'BEN' AND p.chave = o.lote_bru;

-- OP de beneficiamento: producao dos lotes beneficiados
INSERT #sd3
SELECT 3, '010', 'BEN-' + b.cultivar, b.qtd, 'PR0', p.num + '01001', '02', p.num, b.dt_fim, b.lote_ben, b.dt_valt,
       b.qtd * b.custo_kg
FROM #ben1 b JOIN #ops p ON p.tipo = 'BEN' AND p.chave = b.lote_bru;

-- OP de beneficiamento: residuo
INSERT #sd3
SELECT 3, '010', 'RES-BENEF', o.qtd_res, 'PR0', p.num + '01001', '98', p.num, o.dt_fim, '', NULL, 0
FROM #opb o JOIN #ops p ON p.tipo = 'BEN' AND p.chave = o.lote_bru;

-- Descarte dos lotes reprovados no laboratorio
INSERT #sd3
SELECT 4, '501', 'BEN-' + b.cultivar, b.qtd, 'RE0', '', '02',
       'DSC' + RIGHT('000000' + CAST(ROW_NUMBER() OVER (ORDER BY b.dt_laudo, b.lote_ben) AS VARCHAR(6)), 6),
       DATEADD(DAY, 3, b.dt_laudo), b.lote_ben, b.dt_valt, b.qtd * b.custo_kg
FROM #ben1 b WHERE b.result = 'R';

-- Entrada mensal de insumos (5% acima do consumo do mes)
INSERT #sd3
SELECT 1, '001', g.insumo, g.qtd, 'DE0', '', '04',
       'INS' + RIGHT('000000' + CAST(ROW_NUMBER() OVER (ORDER BY g.mes, g.insumo) AS VARCHAR(6)), 6),
       g.mes, '', NULL, g.qtd * g.custo
FROM (SELECT insumo, custo, mes = DATEFROMPARTS(YEAR(dt_tsi), MONTH(dt_tsi), 1), qtd = CEILING(SUM(qtd) * 1.05)
      FROM #tsiins GROUP BY insumo, custo, DATEFROMPARTS(YEAR(dt_tsi), MONTH(dt_tsi), 1)) g;

-- OP de TSI: requisicao da semente beneficiada
INSERT #sd3
SELECT 2, '999', 'BEN-' + t.cultivar, t.qtd_tsi, 'RE1', p.num + '01001', '02', p.num, t.dt_tsi, t.lote_ben, t.dt_valt,
       t.qtd_tsi * t.custo_ben_kg
FROM #tsi t JOIN #ops p ON p.tipo = 'TSI' AND p.chave = t.lote_ben;

-- OP de TSI: requisicao dos insumos
INSERT #sd3
SELECT 2, '999', i.insumo, i.qtd, 'RE1', p.num + '01001', '04', p.num, i.dt_tsi, '', NULL, i.qtd * i.custo
FROM #tsiins i JOIN #ops p ON p.tipo = 'TSI' AND p.chave = i.lote_ben;

-- OP de TSI: producao da semente tratada (custo = semente + insumos + R$ 0,08/kg de servico)
INSERT #sd3
SELECT 3, '010', 'TSI-' + t.cultivar, t.qtd_tsi, 'PR0', p.num + '01001', '03', p.num, t.dt_tsi, t.lote_tsi, t.dt_valt,
       t.qtd_tsi * t.custo_ben_kg + ISNULL(ci.custo_ins, 0) + t.qtd_tsi * 0.08
FROM #tsi t
JOIN #ops p ON p.tipo = 'TSI' AND p.chave = t.lote_ben
LEFT JOIN (SELECT lote_ben, custo_ins = SUM(qtd * custo) FROM #tsiins GROUP BY lote_ben) ci ON ci.lote_ben = t.lote_ben;

INSERT dbo.SD3010 (D3_FILIAL, D3_TM, D3_COD, D3_UM, D3_QUANT, D3_CF, D3_OP, D3_LOCAL, D3_DOC, D3_EMISSAO,
                   D3_LOTECTL, D3_DTVALID, D3_CUSTO1, D3_NUMSEQ)
SELECT '01', s.tm, s.cod, b.B1_UM, ROUND(s.qtd, 3), s.cf, s.op, s.loc, s.doc, CONVERT(CHAR(8), s.dt, 112),
       s.lote, ISNULL(CONVERT(CHAR(8), s.dtvalid, 112), ''), ROUND(s.custo, 2),
       RIGHT('000000' + CAST(ROW_NUMBER() OVER (ORDER BY s.dt, s.ord, s.doc, s.cod, s.lote) AS VARCHAR(6)), 6)
FROM #sd3 s JOIN dbo.SB1010 b ON b.B1_COD = s.cod
ORDER BY s.dt, s.ord, s.doc, s.cod, s.lote;

/* =====================================================================
   LOTES (ZA2) E LAUDOS (ZA3)
   ===================================================================== */
INSERT dbo.ZA2010 (ZA2_FILIAL, ZA2_LOTE, ZA2_PRODUT, ZA2_SAFRA, ZA2_CATEG, ZA2_PENEIR, ZA2_LOTORI, ZA2_CAMPO, ZA2_STATUS, ZA2_DTVALT)
SELECT '01', lote, 'BRU-' + cultivar, '2526', categ, '', '', campo, 'N', ''
FROM #bru
UNION ALL
SELECT '01', lote_ben, 'BEN-' + cultivar, '2526', categ, peneira, lote_bru, campo, result, CONVERT(CHAR(8), dt_valt, 112)
FROM #ben1
UNION ALL
SELECT '01', lote_tsi, 'TSI-' + cultivar, '2526', categ, peneira, lote_ben, campo, 'A', CONVERT(CHAR(8), dt_valt, 112)
FROM #tsi;

INSERT dbo.ZA3010 (ZA3_FILIAL, ZA3_LAUDO, ZA3_LOTE, ZA3_PRODUT, ZA3_DATA, ZA3_GERMIN, ZA3_VIGOR, ZA3_PUREZA, ZA3_UMIDAD, ZA3_RESULT)
SELECT '01', laudo, lote_ben, 'BEN-' + cultivar, CONVERT(CHAR(8), dt_laudo, 112), germ, vigor, pureza, umid, result
FROM #ben1
ORDER BY laudo;

/* =====================================================================
   5. VENDAS E EXPEDICAO
   ===================================================================== */
-- Estoque vendavel: lotes tratados + sobra nao tratada dos lotes aprovados
SELECT v.*, c.venda_ini, c.venda_fim, c.preco_ben, c.preco_tsi,
       qtd_vend = ROUND(v.qtd * (0.85 + 0.15 * RAND(CHECKSUM(NEWID()))), 0),   -- vende 85% a 100% do lote
       chunk    = c.chunk_min + (c.chunk_max - c.chunk_min) * RAND(CHECKSUM(NEWID()))
INTO #venda0
FROM (
    SELECT lote = t.lote_tsi, cod = 'TSI-' + t.cultivar, loc = '03', t.cultivar, qtd = s.qtd,
           custo_kg = s.custo / s.qtd, disp = DATEADD(DAY, 1, t.dt_tsi), tipo = 'TSI'
    FROM #tsi t JOIN #sd3 s ON s.lote = t.lote_tsi AND s.cf = 'PR0'
    UNION ALL
    SELECT b.lote_ben, 'BEN-' + b.cultivar, '02', b.cultivar, b.qtd - ISNULL(t.qtd_tsi, 0),
           b.custo_kg, DATEADD(DAY, 1, b.dt_laudo), 'BEN'
    FROM #ben1 b LEFT JOIN #tsi t ON t.lote_ben = b.lote_ben
    WHERE b.result = 'A' AND b.qtd - ISNULL(t.qtd_tsi, 0) > 0
) v
JOIN #cult c ON c.cod = v.cultivar;

SELECT v.*, nchunk = CAST(CEILING(v.qtd_vend / v.chunk) AS INT)
INTO #venda
FROM #venda0 v WHERE v.qtd_vend >= 1000;

-- Cada pedaco do lote vira um item de pedido
SELECT v.lote, v.cod, v.loc, v.cultivar, v.tipo, v.custo_kg, v.venda_ini, v.venda_fim, v.preco_ben, v.preco_tsi, k.n,
       qtd = CASE WHEN k.n < v.nchunk THEN FLOOR(v.qtd_vend / v.nchunk)
                  ELSE v.qtd_vend - FLOOR(v.qtd_vend / v.nchunk) * (v.nchunk - 1) END,
       d0  = CASE WHEN v.disp > v.venda_ini THEN v.disp ELSE v.venda_ini END
INTO #itens0
FROM #venda v JOIN #n k ON k.n <= v.nchunk;

SELECT i.*,
       dt_ped   = DATEADD(DAY, CASE WHEN DATEDIFF(DAY, i.d0, i.venda_fim) > 0
                                    THEN ABS(CHECKSUM(NEWID())) % (DATEDIFF(DAY, i.d0, i.venda_fim) + 1) ELSE 0 END, i.d0),
       cli_idx  = 1 + ABS(CHECKSUM(NEWID())) % 70,
       tr_idx   = 1 + ABS(CHECKSUM(NEWID())) % 5,
       r_cond   = ABS(CHECKSUM(NEWID())) % 4,
       fator_pr = 0.94 + 0.12 * RAND(CHECKSUM(NEWID())),
       faturado = CASE WHEN ABS(CHECKSUM(NEWID())) % 100 < 2 THEN 0 ELSE 1 END,   -- ~2% em aberto
       lead     = 1 + ABS(CHECKSUM(NEWID())) % 6
INTO #itens1
FROM #itens0 i;

SELECT i.lote, i.cod, i.loc, i.tipo, i.custo_kg, i.qtd, i.dt_ped, i.faturado,
       dt_exp  = DATEADD(DAY, i.lead, i.dt_ped),
       preco   = ROUND(CASE i.tipo WHEN 'TSI' THEN i.preco_tsi ELSE i.preco_ben END * i.fator_pr, 2),
       condpag = CHOOSE(i.r_cond + 1, '001', '030', '060', '180'),
       cliente = RIGHT('000000' + CAST(i.cli_idx AS VARCHAR(6)), 6),
       uf      = m.uf,
       transp  = t.cod,
       pedido  = RIGHT('000000' + CAST(ROW_NUMBER() OVER (ORDER BY i.dt_ped, i.lote, i.n) AS VARCHAR(6)), 6)
INTO #ped
FROM #itens1 i
JOIN #cli c   ON c.n = i.cli_idx
JOIN #mun m   ON m.id = c.mun_id
JOIN #transp t ON t.idx = i.tr_idx;

-- Cargas: pedidos do mesmo dia e transportadora agrupados em ~30 t por veiculo
SELECT p.*,
       bucket = CAST(CEILING(SUM(p.qtd) OVER (PARTITION BY p.dt_exp, p.transp ORDER BY p.pedido ROWS UNBOUNDED PRECEDING) / 30000.0) AS INT)
INTO #fat0
FROM #ped p WHERE p.faturado = 1;

SELECT f.*,
       carga = RIGHT('000000' + CAST(DENSE_RANK() OVER (ORDER BY f.dt_exp, f.transp, f.bucket) AS VARCHAR(6)), 6),
       nota  = RIGHT('000000000' + CAST(ROW_NUMBER() OVER (ORDER BY f.dt_exp, f.pedido) AS VARCHAR(9)), 9)
INTO #fat
FROM #fat0 f;

INSERT dbo.SC5010 (C5_FILIAL, C5_NUM, C5_TIPO, C5_CLIENTE, C5_LOJACLI, C5_EMISSAO, C5_TRANSP, C5_CONDPAG, C5_NOTA, C5_SERIE)
SELECT '01', p.pedido, 'N', p.cliente, '01', CONVERT(CHAR(8), p.dt_ped, 112), p.transp, p.condpag,
       ISNULL(f.nota, ''), CASE WHEN f.nota IS NULL THEN '' ELSE '1' END
FROM #ped p LEFT JOIN #fat f ON f.pedido = p.pedido
ORDER BY p.pedido;

INSERT dbo.SC6010 (C6_FILIAL, C6_NUM, C6_ITEM, C6_PRODUTO, C6_QTDVEN, C6_PRCVEN, C6_VALOR, C6_TES, C6_LOCAL,
                   C6_LOTECTL, C6_ENTREG, C6_QTDENT, C6_NOTA, C6_SERIE)
SELECT '01', p.pedido, '01', p.cod, p.qtd, p.preco, ROUND(p.qtd * p.preco, 2), '501', p.loc,
       p.lote, CONVERT(CHAR(8), p.dt_exp, 112),
       CASE WHEN f.nota IS NULL THEN 0 ELSE p.qtd END,
       ISNULL(f.nota, ''), CASE WHEN f.nota IS NULL THEN '' ELSE '1' END
FROM #ped p LEFT JOIN #fat f ON f.pedido = p.pedido
ORDER BY p.pedido;

INSERT dbo.DAK010 (DAK_FILIAL, DAK_COD, DAK_SEQCAR, DAK_DATA, DAK_CAMINH, DAK_MOTORI, DAK_PESO, DAK_FEZNF)
SELECT '01', g.carga, '01', CONVERT(CHAR(8), g.dt_exp, 112),
       CHAR(65 + ABS(CHECKSUM(NEWID())) % 26) + CHAR(65 + ABS(CHECKSUM(NEWID())) % 26) + CHAR(65 + ABS(CHECKSUM(NEWID())) % 26)
         + CAST(ABS(CHECKSUM(NEWID())) % 10 AS VARCHAR(1)) + CHAR(65 + ABS(CHECKSUM(NEWID())) % 26)
         + RIGHT('00' + CAST(ABS(CHECKSUM(NEWID())) % 100 AS VARCHAR(2)), 2),
       RIGHT('000000' + CAST(1 + ABS(CHECKSUM(NEWID())) % 15 AS VARCHAR(6)), 6),
       g.peso, '1'
FROM (SELECT carga, dt_exp, peso = SUM(qtd) FROM #fat GROUP BY carga, dt_exp) g
ORDER BY g.carga;

INSERT dbo.DAI010 (DAI_FILIAL, DAI_COD, DAI_SEQCAR, DAI_SEQUEN, DAI_PEDIDO, DAI_CLIENT, DAI_LOJA, DAI_PESO, DAI_NFISCA, DAI_SERIE)
SELECT '01', f.carga, '01', RIGHT('000000' + CAST(ROW_NUMBER() OVER (PARTITION BY f.carga ORDER BY f.pedido) AS VARCHAR(6)), 6),
       f.pedido, f.cliente, '01', f.qtd, f.nota, '1'
FROM #fat f
ORDER BY f.carga, f.pedido;

INSERT dbo.SF2010 (F2_FILIAL, F2_DOC, F2_SERIE, F2_CLIENTE, F2_LOJA, F2_EMISSAO, F2_TRANSP, F2_CARGA, F2_PBRUTO, F2_VALMERC, F2_VALBRUT)
SELECT '01', f.nota, '1', f.cliente, '01', CONVERT(CHAR(8), f.dt_exp, 112), f.transp, f.carga,
       f.qtd, ROUND(f.qtd * f.preco, 2), ROUND(f.qtd * f.preco, 2)
FROM #fat f
ORDER BY f.nota;

INSERT dbo.SD2010 (D2_FILIAL, D2_DOC, D2_SERIE, D2_ITEM, D2_COD, D2_UM, D2_QUANT, D2_PRCVEN, D2_TOTAL, D2_TES, D2_CF,
                   D2_LOCAL, D2_LOTECTL, D2_PEDIDO, D2_ITEMPV, D2_CLIENTE, D2_LOJA, D2_EMISSAO, D2_CUSTO1)
SELECT '01', f.nota, '1', '01', f.cod, 'KG', f.qtd, f.preco, ROUND(f.qtd * f.preco, 2), '501',
       CASE WHEN f.uf = 'SP' THEN '5101' ELSE '6101' END,
       f.loc, f.lote, f.pedido, '01', f.cliente, '01', CONVERT(CHAR(8), f.dt_exp, 112), ROUND(f.qtd * f.custo_kg, 2)
FROM #fat f
ORDER BY f.nota;

/* =====================================================================
   6. SALDOS (SB8 por lote, SB2 por produto/armazem) a partir dos movimentos
   ===================================================================== */
;WITH mov AS (
    SELECT cod = D3_COD, loc = D3_LOCAL, lote = D3_LOTECTL,
           q   = CASE WHEN D3_TM < '500' THEN D3_QUANT ELSE -D3_QUANT END,
           qin = CASE WHEN D3_TM < '500' THEN D3_QUANT ELSE 0 END,
           dt  = CASE WHEN D3_TM < '500' THEN D3_EMISSAO END,
           dtv = D3_DTVALID
    FROM dbo.SD3010 WHERE D3_LOTECTL <> ''
    UNION ALL
    SELECT D2_COD, D2_LOCAL, D2_LOTECTL, -D2_QUANT, 0, NULL, '' FROM dbo.SD2010
)
INSERT dbo.SB8010 (B8_FILIAL, B8_PRODUTO, B8_LOCAL, B8_LOTECTL, B8_DATA, B8_DTVALID, B8_QTDORI, B8_SALDO)
SELECT '01', cod, loc, lote, MIN(dt), MAX(dtv), SUM(qin), ROUND(SUM(q), 3)
FROM mov
GROUP BY cod, loc, lote
ORDER BY cod, lote;

;WITH mov AS (
    SELECT cod = D3_COD, loc = D3_LOCAL,
           q = CASE WHEN D3_TM < '500' THEN D3_QUANT ELSE -D3_QUANT END,
           v = CASE WHEN D3_TM < '500' THEN D3_CUSTO1 ELSE -D3_CUSTO1 END
    FROM dbo.SD3010
    UNION ALL
    SELECT D2_COD, D2_LOCAL, -D2_QUANT, -D2_CUSTO1 FROM dbo.SD2010
)
INSERT dbo.SB2010 (B2_FILIAL, B2_COD, B2_LOCAL, B2_QATU, B2_VATU1, B2_CM1)
SELECT '01', cod, loc, ROUND(SUM(q), 3), ROUND(SUM(v), 2),
       CASE WHEN ROUND(SUM(q), 3) > 0 THEN ROUND(SUM(v) / SUM(q), 4) ELSE 0 END
FROM mov
GROUP BY cod, loc
ORDER BY cod, loc;

COMMIT;

/* Resumo */
SELECT tabela, registros FROM (
    SELECT 'SB1010' tabela, COUNT(*) registros FROM dbo.SB1010 UNION ALL
    SELECT 'SA1010', COUNT(*) FROM dbo.SA1010 UNION ALL
    SELECT 'SC2010', COUNT(*) FROM dbo.SC2010 UNION ALL
    SELECT 'SD3010', COUNT(*) FROM dbo.SD3010 UNION ALL
    SELECT 'ZA2010', COUNT(*) FROM dbo.ZA2010 UNION ALL
    SELECT 'ZA3010', COUNT(*) FROM dbo.ZA3010 UNION ALL
    SELECT 'SC5010', COUNT(*) FROM dbo.SC5010 UNION ALL
    SELECT 'DAK010', COUNT(*) FROM dbo.DAK010 UNION ALL
    SELECT 'SF2010', COUNT(*) FROM dbo.SF2010 UNION ALL
    SELECT 'SD2010', COUNT(*) FROM dbo.SD2010 UNION ALL
    SELECT 'SB8010', COUNT(*) FROM dbo.SB8010
) r;

-- Checagem: nenhum lote pode ficar com saldo negativo
SELECT lotes_saldo_negativo = COUNT(*) FROM dbo.SB8010 WHERE B8_SALDO < -0.001;
GO

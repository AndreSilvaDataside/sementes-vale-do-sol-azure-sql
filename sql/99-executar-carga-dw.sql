/* =====================================================================
   Sementes Vale do Sol - Executa a carga completa Protheus -> stg -> dw
   e mostra alguns indicadores de conferencia.
   ===================================================================== */
SET NOCOUNT ON;

EXEC stg.usp_carga_staging;
EXEC dw.usp_carga_dw;
GO

PRINT '--- Rendimento do beneficiamento por cultura ---';
SELECT p.cultura,
       ops              = COUNT(*),
       t_bruta          = CAST(SUM(f.qtd_bruta) / 1000 AS DECIMAL(12,1)),
       t_beneficiada    = CAST(SUM(f.qtd_beneficiada) / 1000 AS DECIMAL(12,1)),
       rendimento_pct   = CAST(100.0 * SUM(f.qtd_beneficiada) / SUM(f.qtd_bruta) AS DECIMAL(5,1)),
       lead_time_medio  = AVG(f.lead_time_dias)
FROM dw.fato_beneficiamento f JOIN dw.dim_produto p ON p.sk_produto = f.sk_produto
GROUP BY p.cultura ORDER BY p.cultura;

PRINT '--- Aprovacao de lotes no laboratorio ---';
SELECT p.cultura, l.status, lotes = COUNT(*), germinacao_media = CAST(AVG(l.germinacao) AS DECIMAL(5,1))
FROM dw.dim_lote l JOIN dw.dim_produto p ON p.cod_produto = l.cod_produto
WHERE p.estagio = 'BENEFICIADA'
GROUP BY p.cultura, l.status ORDER BY p.cultura, l.status;

PRINT '--- Expedicao por cultura e estagio ---';
SELECT p.cultura, p.estagio,
       notas        = COUNT(DISTINCT f.nota),
       toneladas    = CAST(SUM(f.quantidade_kg) / 1000 AS DECIMAL(12,1)),
       receita      = CAST(SUM(f.valor) AS DECIMAL(14,2)),
       margem_pct   = CAST(100.0 * SUM(f.margem) / NULLIF(SUM(f.valor), 0) AS DECIMAL(5,1))
FROM dw.fato_expedicao f JOIN dw.dim_produto p ON p.sk_produto = f.sk_produto
GROUP BY p.cultura, p.estagio ORDER BY p.cultura, p.estagio;

PRINT '--- Conferencia: saldo DW x SB8 (deve ser zero) ---';
SELECT diferenca_kg = CAST(
    (SELECT ISNULL(SUM(saldo_kg), 0) FROM dw.vw_saldo_lote) -
    (SELECT ISNULL(SUM(B8_SALDO), 0) FROM dbo.SB8010 WHERE D_E_L_E_T_ = ' ') AS DECIMAL(18,3));
GO

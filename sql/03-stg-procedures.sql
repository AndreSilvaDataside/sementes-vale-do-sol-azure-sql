/* =====================================================================
   Sementes Vale do Sol - Staging (landing)
   Copia 1:1 das tabelas Protheus, somente registros ativos (D_E_L_E_T_ = ' ').
   Simula o que uma ferramenta de integracao (ex.: Azure Data Factory)
   faria ao extrair do banco do Protheus.
   ===================================================================== */
CREATE OR ALTER PROCEDURE stg.usp_carga_staging
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @tabelas TABLE (nome SYSNAME);
    INSERT @tabelas VALUES
        ('SBM010'),('NNR010'),('ZA1010'),('SB1010'),('ZA4010'),('SA1010'),('SA4010'),
        ('SC2010'),('SD3010'),('SB8010'),('SB2010'),('ZA2010'),('ZA3010'),
        ('SC5010'),('SC6010'),('DAK010'),('DAI010'),('SF2010'),('SD2010');

    DECLARE @t SYSNAME, @sql NVARCHAR(MAX);
    DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT nome FROM @tabelas;
    OPEN c;
    FETCH NEXT FROM c INTO @t;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @sql = N'DROP TABLE IF EXISTS stg.' + QUOTENAME(@t) + N';
SELECT *, DT_CARGA = SYSDATETIME() INTO stg.' + QUOTENAME(@t) + N'
FROM dbo.' + QUOTENAME(@t) + N' WHERE D_E_L_E_T_ = '' '';';
        EXEC sp_executesql @sql;
        FETCH NEXT FROM c INTO @t;
    END
    CLOSE c;
    DEALLOCATE c;
END
GO

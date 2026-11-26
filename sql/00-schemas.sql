/* =====================================================================
   Sementes Vale do Sol - Schemas do banco
   dbo : tabelas no padrao Protheus (o que o ERP grava)
   stg : copia bruta (landing) das tabelas Protheus, sem registros deletados
   dw  : modelo analitico (dimensoes e fatos)
   ===================================================================== */
IF SCHEMA_ID('stg') IS NULL EXEC('CREATE SCHEMA stg AUTHORIZATION dbo');
IF SCHEMA_ID('dw')  IS NULL EXEC('CREATE SCHEMA dw AUTHORIZATION dbo');
GO

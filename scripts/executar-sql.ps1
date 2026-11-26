<#
.SYNOPSIS
  Executa os scripts SQL do projeto no Azure SQL usando login Microsoft Entra ID.

.DESCRIPTION
  Le servidor/banco de infra/ambiente.json e executa os arquivos de sql/ em ordem
  com o go-sqlcmd (autenticacao ActiveDirectoryDefault = reaproveita o `az login`).

.EXAMPLE
  .\scripts\executar-sql.ps1                       # executa tudo, em ordem
  .\scripts\executar-sql.ps1 -Arquivos 99-executar-carga-dw.sql   # so a recarga do DW
#>
param(
    [string[]]$Arquivos = @(
        '00-schemas.sql',
        '01-protheus-ddl.sql',
        '02-protheus-massa-dados.sql',
        '03-stg-procedures.sql',
        '04-dw-ddl.sql',
        '05-dw-procedures.sql',
        '99-executar-carga-dw.sql'
    )
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path $PSScriptRoot -Parent
$cfg  = Get-Content (Join-Path $raiz 'infra\ambiente.json') -Raw | ConvertFrom-Json

foreach ($arq in $Arquivos) {
    $caminho = Join-Path $raiz "sql\$arq"
    Write-Host "== $arq ==" -ForegroundColor Cyan

    # Banco serverless pode estar pausado: a 1a conexao acorda o banco e pode falhar (erro 40613)
    $tentativa = 0
    do {
        $tentativa++
        & sqlcmd -S $cfg.fqdn -d $cfg.database --authentication-method ActiveDirectoryDefault -b -i $caminho
        $ok = ($LASTEXITCODE -eq 0)
        if (-not $ok -and $tentativa -lt 3) {
            Write-Warning "Falhou (tentativa $tentativa). Aguardando 30s - o banco pode estar retomando da pausa..."
            Start-Sleep -Seconds 30
        }
    } while (-not $ok -and $tentativa -lt 3)

    if (-not $ok) { throw "Erro ao executar $arq" }
}
Write-Host 'Concluido.' -ForegroundColor Green

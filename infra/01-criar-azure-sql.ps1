<#
.SYNOPSIS
  Cria o servidor e o banco Azure SQL da Sementes Vale do Sol com o menor custo possivel.

.DESCRIPTION
  - Servidor com autenticacao SOMENTE Microsoft Entra ID (usuario logado no az vira administrador).
  - Banco serverless General Purpose usando a oferta gratuita do Azure SQL
    (100.000 vCore-segundos + 32 GB por mes; pausa automatica ao atingir o limite, sem cobranca).
  - Se a oferta gratuita nao estiver disponivel na assinatura, cai para o tier Basic (5 DTU, ~US$ 5/mes).
  - Libera no firewall apenas o IP publico desta maquina.
  - Grava os nomes gerados em infra/ambiente.json (sem segredos) para os demais scripts.

  Pre-requisitos: Azure CLI instalado e `az login` feito na assinatura correta.

.EXAMPLE
  .\infra\01-criar-azure-sql.ps1
#>
param(
    [string]$ResourceGroup = 'rg-backstage-new-company-test',
    [string]$Location      = 'brazilsouth',
    [string]$ServerName    = '',
    [string]$DatabaseName  = 'sqldb-sementes-valedosol'
)

$ErrorActionPreference = 'Stop'

function Invoke-Az {
    $saida = & az @args --only-show-errors
    if ($LASTEXITCODE -ne 0) { throw "Falha ao executar: az $($args -join ' ')" }
    return $saida
}

Write-Host '== Verificando login e resource group ==' -ForegroundColor Cyan
$conta = Invoke-Az account show -o json | ConvertFrom-Json
Write-Host "Assinatura: $($conta.name) ($($conta.id))"
Invoke-Az group show -n $ResourceGroup -o none
Write-Host "Resource group '$ResourceGroup' encontrado."

$usuario = Invoke-Az ad signed-in-user show --query '{upn:userPrincipalName, id:id}' -o json | ConvertFrom-Json
Write-Host "Administrador Entra do servidor: $($usuario.upn)"

# Nome do servidor precisa ser unico globalmente: reaproveita um existente no RG ou gera um novo
if (-not $ServerName) {
    $existente = Invoke-Az sql server list -g $ResourceGroup --query "[?starts_with(name,'sql-valedosol-')].name | [0]" -o tsv
    if ($existente) { $ServerName = $existente }
    else {
        $sufixo = -join ((48..57) + (97..122) | Get-Random -Count 5 | ForEach-Object { [char]$_ })
        $ServerName = "sql-valedosol-$sufixo"
    }
}

Write-Host "== Servidor: $ServerName ==" -ForegroundColor Cyan
$jaExiste = Invoke-Az sql server list -g $ResourceGroup --query "[?name=='$ServerName'] | length(@)" -o tsv
if ($jaExiste -eq '0') {
    Invoke-Az sql server create `
        -n $ServerName -g $ResourceGroup -l $Location `
        --enable-ad-only-auth `
        --external-admin-principal-type User `
        --external-admin-name $usuario.upn `
        --external-admin-sid $usuario.id `
        --minimal-tls-version 1.2 -o none
    Write-Host 'Servidor criado.'
} else {
    Write-Host 'Servidor ja existe, mantendo.'
}

Write-Host '== Firewall: liberando o IP desta maquina ==' -ForegroundColor Cyan
$ip = (Invoke-RestMethod -Uri 'https://api.ipify.org').Trim()
Invoke-Az sql server firewall-rule create -g $ResourceGroup -s $ServerName `
    -n 'AcessoEstacaoLocal' --start-ip-address $ip --end-ip-address $ip -o none
Write-Host "IP liberado: $ip"

Write-Host "== Banco: $DatabaseName ==" -ForegroundColor Cyan
$dbExiste = Invoke-Az sql db list -g $ResourceGroup -s $ServerName --query "[?name=='$DatabaseName'] | length(@)" -o tsv
$tier = ''
if ($dbExiste -eq '0') {
    & az sql db create -g $ResourceGroup -s $ServerName -n $DatabaseName `
        --edition GeneralPurpose --compute-model Serverless --family Gen5 --capacity 2 `
        --use-free-limit --free-limit-exhaustion-behavior AutoPause `
        --backup-storage-redundancy Local `
        --tags projeto=sementes-vale-do-sol ambiente=teste `
        --only-show-errors -o none
    if ($LASTEXITCODE -eq 0) {
        $tier = 'GeneralPurpose Serverless (oferta gratuita)'
    } else {
        Write-Warning 'Oferta gratuita indisponivel nesta assinatura. Criando no tier Basic (~US$ 5/mes).'
        Invoke-Az sql db create -g $ResourceGroup -s $ServerName -n $DatabaseName `
            --service-objective Basic --backup-storage-redundancy Local `
            --tags projeto=sementes-vale-do-sol ambiente=teste -o none
        $tier = 'Basic'
    }
    Write-Host "Banco criado: $tier"
} else {
    $tier = Invoke-Az sql db show -g $ResourceGroup -s $ServerName -n $DatabaseName --query currentServiceObjectiveName -o tsv
    Write-Host "Banco ja existe ($tier), mantendo."
}

$ambiente = [ordered]@{
    subscriptionId = $conta.id
    resourceGroup  = $ResourceGroup
    location       = $Location
    server         = $ServerName
    fqdn           = "$ServerName.database.windows.net"
    database       = $DatabaseName
    tier           = $tier
    entraAdmin     = $usuario.upn
}
$arquivo = Join-Path $PSScriptRoot 'ambiente.json'
$ambiente | ConvertTo-Json | Out-File -FilePath $arquivo -Encoding utf8
Write-Host "`nConfiguracao salva em $arquivo" -ForegroundColor Green
$ambiente | Format-List

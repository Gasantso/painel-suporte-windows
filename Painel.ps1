#requires -Version 5.1
[CmdletBinding()]
param([switch]$Biblioteca,[switch]$Console,[switch]$SemInterface,[switch]$Relatorio,[string]$Filtro='')
$ErrorActionPreference='Stop'
. "$PSScriptRoot\Coleta.ps1"
. "$PSScriptRoot\Hardware.ps1"
. "$PSScriptRoot\Limpeza.ps1"

function Read-Section ($title,[scriptblock]$action) {
    try {
        $status=@{}; $rows = @(& $action)
        [pscustomobject]@{Secao=$title; Estado=$(if ($status.Partial) {"Parcial"} else {"OK"}); Dados=$rows}
    } catch {
        [pscustomobject]@{Secao=$title; Estado='Indisponível'; Dados=@()}
    }
}

function Get-Panel {
    Read-Section 'Visão geral' {Get-Overview}
    Read-Section 'Discos' {Get-StorageSummary}
    Read-Section 'Rede' {Get-NetworkSummary | Sort-Object Grupo}
    Read-Section 'Aplicativos' {
        Get-Inventory $status | Sort-Object Nome,Editor,Versao,Escopo -Unique | Where-Object {
            $_.Nome.IndexOf($Filtro,[StringComparison]::OrdinalIgnoreCase) -ge 0
        }
    }
    Read-Section 'Bateria' {Get-PowerSummary}
    Read-Section 'Perfil' { [pscustomobject]@{UsuarioAtual=[Environment]::UserName} }
    Read-Section 'Temporários' {Measure-TempPreview (Get-UserTempRoot)}
    Read-Section 'Avançado' {Get-AdvancedSummary}
    Read-Section 'Hardware' {Get-HardwareSummary}
}

function New-SafeReport ($panel) {
    $apps=$panel[3]
    [pscustomobject]@{
        Formato='Suporte Windows 1'
        Build=$(if ($panel[0].Dados.Build -match '^\d+$') {[int]$panel[0].Dados[0].Build})
        DiscosFixos=$(if ($panel[1].Estado -eq 'OK') {$panel[1].Dados.Count})
        AplicativosNaSelecao=$(if ($apps.Estado -eq 'OK') {$apps.Dados.Count})
        Revisar=$(if ($apps.Estado -eq 'OK') {@($apps.Dados | Where-Object Resultado -eq 'Revisar').Count})
        Reinicializacao=[string]$panel[7].Dados.Reinicializacao
        Indisponiveis=@($panel | Where-Object Estado -ne 'OK' | ForEach-Object Secao)
    } | ConvertTo-Json
}

function Show-Section ($section) {
    Write-Host ("{0}  |  {1}" -f $section.Secao,$section.Estado) -ForegroundColor Cyan
    if ($section.Secao -eq 'Aplicativos') {
        Write-Host "$($section.Dados.Count) registros. Revisar = abaixo da referência local."
        $section.Dados | Format-Table Nome,Versao,Escopo,Editor,Referencia,Resultado -Wrap | Out-Host
    } else {
        $section.Dados | Format-List * | Out-Host
    }
}

if ($Biblioteca) {return}
if (!$Console -and !$SemInterface -and !$Relatorio) {
    . "$PSScriptRoot\Web.ps1"
    Start-PanelWeb
    return
}
do {
    $panel = @(Get-Panel)
    if ($Relatorio) {New-SafeReport $panel; return}
    if ($SemInterface) {$panel[7].Dados+=@(Get-PendingUpdates); return $panel}
    Write-Host 'SUPORTE WINDOWS    /    Local • Somente leitura' -ForegroundColor Cyan
    Show-Section $panel[0]
    Show-Section $panel[1]
    Write-Host 'A Inicialização Rápida pode preservar o tempo ativo após desligar.'
    do {
        Write-Host '[1] Resumo  [2] Hardware  [3] Rede  [4] Aplicativos  [5] Bateria'
        Write-Host '[6] Limpeza  [7] Avançado  [A] Atualizar  [0] Sair'
        $choice=Read-Host 'Escolha'
        switch ($choice) {
            '1' {Show-Section $panel[0]; Show-Section $panel[1]}
            '2' {Show-Section $panel[8]}
            '3' {Write-Host 'VPN estimada por tipo e nome. Pode haver vários gateways.'; $net=$panel[2].PSObject.Copy(); if ((Read-Host "Mostrar também inativos e sem IP? (s/N)") -ne "s") {$net.Dados=@($net.Dados | Where-Object {$_.Estado -eq "Up" -and $_.IP})}; Show-Section $net}
            '4' {
                $term=Read-Host 'Trecho do nome (Enter para todos)'
                $list=$panel[3].PSObject.Copy()
                $list.Dados=@($list.Dados | Where-Object {$_.Nome.IndexOf([string]$term,[StringComparison]::OrdinalIgnoreCase) -ge 0})
                Show-Section $list
            }
            '5' {Write-Host 'Saúde = capacidade de carga plena / projeto. Fontes independentes por bateria.'; Show-Section $panel[4]}
            '6' {Write-Host 'Prévia sem exclusão. Apenas .tmp na raiz de LocalAppData\Temp, modificados há mais de 7 dias. Podem estar em uso.'; Show-Section $panel[6]}
            '7' {Show-Section $panel[7]; Get-PendingUpdates | Format-List | Out-Host}
            'R' {New-SafeReport $panel | Out-Host}
            '0' {return}
        }
    } until ($choice -eq 'A')
} while ($true)


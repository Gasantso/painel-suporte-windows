#requires -Version 7.0
param([ValidateSet('buscar','sessoes','resumo','uso','discos','wifi','rtt4','rtt6','impressoras','defender','pendencias','ofertas','dados')]$Tipo,[ValidatePattern('^[0-9a-f]{64}$')][string]$Stamp)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$WarningPreference='SilentlyContinue'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
if ($Tipo -eq 'uso') {
    . "$PSScriptRoot\Uso.ps1"
    ConvertTo-Json -InputObject (Get-HardwareSample) -Depth 5 -Compress
    return
}
. "$PSScriptRoot\Painel.ps1" -Biblioteca
. "$PSScriptRoot\Diagnosticos.ps1"
. "$PSScriptRoot\Web.ps1"
. "$PSScriptRoot\Rede.ps1"
$result=switch ($Tipo) {
    'buscar' {@{itens=@(Get-UpgradeList)}}
    'ofertas' {Get-WuaOffers}
    'discos' {
        $devices=try {@(Get-PeripheralInventory)} catch {$null}
        $drives=try {@(Get-DriveStatus)} catch {$null}
        @{itens=@($drives | Where-Object {$_});dispositivos=@($devices | Where-Object {$_})}
    }
    'wifi' {Get-NetworkView}
    'rtt4' {Measure-GatewayRtt 4 $Stamp}
    'rtt6' {Measure-GatewayRtt 6 $Stamp}
    'impressoras' {Get-Printing}
    'defender' {
        $mp=try {Get-MpComputerStatus -ErrorAction Stop} catch {$null}
        @{itens=@(Format-Defender $mp)}
    }
    'pendencias' {@{reinicio=(Get-AdvancedSummary).Reinicializacao;atualizacoes=Get-PendingUpdates}}
    'resumo' {
        $charges=try {
            foreach($cell in Get-CimInstance Win32_Battery -Property Name,EstimatedChargeRemaining -ErrorAction Stop){
                if($null -ne $cell.EstimatedChargeRemaining -and $cell.EstimatedChargeRemaining -le 100){
                    @{name=$cell.Name;value="$($cell.EstimatedChargeRemaining) %"}
                }
            }
        } catch {}
        @{sections=@{
            '0'=Read-Section 'Visão geral' {Get-Overview}
            '1'=Read-Section 'Discos' {Get-StorageSummary}
            '3'=Read-Section 'Aplicativos' {Get-Inventory $status | Sort-Object Nome,Editor,Versao,Escopo -Unique}
        };charges=@($charges | Where-Object {$_})}
    }
    'sessoes' {Get-OtherProfiles}
    'dados' {@{painel=@(Get-Panel);admin=Test-PanelAdmin}}
}
ConvertTo-Json -InputObject $result -Depth 8 -Compress







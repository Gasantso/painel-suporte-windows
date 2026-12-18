#requires -Version 7.0
param([ValidateSet('buscar','discos','wifi','rtt4','rtt6','impressoras','defender','pendencias','ofertas','dados')]$Tipo,[ValidatePattern('^[0-9a-f]{64}$')][string]$Stamp)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$WarningPreference='SilentlyContinue'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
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
    'dados' {@{painel=@(Get-Panel)}}
}
ConvertTo-Json -InputObject $result -Depth 8 -Compress




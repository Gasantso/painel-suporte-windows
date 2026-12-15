#requires -Version 7.0
param([ValidateSet('buscar','discos','wifi','impressoras','defender','pendencias','dados')]$Tipo)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$WarningPreference='SilentlyContinue'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
. "$PSScriptRoot\Painel.ps1" -Biblioteca
. "$PSScriptRoot\Diagnosticos.ps1"
. "$PSScriptRoot\Web.ps1"
$result=switch ($Tipo) {
    'buscar' {@{itens=@(Get-UpgradeList)}}
    'discos' {@{itens=@(Get-DriveStatus)}}
    'wifi' {@{itens=@(Get-WifiStatus)}}
    'impressoras' {Get-Printing}
    'defender' {
        $mp=try {Get-MpComputerStatus -ErrorAction Stop} catch {$null}
        @{itens=@(Format-Defender $mp)}
    }
    'pendencias' {@{reinicio=(Get-AdvancedSummary).Reinicializacao;atualizacoes=Get-PendingUpdates}}
    'dados' {@{painel=@(Get-Panel)}}
}
ConvertTo-Json -InputObject $result -Depth 8 -Compress

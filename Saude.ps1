function Convert-BatteryCapacity ($Design,$Full,$Relative=$false) {
    $health=Get-BatteryHealth $Full $Design
    if ($health -eq 'Desconhecida') {return [pscustomobject]@{Saude=$health;Perda='Indisponível'}}
    $wear=[math]::Max(0.0,100.0-100.0*$Full/$Design)
    [pscustomobject]@{
        Projeto=$(if (!$Relative) {'{0:N3} Wh' -f ($Design/1000)} else {'Unidade relativa'})
        CargaPlena=$(if (!$Relative) {'{0:N3} Wh' -f ($Full/1000)} else {'Unidade relativa'})
        Perda=$(if (!$Relative) {'{0:N3} Wh' -f ([math]::Max(0.0,([double]$Design-$Full))/1000)} else {'Indisponível em Wh'})
        Saude=$health
        Desgaste='{0:N1} %' -f $wear
    }
}

function Get-BatteryReport {
    $dir=Join-Path $PSScriptRoot '..\work'
    $null=[IO.Directory]::CreateDirectory($dir)
    $file=Join-Path $dir ("bateria-"+[guid]::NewGuid()+".xml")
    try {
        & "$env:SystemRoot\System32\powercfg.exe" /batteryreport /xml /output $file *> $null
        if ($LASTEXITCODE -ne 0) {return}
        $xml=[xml]::new()
        $xml.XmlResolver=$null
        $xml.Load($file)
        foreach ($cell in $xml.SelectNodes("//*[local-name()='Batteries']/*[local-name()='Battery']")) {
            $relative=([string]$cell.RelativeCapacity -notin 'false','0')
            Convert-BatteryCapacity ([double]$cell.DesignCapacity) ([double]$cell.FullChargeCapacity) $relative
        }
    } finally {
        if ([IO.File]::Exists($file)) {[IO.File]::Delete($file)}
    }
}

function Get-PendingUpdates {
    try {
        $search=(New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()
        $search.Online=$false
        $result=$search.Search('IsInstalled=0 and IsHidden=0')
        if ($result.ResultCode -ne 2) {throw 'Busca incompleta'}
        $download=0
        $install=0
        foreach ($item in $result.Updates) {
            if ($item.IsDownloaded) {$install++} else {$download++}
        }
        [pscustomobject]@{Baixar=$download;Instalar=$install}
    } catch {[pscustomobject]@{Baixar='Indisponível';Instalar='Indisponível'}}
}

function Get-AdvancedSummary {
    $cbs=try {Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending' -ErrorAction Stop} catch {$null}
    $wu=try {Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired' -ErrorAction Stop} catch {$null}
    $system=try {(New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired} catch {$null}
    $state=if ($cbs -or $wu -or $system) {'Pendente'} elseif ($null -eq $cbs -or ($null -eq $wu -and $null -eq $system)) {'Indisponível'} else {'Nenhum sinal de reinicialização pendente'}
    [pscustomobject]@{Reinicializacao=$state}
}

function Read-PrintHistory {
    $log='Microsoft-Windows-PrintService/Operational'
    $history=@{State='Indisponível';Last=@{}}
    try {
        if (!(Get-WinEvent -ListLog $log -ErrorAction Stop).IsEnabled) {
            $history.State='Log desabilitado'
            return $history
        }
        $query=[System.Diagnostics.Eventing.Reader.EventLogQuery]::new($log, 'LogName',
            "*[System[Provider[@Name='Microsoft-Windows-PrintService'] and EventID=307 and TimeCreated[timediff(@SystemTime) <= 2592000000]]]")
        $query.ReverseDirection=$true
        $reader=[System.Diagnostics.Eventing.Reader.EventLogReader]::new($query)
        $selector=[System.Diagnostics.Eventing.Reader.EventLogPropertySelector]::new([string[]]@('Event/UserData/DocumentPrinted/Param5','Event/EventData/Data[@Name=''param5'']'))
        $history.State='Sem registro em 30 dias'
        $now=Get-Date
        for ($i=0;$i -le 2000;$i++) {
            $event=$reader.ReadEvent()
            if (!$event) {break}
            try {
                if ($i -eq 2000) {$history.State='Sem registro nos 2.000 eventos consultados';break}
                $values=$event.GetPropertyValues($selector)
                $queue=[string]($values[0] ?? $values[1])
                $time=$event.TimeCreated
                if (!$queue -or !$time -or $time -gt $now) {throw 'Formato indisponível'}
                if ($time -ge $now.AddDays(-30) -and $time -gt $history.Last[$queue]) {$history.Last[$queue]=$time}
            } finally {$event.Dispose()}
        }
    } catch {$history=@{State='Log inacessível ou formato incompatível';Last=@{}}}
    finally {
        if ($selector) {$selector.Dispose()}
        if ($reader) {$reader.Dispose()}
    }
    return $history
}

function Format-Queue ($q,$history,$now) {
    $last=$history.Last[$q.Name]
    $age=if ($last -and $last -ge $now.AddDays(-30) -and $last -le $now) {$now-$last}
    [pscustomobject]@{
        Fila=$q.Name
        'Última conclusão local'=$(if ($null -ne $age) {$last.ToString('dd/MM/yyyy HH:mm:ss')} else {$history.State})
        'Tempo até a consulta'=$(if ($null -ne $age) {"$($age.Days) d $($age.Hours) h $($age.Minutes) min"} else {'—'})
        Estado=[string]$q.PrinterStatus
        Porta=$q.PortName
        Driver=$q.DriverName
    }
}

function Format-StorageUsage ($counter,$kind) {
    $hours=$counter.PowerOnHours
    # Standard MSFT_StorageReliabilityCounter lacks lifetime bytes. Accept only an explicit extension.
    $bytes=$counter.LifetimeHostBytesWritten
    @{
        Hours=$(if ($null -ne $hours -and $hours -ge 0 -and $hours -lt 65535) {"$hours h"} else {'Indisponível'})
        Writes=$(if ($kind -ne 'SSD') {'—'} elseif ($bytes -is [uint64] -and $bytes -lt [uint64]::MaxValue) {"$bytes bytes"} else {'Indisponível'})
    }
}

function Get-PeripheralInventory {
    $wifi=@{}
    try {
        Get-CimInstance -Namespace root/StandardCimv2 -ClassName MSFT_NetAdapter -Property PnPDeviceID,NdisPhysicalMedium,HardwareInterface -ErrorAction Stop |
            Where-Object {$_.HardwareInterface -and $_.NdisPhysicalMedium -in 1,9} | ForEach-Object {if ($_.PnPDeviceID) {$wifi[$_.PnPDeviceID]=$true}}
    } catch {}
    $drivers=@{}
    try {
        Get-CimInstance Win32_PnPSignedDriver -Filter "DeviceClass='MEDIA' OR DeviceClass='NET' OR DeviceClass='Bluetooth'" -Property DeviceID,DriverVersion -ErrorAction Stop |
            ForEach-Object {if ($_.DeviceID) {$drivers[$_.DeviceID]=$_.DriverVersion}}
    } catch {}
    foreach ($p in Get-CimInstance Win32_PnPEntity -Filter "Present=True AND (PNPClass='MEDIA' OR PNPClass='Net' OR PNPClass='Bluetooth')" -Property Name,PNPClass,DeviceID,Status,Service -ErrorAction Stop) {
        $kind=if ($wifi[$p.DeviceID]) {'Wi-Fi'}
        elseif ($p.PNPClass -eq 'Bluetooth' -and $p.Service -eq 'BTHUSB') {'Bluetooth'}
        elseif ($p.PNPClass -eq 'MEDIA' -and $p.DeviceID -match '^(HDAUDIO|INTELAUDIO|USB|PCI)\\' -and $p.Name -match 'audio|áudio|sound|microphone|speaker') {'Áudio'}
        else {continue}
        [pscustomobject]@{Tipo=$kind;Modelo=$p.Name;Estado=$p.Status;Driver=$drivers[$p.DeviceID]}
    }
}

function Format-WuaResult ($response) {
    if ($response.ResultCode -ne 2 -or $null -eq $response.Updates) {throw 'Resultado incompleto'}
    $items=@(foreach ($u in $response.Updates) {
        $optional=try {$u.BrowseOnly} catch {$null}
        $downloaded=try {$u.IsDownloaded} catch {$null}
        [pscustomobject]@{
            Título=$u.Title
            KB=(@(foreach ($kb in $u.KBArticleIDs) {"KB$kb"}) -join ', ')
            Categorias=(@(foreach ($cat in $u.Categories) {$cat.Name}) -join ', ')
            Classificação=$(if ($optional -isnot [bool]) {'Desconhecida'} elseif ($optional) {'Opcional'} else {'Não opcional'})
            Estado=$(if ($downloaded -isnot [bool]) {'Desconhecido'} elseif ($downloaded) {'Baixada'} else {'A baixar'})
        }
    })
    @{itens=$items;hora=(Get-Date -Format 'dd/MM/yyyy HH:mm:ss')}
}

function Get-WuaOffers {
    $search=(New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()
    $search.ServerSelection=0
    $search.Online=$true
    Format-WuaResult ($search.Search('IsInstalled=0 and IsHidden=0'))
}


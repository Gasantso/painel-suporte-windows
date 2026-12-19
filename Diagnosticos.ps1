. "$PSScriptRoot\Extensoes.ps1"
function Get-DriverLinks ($Queues,$Drivers,[bool]$Complete) {
    $names=@{}
    foreach ($q in $Queues) {
        if ([string]::IsNullOrWhiteSpace($q.DriverName)) {$Complete=$false;continue}
        $names[$q.DriverName]=$true
    }
    foreach ($d in $Drivers) {
        $state=if ($d.Name -and $names.ContainsKey($d.Name)) {'Vinculado a uma fila'}
        elseif (!$Complete -or !$d.Name) {'Não foi possível verificar'}
        else {'Sem fila detectada'}
        [pscustomobject]@{Driver=$d.Name;Ambiente=$d.PrinterEnvironment;Vínculo=$state}
    }
}

function Get-Printing {
    $history=Read-PrintHistory
    $complete=$true
    $available=$true
    $queues=@()
    $drivers=@()
    try {$queues=@(Get-Printer -ErrorAction Stop)} catch {$complete=$false}
    try {$drivers=@(Get-PrinterDriver -ErrorAction Stop)} catch {$available=$false}
    @{
        filasOK=$complete
        driversOK=$available
        filas=@(foreach ($q in $queues) {
            Format-Queue $q $history (Get-Date)
        })
        drivers=@(Get-DriverLinks $queues $drivers $complete)
    }
}

function Get-DriveStatus {
    $states=@{0='Saudável';1='Alerta';2='Crítico';5='Desconhecido'}
    $media=@{3='HD';4='SSD';5='Memória persistente'}
    $disks=@(Get-CimInstance -Namespace root/Microsoft/Windows/Storage -ClassName MSFT_PhysicalDisk -Property FriendlyName,MediaType,HealthStatus,DeviceId -ErrorAction Stop)
    foreach ($disk in $disks) {
        $kind=if ($null -ne $disk.MediaType) {$media[[int]$disk.MediaType]}
        $health=if ($null -ne $disk.HealthStatus) {$states[[int]$disk.HealthStatus]}
        $c=$null
        if ($disk.DeviceId -match '^\d+$') {
            try {
                $rows=@(Get-CimInstance -Namespace root/Microsoft/Windows/Storage -ClassName MSFT_StorageReliabilityCounter -Filter "DeviceId='$($disk.DeviceId)'" -ErrorAction Stop)
                if ($rows.Count -eq 1) {$c=$rows[0]}
            } catch {}
        }
        [pscustomobject]@{
            Disco=$disk.FriendlyName
            Tipo=$(if ($kind) {$kind} else {'Não informado'})
            'Saúde informada pelo Windows'=$(if ($health) {$health} else {'Desconhecida'})
            Temperatura=$(if ($c.Temperature -gt 0 -and $c.Temperature -lt 255) {"$($c.Temperature) °C"})
            'Desgaste informado'=$(if ($null -ne $c.Wear -and $c.Wear -ge 0 -and $c.Wear -le 100) {"$($c.Wear) %"})
            'Horas de uso'=(Format-StorageUsage $c $kind).Hours
            'Escrita acumulada do host · SSD'=(Format-StorageUsage $c $kind).Writes
        }
    }
}

function Format-Defender ($mp) {
    $scans=@($mp.QuickScanEndTime,$mp.FullScanEndTime | Where-Object {$_ -is [datetime] -and $_.Year -gt 1999 -and $_ -le (Get-Date)} | Sort-Object -Descending)
    $mode=[string]$mp.AMRunningMode
    $primary=if ($mode -eq 'Normal' -and $mp.AntivirusEnabled -eq $true -and $mp.AMServiceEnabled -eq $true) {'Microsoft Defender'} else {'Não confirmado'}
    [pscustomobject]@{
        'Modo do Defender'=$(if ($mode) {$mode} else {'Desconhecido'})
        'Proteção em tempo real do Defender'=$(if ($mp.RealTimeProtectionEnabled -eq $true) {'Ativa'} elseif ($mp.RealTimeProtectionEnabled -eq $false) {'Inativa'} else {'Desconhecida'})
        'Assinaturas atualizadas em'=$(if ($mp.AntivirusSignatureLastUpdated -is [datetime] -and $mp.AntivirusSignatureLastUpdated.Year -gt 1999) {$mp.AntivirusSignatureLastUpdated.ToString('dd/MM/yyyy HH:mm')})
        'Última verificação rápida ou completa'=$(if ($scans.Count) {$scans[0].ToString('dd/MM/yyyy HH:mm')})
        'Antivírus principal'=$primary
    }
}

function Get-WifiStatus {
    # No scan, location request, SSID or key. Link bars are supplied by Windows.
    $profiles=@()
    try {
        $json=& "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command '[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false); [Windows.Networking.Connectivity.NetworkInformation,Windows.Networking.Connectivity,ContentType=WindowsRuntime]::GetConnectionProfiles() | Where-Object IsWlanConnectionProfile | ForEach-Object { [pscustomobject]@{Id=$_.NetworkAdapter.NetworkAdapterId.ToString();ProfileName=$_.ProfileName;Bars=$_.GetSignalBars();Auth=[string]$_.NetworkSecuritySettings.NetworkAuthenticationType;Cipher=[string]$_.NetworkSecuritySettings.NetworkEncryptionType;Level=[string]$_.GetNetworkConnectivityLevel()} } | ConvertTo-Json -Compress' 2>$null
        if ($json) {$profiles=@($json | ConvertFrom-Json)}
    } catch {}
    $signals=@()
    try {$signals=@(Get-CimInstance -Namespace root/wmi -ClassName MSNdis_80211_ReceivedSignalStrength -ErrorAction Stop)} catch {}
    foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($n.NetworkInterfaceType -ne 'Wireless80211' -or $n.OperationalStatus -ne 'Up') {continue}
        $p=@($profiles | Where-Object {$_.Id -eq $n.Id.Trim('{}') -and $_.Level -ne 'None'})
        $r=@($signals | Where-Object {$_.Active -and $_.InstanceName -eq $n.Description})
        $signal=Get-CurrentChannel $n.Id -Rssi
        if(!$signal -and $r.Count -eq 1){$signal=$r[0].Ndis80211ReceivedSignalStrength}
        $link=if ($p.Count -eq 1) {$p[0]}
        [pscustomobject]@{
            'Wi-Fi'=$n.Name
            Estado='Ativo'
            PerfilWiFi=$link.ProfileName
            Conectividade=$link.Level
            'Taxa do enlace'=$(if ($n.Speed -gt 0) {"$([math]::Round($n.Speed/1e6,1)) Mb/s"})
            'Sinal (RSSI)'=$(if ($null -ne $signal -and $signal -is [ValueType] -and $signal -lt 0 -and $signal -ge -127) {"$signal dBm"})
            'Qualidade (Windows)'=$(if ($null -ne $link.Bars -and $link.Bars -in 0..5) {"$($link.Bars) / 5 barras"})
            Autenticação=$link.Auth
            Criptografia=$link.Cipher
        }
    }
}




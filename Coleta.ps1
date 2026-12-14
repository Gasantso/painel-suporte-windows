function Get-Overview {
    $os = Get-CimInstance Win32_OperatingSystem
    $pc = Get-CimInstance Win32_ComputerSystem
    $install=$os.InstallDate
    $first=$install
    $major='Sem histórico confirmado'
    try {
        $history=Get-ChildItem -LiteralPath 'HKLM:\SYSTEM\Setup' | Where-Object PSChildName -like 'Source OS*'
        foreach ($entry in $history) {
            $stamp=$entry.GetValue('InstallDate')
            $build=$entry.GetValue('CurrentBuild')
            if (!$stamp -or !$build) {continue}
            $date=[DateTimeOffset]::FromUnixTimeSeconds([long]$stamp).LocalDateTime
            if ($date.Year -lt 2000 -or $date -ge $install) {continue}
            if ($date -lt $first) {$first=$date}
            if ([int]$build -lt [int]$os.BuildNumber) {$major=$install.ToString('dd/MM/yyyy HH:mm')+' (estimativa)'}
        }
    } catch {}
    try {
        $query=@{LogName='System'; ProviderName='Microsoft-Windows-WindowsUpdateClient'; Id=19}
        foreach ($event in (Get-WinEvent -FilterHashtable $query -MaxEvents 600 -ErrorAction Stop)) {
            $title=[string]$event.Properties[0].Value
            if ($title -match '^(Feature update to Windows|Atualização de (recursos|funcionalidades) (para|do) Windows|Windows (10|11), (version|versão) \d{2}H[12])' -and $title -notmatch 'cumulativ|acumulativ') {
                if ($event.TimeCreated -ge $install.AddDays(-1) -or $major -eq 'Sem histórico confirmado') {
                    $major=$event.TimeCreated.ToString('dd/MM/yyyy HH:mm')+' (Windows Update)'
                }
                break
            }
        }
    } catch {}
    $span = (Get-Date) - $os.LastBootUpTime
    [pscustomobject]@{
        Computador = $pc.Name
        Windows = $os.Caption
        Build = $os.BuildNumber
        InstalacaoAtual = $install.ToString('dd/MM/yyyy HH:mm')
        PrimeiroRegistro = $first.ToString('dd/MM/yyyy HH:mm')
        UltimaGrandeAtualizacao = $major
        Vinculo = if ($pc.PartOfDomain) {"Domínio: $($pc.Domain)"} else {"Grupo: $($pc.Workgroup)"}
        Inicializacao = $os.LastBootUpTime
        TempoAtivo = '{0} dias {1:00}h {2:00}min' -f $span.Days,$span.Hours,$span.Minutes
    }
}

function Get-StorageSummary {
    Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | ForEach-Object {
        [pscustomobject]@{Disco=$_.DeviceID; LivreGiB=[math]::Round($_.FreeSpace/1GB,1); TotalGiB=[math]::Round($_.Size/1GB,1)}
    }
}

function Get-NetworkSummary {
    $profiles = @()
    try { $profiles = @(Get-NetConnectionProfile -ErrorAction Stop) } catch {}
    foreach ($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        $type = [string]$nic.NetworkInterfaceType
        if ($type -eq 'Loopback') { continue }
        $info = $nic.GetIPProperties()
        $idx = try { $info.GetIPv4Properties().Index } catch { $null }
        $profile = ($profiles | Where-Object InterfaceIndex -eq $idx).Name -join ', '
        $group = if ($type -in 'Ppp','Tunnel' -or "$($nic.Name) $($nic.Description)" -match 'VPN|WireGuard|TAP-Windows|Wintun|Tailscale|AnyConnect') {
            'VPN/túnel possível'
        } elseif ($nic.OperationalStatus -eq 'Up' -and $info.GatewayAddresses.Count) {
            'Ativo com gateway'
        } else { 'Outros' }
        [pscustomobject]@{
            Grupo=$group; Adaptador=$nic.Name; Estado=[string]$nic.OperationalStatus
            Perfil=if ($profile) {$profile} else {'Indisponível'}
            IP=($info.UnicastAddresses | ForEach-Object { $_.Address.IPAddressToString }) -join ', '
        }
    }
}

function Compare-AppVersion ($Installed,$Target) {
    if (!$Target) { return 'Sem referência' }
    $versions = foreach ($v in $Installed,$Target) {
        if ($v -notmatch '^[0-9]+(\.[0-9]+){1,3}$') { return 'Inconclusivo' }
        try { [version]($v + ('.0' * (4 - $v.Split('.').Count))) } catch { return 'Inconclusivo' }
    }
    if ($versions[0] -lt $versions[1]) { return 'Revisar' }
    'Igual ou superior'
}

function Get-Inventory ($status=@{}) {
    $refs = @{}
    foreach ($r in (Import-Csv -LiteralPath "$PSScriptRoot\catalogo.csv" -Encoding UTF8)) {
        $key = "$($r.Nome)|$($r.Editor)"
        if (!$r.Nome -or !$r.Editor -or !$r.Versao -or $refs.ContainsKey($key)) {throw 'Catálogo inválido'}
        $refs[$key] = $r.Versao
    }
    $views = @('Registry32')
    if ([Environment]::Is64BitOperatingSystem) { $views += 'Registry64' }
    foreach ($hive in 'LocalMachine','CurrentUser') {
        foreach ($view in $views) {
            $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey($hive,$view)
            $root = $base.OpenSubKey('SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall')
            try {
                if (!$root) {continue}
                foreach ($id in $root.GetSubKeyNames()) {
                    try { $item = $root.OpenSubKey($id) } catch { $status.Partial=$true; continue }
                    if (!$item) {continue}
                    try {
                        $name = [string]$item.GetValue('DisplayName')
                        if (!$name -or $item.GetValue('SystemComponent') -eq 1) {continue}
                        $editor = [string]$item.GetValue('Publisher')
                        $version = [string]$item.GetValue('DisplayVersion')
                        $target = $refs["$name|$editor"]
                        [pscustomobject]@{
                            Nome=$name; Editor=$editor; Versao=$version
                            Escopo=if ($hive -eq 'CurrentUser') {'Usuário'} else {'Máquina'}
                            Referencia=$target; Resultado=Compare-AppVersion $version $target
                        }
                    } finally { $item.Dispose() }
                }
            } finally { if ($root) {$root.Dispose()}; $base.Dispose() }
        }
    }
}

function Get-BatteryHealth ($full,$design) {
    if ($full -gt 0 -and $design -gt 0 -and $full -lt 4294967295 -and $design -lt 4294967295) {
        return ('{0:N1} %' -f (100.0 * $full / $design))
    }
    'Desconhecida'
}

function Get-PowerSummary {
    $detected=$true; $cells = try {@(Get-CimInstance Win32_Battery -ErrorAction Stop)} catch {$detected=$false; $null}
    $report=try {@(Get-BatteryReport)} catch {$null}
    if (!$cells -and $report) {return $report}
    if (!$detected) {return [pscustomobject]@{Estado='Bateria indisponível'}}
    if (!$cells.Count) {return [pscustomobject]@{Estado='Sem bateria detectada'}}
    foreach ($cell in $cells) {
        [pscustomobject]@{
            Bateria=$cell.Name
            Carga=if ($null -ne $cell.EstimatedChargeRemaining -and $cell.EstimatedChargeRemaining -le 100) {"$($cell.EstimatedChargeRemaining) %"} else {'Desconhecida'}
        }
    }
    try {
        if ($report -and @($report | Where-Object Saude -ne 'Desconhecida').Count) {return $report}
        $data = @(Get-CimInstance -Namespace root/wmi -ClassName BatteryStaticData -ErrorAction Stop)
        $caps = @(Get-CimInstance -Namespace root/wmi -ClassName BatteryFullChargedCapacity -ErrorAction Stop)
        if (!$data.Count) {throw 'Sem capacidade'}
        foreach ($d in $data) {
            $matchesForCell = @($caps | Where-Object InstanceName -eq $d.InstanceName)
            $full = if ($matchesForCell.Count -eq 1) {$matchesForCell[0].FullChargedCapacity}
            Convert-BatteryCapacity $d.DesignedCapacity $full $true
        }
    } catch {
        foreach ($cell in $cells) {
            $health = Get-BatteryHealth $cell.FullChargeCapacity $cell.DesignCapacity
            if ($health -eq 'Desconhecida') { [pscustomobject]@{Saude=$health} }
            else { Convert-BatteryCapacity $cell.DesignCapacity $cell.FullChargeCapacity }
        }
    }
}


. "$PSScriptRoot\Saude.ps1"


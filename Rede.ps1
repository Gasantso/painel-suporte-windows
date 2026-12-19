# Somente a tabela ativa do compartimento local. Rotas específicas de destinos
# individuais não são uma medida de tráfego ou indicação de acesso à internet.
function Select-DefaultRoute ($Routes,[int]$Family) {
    $prefix=if ($Family -eq 4) { '0.0.0.0/0','0.0.0.0/1','128.0.0.0/1' }
            else { '::/0','::/1','8000::/1' }
    $selected=@{}
    foreach ($key in $prefix[1],$prefix[2],$prefix[0]) {
        if ($key -eq $prefix[0] -and $selected.Count -eq 2) {break}
        $choices=@($Routes | Where-Object {
            $_.DestinationPrefix -eq $key -and $_.State -notin 'Dead','Invalid','Unreachable' -and
            $_.ValidLifetime -ne [timespan]::Zero
        })
        if (!$choices.Count) {continue}
        if (@($choices | Where-Object {$null -eq $_.InterfaceMetric -or $null -eq $_.RouteMetric}).Count) {
            return @{Note='Métricas indisponíveis.'}
        }
        $ordered=@($choices | Sort-Object { [long]$_.RouteMetric + [long]$_.InterfaceMetric })
        $min=[long]$ordered[0].RouteMetric + [long]$ordered[0].InterfaceMetric
        $best=@($ordered | Where-Object {([long]$_.RouteMetric + [long]$_.InterfaceMetric) -eq $min} |
            Sort-Object InterfaceIndex,NextHop -Unique)
        if ($best.Count -ne 1) {return @{Note='Rotas empatadas. Não há uma saída única confirmada.'}}
        $selected[$key]=$best[0]
    }
    $a=$selected[$prefix[1]]
    $b=$selected[$prefix[2]]
    if ($a -and $b) {
        if ($a.InterfaceIndex -ne $b.InterfaceIndex -or $a.NextHop -ne $b.NextHop) {
            return @{Note='Saídas diferentes por destino nas rotas /1.'}
        }
        return @{Route=$a;Rule='Duas rotas /1'}
    }
    $route=$selected[$prefix[0]]
    if (!$route) {return @{Note='Sem rota padrão identificada.'}}
    if ($a -or $b) {return @{Route=$route;Rule='Padrão /0';Note='Uma rota /1 substitui parte da rota padrão.'}}
    @{Route=$route;Rule='Padrão /0'}
}

function Get-RouteTable {
    $up=@(Get-NetIPInterface -PolicyStore ActiveStore -ErrorAction Stop |
        Where-Object ConnectionState -eq 'Connected')
    $interfaces=@{}
    foreach ($entry in $up) {$interfaces["$($entry.InterfaceIndex)/$($entry.AddressFamily)"]=$entry}
    foreach ($r in (Get-NetRoute -PolicyStore ActiveStore -ErrorAction Stop)) {
        if ($r.DestinationPrefix -notin '0.0.0.0/0','0.0.0.0/1','128.0.0.0/1','::/0','::/1','8000::/1') {continue}
        $family=if ($r.DestinationPrefix.Contains(':')) {'IPv6'} else {'IPv4'}
        $iface=$interfaces["$($r.InterfaceIndex)/$family"]
        if (!$iface) {continue}
        [pscustomobject]@{
            DestinationPrefix=$r.DestinationPrefix;InterfaceIndex=$r.InterfaceIndex
            RouteMetric=$r.RouteMetric;InterfaceMetric=$iface.InterfaceMetric
            NextHop=$r.NextHop;State=[string]$r.State;ValidLifetime=$r.ValidLifetime
        }
    }
}

function Get-DisconnectType ($Event,$Next) {
    if ($Event.Reason -match 'explicitly disconnected by the user|user (initiated|disconnected)|usuário desconectou|desconectad[ao].*pelo usuário|solicitaç[aã]o do usuário') {
        return 'Desconexão voluntária'
    }
    if ($Event.Reason -match 'signal (was )?lost|lost (the )?signal|sinal (foi )?perdido|perda (do|de) sinal|access point stopped responding|ponto de acesso parou de responder') {
        return 'Possível queda de sinal'
    }
    if ($Next -and $Next.SSID -and $Next.SSID -cne $Event.SSID -and ($Next.Time-$Event.Time).TotalSeconds -le 60) {
        return 'Possível troca de rede'
    }
    'Desconexão sem classificação'
}

function Resolve-WlanHistory ($Records,$Guid,$Profile,$Boot,[bool]$Limited=$false) {
    $unknown=@{Status='Indisponível';Items=@()}
    if (!$Guid -or !$Profile -or !$Boot) {return $unknown}
    $list=@($Records | Where-Object {$_.Guid -eq $Guid} | Sort-Object Time,RecordId -Descending)
    $current=$list[0]
    if (!$current -or $current.Id -ne 8001 -or $current.Time -lt $Boot -or !$current.SSID -or
        ($current.SSID -cne $Profile -and $current.Profile -cne $Profile)) {return $unknown}
    $latest=$null
    $nextSame=$null
    if ($Profile -cne $current.SSID -and @($list | Where-Object {
        $_.Profile -ceq $Profile -and $_.SSID -and $_.SSID -cne $current.SSID
    }).Count) {return $unknown}
    $items=@(foreach ($r in $list) {
        if (!$r.SSID) {$Limited=$true; $latest=$null; $nextSame=$null;continue}
        $same=$r.SSID -ceq $current.SSID -and $r.Profile -ceq $current.Profile
        if ($r.Id -eq 8001) {
            $latest=$r
            if ($same) {$nextSame=$r}
        } elseif ($same -and $r.Id -eq 8003) {
            $cause=if ($r.Reason) {$r.Reason} elseif ($r.Code) {"Código $($r.Code)"} else {'Não registrada'}
            [pscustomobject]@{
                Quando=$r.Time.ToString('dd/MM HH:mm:ss')
                Evento=Get-DisconnectType $r $latest
                Reconexão=$(if ($nextSame) {$nextSame.Time.ToString('dd/MM HH:mm:ss')} else {'Indisponível'})
                Motivo=$cause
            }
            $nextSame=$null
            $latest=$null
        }
    })
    $status=if ($items.Count) {'Eventos registrados'} elseif ($Limited) {'Histórico incompleto'} else {'Nenhuma desconexão registrada para esta rede no período.'}
    @{Status=$status;Since=$current.Time.ToString('dd/MM/yyyy HH:mm:ss');SSID=$current.SSID
      Items=@($items | Select-Object -First 10);Limited=($Limited -or $items.Count -gt 10)}
}

function Get-WlanHistory ($Guid,$Profile) {
    try {
        $log='Microsoft-Windows-WLAN-AutoConfig/Operational'
        if (!(Get-WinEvent -ListLog $log -ErrorAction Stop).IsEnabled) {throw 'Log desativado'}
        $boot=(Get-CimInstance Win32_OperatingSystem -Property LastBootUpTime -ErrorAction Stop).LastBootUpTime
        $events=@(Get-WinEvent -FilterHashtable @{LogName=$log;Id=8001,8003;StartTime=(Get-Date).AddDays(-7)} -MaxEvents 201 -ErrorAction Stop)
        $rows=@(foreach ($ev in ($events | Select-Object -First 200)) {
            $fields=@{}
            foreach ($field in ([xml]$ev.ToXml()).Event.EventData.Data) {$fields[$field.Name]=$field.InnerText}
            if (!$fields.InterfaceGuid) {throw 'Sem interface'}
            [pscustomobject]@{
                Id=$ev.Id;Time=$ev.TimeCreated;RecordId=$ev.RecordId;Guid=([guid]$fields.InterfaceGuid).ToString()
                SSID=$fields.SSID;Profile=$fields.ProfileName;Reason=$fields.Reason;Code=$fields.ReasonCode
            }
        })
        Resolve-WlanHistory $rows $Guid $Profile $boot ($events.Count -gt 200)
    } catch {@{Status='Indisponível';Items=@()}}
}

function Get-NetworkDevices {
    $profiles=@()
    try {$profiles=@(Get-NetConnectionProfile -ErrorAction Stop)} catch {}
    foreach ($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($nic.NetworkInterfaceType -eq 'Loopback') {continue}
        $ip=$nic.GetIPProperties()
        $i4=try {$ip.GetIPv4Properties().Index} catch {$null}
        $i6=try {$ip.GetIPv6Properties().Index} catch {$null}
        $names=@($profiles | Where-Object {$_.InterfaceIndex -in @($i4,$i6)} | ForEach-Object Name | Sort-Object -Unique)
        $kind=if ($nic.NetworkInterfaceType -eq 'Wireless80211') {'Wi-Fi'}
              elseif ($nic.NetworkInterfaceType -in 'Ppp','Tunnel' -or "$($nic.Name) $($nic.Description)" -match 'VPN|WireGuard|TAP-Windows|Wintun|Tailscale|AnyConnect') {'VPN/túnel possível'}
              elseif ([string]$nic.NetworkInterfaceType -like '*Ethernet*') {'Ethernet'}
              else {[string]$nic.NetworkInterfaceType}
        [pscustomobject]@{
            Key=$nic.Id.Trim('{}');Index4=$i4;Index6=$i6;Kind=$kind;Name=$nic.Name
            Status=[string]$nic.OperationalStatus
            Profile=$(if ($names.Count -eq 1) {$names[0]})
            Speed=$(if ($nic.Speed -gt 0) {"$([math]::Round($nic.Speed/1e6,1)) Mb/s"})
            Addresses=@($ip.UnicastAddresses | ForEach-Object {$_.Address.IPAddressToString})
        }
    }
}

function Get-LinkStamp ($Nic,$Route,$Family) {
    $value=@($Nic.Key,$Nic.Profile,$Route.InterfaceIndex,$Route.NextHop,$Family) -join '|'
    $sha=[Security.Cryptography.SHA256]::Create()
    try {([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($value)))).Replace('-','').ToLowerInvariant()}
    finally {$sha.Dispose()}
}

function Get-ActiveGateway ($Route,$Family) {
    $ip=$null
    if (![Net.IPAddress]::TryParse([string]$Route.NextHop,[ref]$ip)) {return}
    if ([Net.IPAddress]::IsLoopback($ip) -or $ip.IPAddressToString -in '0.0.0.0','::','255.255.255.255' -or $ip.IsIPv6Multicast) {return}
    if ($Family -eq 4 -and ($ip.AddressFamily -ne 'InterNetwork' -or $ip.GetAddressBytes()[0] -ge 224)) {return}
    if ($Family -eq 6 -and $ip.AddressFamily -ne 'InterNetworkV6') {return}
    if ($ip.IsIPv6LinkLocal) {$ip.ScopeId=[long]$Route.InterfaceIndex}
    $ip
}

function Get-NetworkView {
    $devices=@(Get-NetworkDevices)
    $readable=$true; $routes=try {@(Get-RouteTable)} catch {$readable=$false; $null}

    # Separar falha do provedor de uma tabela vazia.
    $wifi=try {@(Get-WifiStatus)} catch {$null}
    $notes=[Collections.Generic.List[string]]::new()
    $used=@{}
    $history=@{}
    $primary=@(foreach ($family in 4,6) {
        $choice=Select-DefaultRoute $routes $family
        if (!$readable) {$notes.Add("IPv$family · consulta indisponível.");continue}
        if ($choice.Note) {$notes.Add("IPv$family · $($choice.Note)")}
        $r=$choice.Route
        if (!$r) {continue}
        $candidates=@($devices | Where-Object {$_."Index$family" -eq $r.InterfaceIndex -and $_.Status -eq 'Up'})
        if ($candidates.Count -ne 1) {$notes.Add("IPv$family · associação da interface indisponível.");continue}
        $nic=$candidates[0]
        $used[$nic.Key]=$true
        $wireless=$nic.Kind -eq 'Wi-Fi'
        $radio=if ($wireless) {$wifi | Where-Object {$_.'Wi-Fi' -eq $nic.Name} | Select-Object -First 1}
        $profile=if ($radio.PerfilWiFi) {$radio.PerfilWiFi} else {$nic.Profile}
        if ($wireless -and !$history.ContainsKey($nic.Key)) {$history[$nic.Key]=Get-WlanHistory $nic.Key $profile}
        $log=$history[$nic.Key]
        $gw=Get-ActiveGateway $r $family
        $ips=@($nic.Addresses | Where-Object {($_.Contains(':')) -eq ($family -eq 6)})
        [pscustomobject]@{
            family=$family;adapter=$nic.Name;kind=$nic.Kind;rule=$choice.Rule
            network=$(if ($log.SSID) {$log.SSID} else {$profile})
            source=$(if ($log.SSID) {'SSID'} elseif ($profile) {'Perfil'})
            ip=$ips -join ', ';speed=$nic.Speed;gateway=$gw.IPAddressToString
            stamp=$(if ($gw) {Get-LinkStamp $nic $r $family})
            channel=$(if ($wireless) {Get-CurrentChannel $nic.Key} else {'Não se aplica'})
            signal=$(if ($wireless) {Format-LinkSignal $radio} else {'Não se aplica'})
            radio=$radio;history=$log
        }
    })
    $other=@(foreach ($d in $devices) {
        if ($used.ContainsKey($d.Key)) {continue}
        [pscustomobject]@{Grupo=$d.Kind;Adaptador=$d.Name;Estado=$d.Status;Perfil=$d.Profile;IP=$d.Addresses -join ', '}
    })
    @{primary=$primary;other=$other;notes=$notes.ToArray()}
}

function Measure-GatewayRtt ([int]$Family,[string]$Stamp) {
    $failure=@{estado='Indisponível'}
    try {
        $route=(Select-DefaultRoute @(Get-RouteTable) $Family).Route
        if (!$route) {return $failure}
        $nic=@(Get-NetworkDevices | Where-Object {$_."Index$Family" -eq $route.InterfaceIndex -and $_.Status -eq 'Up'})
        if ($nic.Count -ne 1 -or (Get-LinkStamp $nic[0] $route $Family) -cne $Stamp) {
            return @{estado='A rota mudou. Atualize a rede.'}
        }
        $gateway=Get-ActiveGateway $route $Family
        if (!$gateway) {return $failure}
        $reply=Send-GatewayEcho $gateway
        if ($reply.Status -eq 'Success' -and $reply.Address.Equals($gateway)) {
            return @{estado='OK';ms=[long]$reply.RoundtripTime}
        }
        @{estado='Sem resposta ICMP'}
    } catch {return $failure}
}

function Send-GatewayEcho ($Gateway) {
    $ping=[Net.NetworkInformation.Ping]::new()
    try {$ping.Send($Gateway,1500)} finally {$ping.Dispose()}
}



function Get-CurrentChannel ($Key,[switch]$Rssi) {
    try {
        $guid=[guid]$Key
        if (!('PanelWifiChannel' -as [type])) {
            Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class PanelWifiChannel {
    [DllImport("wlanapi.dll")] static extern uint WlanOpenHandle(uint version, IntPtr reserved, out uint negotiated, out IntPtr client);
    [DllImport("wlanapi.dll")] static extern uint WlanQueryInterface(IntPtr client, ref Guid id, int opcode, IntPtr reserved, out uint size, out IntPtr data, IntPtr type);
    [DllImport("wlanapi.dll")] static extern void WlanFreeMemory(IntPtr data);
    [DllImport("wlanapi.dll")] static extern uint WlanCloseHandle(IntPtr client, IntPtr reserved);
    public static int Read(Guid id, int opcode) {
        IntPtr client, data = IntPtr.Zero;
        uint version, size;
        if (WlanOpenHandle(2, IntPtr.Zero, out version, out client)!=0) return 0;
        try {
            // wlan_intf_opcode_interface_state = 6, connected = 1
            if (WlanQueryInterface(client,ref id,6,IntPtr.Zero,out size,out data,IntPtr.Zero)!=0 || size!=4 || Marshal.ReadInt32(data)!=1) return 0;
            WlanFreeMemory(data);
            data=IntPtr.Zero;
            // wlan_intf_opcode_channel_number = 8. No scan or location-sensitive connection query.
            if (WlanQueryInterface(client,ref id,opcode,IntPtr.Zero,out size,out data,IntPtr.Zero)!=0 || size!=4) return 0;
            return Marshal.ReadInt32(data);
        } finally {
            if(data!=IntPtr.Zero) WlanFreeMemory(data);
            WlanCloseHandle(client,IntPtr.Zero);
        }
    }
}
"@
        }
        if($Rssi){return [PanelWifiChannel]::Read($guid,0x10000102)}
        $channel=[PanelWifiChannel]::Read($guid,8)
        if ($channel -gt 0 -and $channel -le 233) {return $channel}
    } catch {}
}

function Format-LinkSignal ($Radio) {
    $db=[string]$Radio.'Sinal (RSSI)'
    if($db -match '^(-[1-9]\d{0,2}) dBm$' -and [int]$Matches[1] -ge -127){return $db}
    $bars=[string]$Radio.'Qualidade (Windows)'
    if($bars -match '^[0-5] / 5 barras$'){return $bars}
    return ''
}

function Convert-UpgradeList ([string[]]$lines) {
    $reading=$false
    foreach ($line in $lines) {
        if ($line -match '^\s*-{10,}\s*$') { $reading=$true; continue }
        if (!$reading) {continue}
        if (!$line.Trim() -or $line -match '^\d+ upgrades? available') {break}
        if ($line -match '^\s*(.+?)\s+([a-zA-Z0-9][a-zA-Z0-9._+-]*)\s+(\S+)\s+([0-9a-zA-Z][0-9a-zA-Z._+-]*)(?:\s+winget)?\s*$') {
            if ($Matches[3] -match '…|Unknown|Desconhecido') {continue}
            [pscustomobject]@{Nome=$Matches[1];Id=$Matches[2];Atual=$Matches[3];Nova=$Matches[4];Chave=[guid]::NewGuid().ToString('N')}
        }
    }
}

function Get-UpgradeList {
    $exe=Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    $old=[Console]::OutputEncoding
    try {
        [Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
        $lines=@(& $exe upgrade --source winget --disable-interactivity --output-locale en-US 2>&1)
        if ($LASTEXITCODE -eq -1978335189) {return}
        if ($LASTEXITCODE -ne 0) {throw 'WinGet indisponível'}
        $items=@(Convert-UpgradeList $lines)
        if (!$items.Count -and !($lines -match 'No installed package|No applicable upgrade|0 upgrades available')) {throw 'Formato desconhecido'}
        $items
    } finally {[Console]::OutputEncoding=$old}
}

function Start-SelectedUpgrade ($item) {
    $exe=Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    if ($item.Id -notmatch '^[A-Za-z0-9][A-Za-z0-9._+-]*$' -or $item.Nova -notmatch '^[A-Za-z0-9][A-Za-z0-9._+-]*$') {throw 'Seleção inválida'}
    $info=[Diagnostics.ProcessStartInfo]::new()
    $info.FileName=$exe
    $info.UseShellExecute=$false
    foreach ($arg in 'upgrade','--source','winget','--exact','--id',$item.Id,'--version',$item.Nova,'--interactive') {
        $info.ArgumentList.Add($arg)
    }
    [Diagnostics.Process]::Start($info)
}

function Get-InstallState ($job) {
    if ($job.Process -and $job.Process.HasExited) {
        $job.State=if ($job.Process.ExitCode -eq 0) {'concluida'} else {'falha'}
        $job.Process.Dispose()
        $job.Process=$null
        $job.Clock.Stop()
    }
    @{estado=$job.State;nome=$job.Name;segundos=[int]$job.Clock.Elapsed.TotalSeconds;id=$job.Id}
}


. "$PSScriptRoot\Sessoes.ps1"
function Start-PanelWeb {
    . "$PSScriptRoot\Tarefas.ps1"
    $tasks=@{}
    $install=@{State="livre";Clock=[Diagnostics.Stopwatch]::new()}
    $socket=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $socket.ExclusiveAddressUse=$true
    $socket.Start()
    try {
        $base="http://127.0.0.1:$($socket.LocalEndpoint.Port)"
        $token=[guid]::NewGuid().ToString('N')+[guid]::NewGuid().ToString('N')
        $html=Get-Content -LiteralPath "$PSScriptRoot\index.html" -Raw -Encoding UTF8
        $offers=@()
        $end=$false
        Write-Host "Painel local em $base • Mantenha esta janela aberta. Ctrl+C encerra."
        Start-Process "$base/#$token"
        while (!$end) {
            Update-ReadTasks $tasks
            $null=Get-InstallState $install
            if (!$socket.Pending()) {Start-Sleep -Milliseconds 100; continue}
            $client=$socket.AcceptTcpClient()
            try {
                $client.ReceiveTimeout=2500
                $client.SendTimeout=5000
                $stream=$client.GetStream()
                $reader=[IO.StreamReader]::new($stream,[Text.Encoding]::ASCII)
                $first=$reader.ReadLine()
                $headers=@{}
                for ($i=0;$i -lt 64;$i++) {
                    $line=$reader.ReadLine()
                    if (!$line) {break}
                    if ($line -match '^([^:]+):\s*(.*)$') {$headers[$Matches[1]]=$Matches[2]}
                }
                $code='403 Forbidden'; $body='{}'; $mime='application/json'
                if ("http://$($headers.Host)" -eq $base) {
                    if ($first -eq 'GET / HTTP/1.1') {
                        $code='200 OK'; $mime='text/html'; $body=$html
                    } elseif ($headers.Origin -eq $base -and $headers['X-Painel'] -ceq $token -and $first -cmatch '^POST /([a-z0-9/]+) HTTP/1.1$') {
                        $route=$Matches[1]
                        try {
                            $data=switch -Regex ($route) {


                                '^perfil$' {
                                    Initialize-LocalFiles
                                    $homeDir=Get-CheckedDirectory ([Environment]::GetFolderPath('UserProfile'))
                                    if (!$profileJob) {$profileJob=[LocalFiles]::StartProfile($homeDir.FullName)}
                                    if (!$profileJob.IsCompleted) { @{pendente=$true};break }
                                    $finished=$profileJob
                                    $profileJob=$null
                                    $size=$finished.GetAwaiter().GetResult()
                                    @{gib=[math]::Round($size[1]/1GB,2);arquivos=$size[0];omitidos=$size[2]}
                                }
                                '^previa$' {
                                    $plan=@{}
                                    $root=Get-UserTempRoot
                                    Initialize-LocalFiles
                                    $totals=[LocalFiles]::Measure($root,$true)
                                    $summary=Measure-TempPreview $root $plan
                                    @{resumo=$summary;total=$totals[0];omitidos=$totals[2];chave=$plan.Key}
                                }
                                '^limpar/([a-f0-9]{32})$' {
                                    if ($install.Process) {throw "Instalação em andamento"}
                                    Invoke-TempCleanup $plan $Matches[1]
                                }
                                '^iniciar/(buscar|sessoes|resumo|uso|discos|wifi|impressoras|defender|pendencias|ofertas|dados)$' {
                                    
                                    $name=$Matches[1]
                                    if ($name -eq 'sessoes' -and !(Test-PanelAdmin)) {throw 'Acesso restrito'}
                                    if ($name -eq 'buscar' -and $install.Process) {throw 'Instalação em andamento'}
                                    if (!$tasks[$name].Process) {
                                        if ($name -eq 'buscar') {$offers=@()}
                                        $tasks[$name]=Start-ReadTask $name
                                    }
                                    @{id=$tasks[$name].Id}
                                }
                                '^iniciar/rtt([46])/([a-f0-9]{64})$' {
                                    $family=[int]$Matches[1]
                                    $stamp=$Matches[2]
                                    $name="rtt$family"
                                    $approved=@($tasks.wifi.Result.primary | Where-Object {$_.family -eq $family -and $_.stamp -ceq $stamp})
                                    if ($approved.Count -ne 1 -or $tasks[$name].Process) {throw 'Rota indisponível'}
                                    $tasks[$name]=Start-ReadTask $name $stamp
                                    @{id=$tasks[$name].Id}
                                }
                                '^consulta/([a-f0-9]{32})$' {
                                    
                                    $id=$Matches[1]
                                    $job=$tasks.Values | Where-Object Id -CEQ $id
                                    if (!$job) {throw 'Consulta inválida'}
                                    if ($job.Process) {@{pendente=$true}}
                                    elseif ($job.Error) {@{erro=$job.Error}}
                                    else {
                                        if ($job.Name -eq 'buscar' -and !$job.Delivered) {
                                            $offers=@($job.Result.itens)
                                            $expires=[datetime]::UtcNow.AddMinutes(15)
                                            $job.Delivered=$true
                                        }
                                        $job.Result
                                    }
                                }
                                '^atualizar/([a-f0-9]{32})$' {
                                    if ($install.Process -or $tasks.buscar.Process) {throw "Operação em andamento"}
                                    $key=$Matches[1]
                                    $selected=@($offers | Where-Object Chave -CEQ $key)
                                    if ($selected.Count -ne 1 -or [datetime]::UtcNow -gt $expires) {throw 'Expirado'}
                                    $offers=@()
                                    $install=@{State='falha';Clock=[Diagnostics.Stopwatch]::StartNew();Name=$selected[0].Nome;Id=$key}
                                    try {
                                        $install.Process=Start-SelectedUpgrade $selected[0]
                                        $install.State='executando'
                                    } catch {$install.Clock.Stop()}
                                    Get-InstallState $install
                                }
                                '^instalacao$' {Get-InstallState $install}
                                '^sair$' {if ($install.Process) {throw 'Instalação em andamento'}; $end=$true; @{ok=$true}}
                                default {throw 'Rota inválida'}
                            }
                            $body=ConvertTo-Json -InputObject $data -Depth 8 -Compress
                            $code='200 OK'
                        } catch {$code='400 Bad Request'}
                    }
                }
                $bytes=[Text.Encoding]::UTF8.GetBytes($body)
                $head=@("HTTP/1.1 $code","Content-Type: $mime; charset=utf-8","Content-Length: $($bytes.Length)",'Connection: close','Cache-Control: no-store','Referrer-Policy: no-referrer','X-Content-Type-Options: nosniff',"Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",'','') -join [Environment]::NewLine
                $buffer=[Text.Encoding]::ASCII.GetBytes($head)
                $stream.Write($buffer,0,$buffer.Length)
                $stream.Write($bytes,0,$bytes.Length)
                if ($route -like 'consulta/*' -and $code -eq '200 OK' -and $data.painel -and !$ready) {
                    Write-Host 'Painel conectado. Dados enviados ao navegador.'
                    $ready=$true
                }
            } catch { Write-Verbose 'Conexão interrompida' } finally {$client.Close()}
        }
    } finally {$socket.Stop(); foreach ($job in $tasks.Values) {Stop-ReadTask $job}}
}














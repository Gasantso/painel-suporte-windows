function Start-ReadTask ($Name,$Stamp) {
    $info=[Diagnostics.ProcessStartInfo]::new()
    $info.FileName=Join-Path $PSHOME 'pwsh.exe'
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    $info.RedirectStandardOutput=$true
    $info.RedirectStandardError=$true
    $info.StandardOutputEncoding=[Text.Encoding]::UTF8
    foreach ($arg in '-NoLogo','-NoProfile','-NonInteractive','-File',"$PSScriptRoot\Consulta.ps1",$Name) {
        $info.ArgumentList.Add($arg)
    }
    if ($Stamp) {$info.ArgumentList.Add($Stamp)}
    $proc=[Diagnostics.Process]::Start($info)
    @{
        Name=$Name;Process=$proc;Output=$proc.StandardOutput.ReadToEndAsync()
        Errors=$proc.StandardError.ReadToEndAsync();Clock=[Diagnostics.Stopwatch]::StartNew()
        Limit=$(if ($Stamp -or $Name -eq 'uso') {12} else {90});Id=[guid]::NewGuid().ToString('N')
    }
}

function Stop-ReadTask ($Job) {
    if (!$Job.Process) {return}
    try {if (!$Job.Process.HasExited) {$Job.Process.Kill($true)}} catch {}
    $Job.Process.Dispose()
    $Job.Process=$null
}

function Update-ReadTasks ($Tasks) {
    foreach ($job in @($Tasks.Values)) {
        if (!$job.Process) {continue}
        if ($job.Clock.Elapsed.TotalSeconds -ge $job.Limit) {
            $job.Error='tempo'
            Stop-ReadTask $job
        } elseif ($job.Process.HasExited -and $job.Output.IsCompleted) {
            try {
                if ($job.Process.ExitCode -ne 0) {throw 'Falha'}
                $job.Result=ConvertFrom-Json -InputObject $job.Output.Result -AsHashtable -ErrorAction Stop
                if (!$job.Result) {throw 'Sem dados'}
            } catch {$job.Error='falha'}
            finally {Stop-ReadTask $job}
        }
    }
}



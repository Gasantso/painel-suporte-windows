# CPU e disco já vêm em unidades por intervalo. GPU usa duas leituras em 100 ns.
function Read-LocalCounter ($Class,[string[]]$Fields,$Filter) {
    $options=@{ClassName=$Class;Property=$Fields;ErrorAction='Stop';OperationTimeoutSec=4}
    if($Filter){$options.Filter=$Filter}
    try {Get-CimInstance @options} catch {}
}

function Get-BusiestEngine ($Before,$After) {
    $first=@{}
    $engines=@{}
    foreach($row in $Before){
        if($row.Name){$first[$row.Name]=$row}
    }
    foreach($row in $After){
        if($row.Name -notmatch '^pid_\d+_(luid_[\da-fx]+_[\da-fx]+_phys_\d+_eng_\d+)_engtype_'){continue}
        $engine=$Matches[1]
        $start=$first[$row.Name]
        if($null -eq $start.RunningTime -or $null -eq $row.RunningTime){continue}
        $elapsed=[double]$row.Timestamp_Sys100NS - [double]$start.Timestamp_Sys100NS
        $active=[double]$row.RunningTime - [double]$start.RunningTime
        if($elapsed -le 0 -or $active -lt 0 -or $active -gt $elapsed){continue}
        $engines[$engine]+=100.0*$active/$elapsed
    }
    if($engines.Count){
        $max=($engines.Values | Measure-Object -Maximum).Maximum
        return [math]::Round([math]::Min(100.0,[double]$max),1)
    }
}

function Get-HardwareSample {
    $gpuClass='Win32_PerfRawData_GPUPerformanceCounters_GPUEngine'
    $fields='Name','RunningTime','Timestamp_Sys100NS'
    $before=@(Read-LocalCounter $gpuClass $fields)
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $cpu=Read-LocalCounter Win32_PerfFormattedData_PerfOS_Processor PercentProcessorTime "Name='_Total'"
    $os=Read-LocalCounter Win32_OperatingSystem FreePhysicalMemory,TotalVisibleMemorySize
    $disk=Read-LocalCounter Win32_PerfFormattedData_PerfDisk_PhysicalDisk DiskReadBytesPersec,DiskWriteBytesPersec "Name='_Total'"
    $volumes=@(foreach($v in Read-LocalCounter Win32_LogicalDisk DeviceID,FreeSpace,Size 'DriveType=3'){
        if($v.DeviceID -match '^[A-Z]:$' -and $v.Size -gt 0 -and $null -ne $v.FreeSpace -and $v.FreeSpace -le $v.Size){
            @{drive=$v.DeviceID;used=($v.Size-$v.FreeSpace)/1GB;total=$v.Size/1GB}
        }
    })
    $total=$os.TotalVisibleMemorySize
    $free=$os.FreePhysicalMemory
    $ram=if($total -gt 0 -and $null -ne $free -and $free -le $total){
        @{used=($total-$free)/1MB;total=$total/1MB;percent=100.0*($total-$free)/$total}
    }
    $gpu=if($before.Count){
        if($clock.ElapsedMilliseconds -lt 450){Start-Sleep -Milliseconds (450-$clock.ElapsedMilliseconds)}
        Get-BusiestEngine $before @(Read-LocalCounter $gpuClass $fields)
    }
    @{
        cpu=$(if($null -ne $cpu.PercentProcessorTime -and $cpu.PercentProcessorTime -le 100){$cpu.PercentProcessorTime})
        ram=$ram
        gpu=$gpu
        read=$(if($null -ne $disk.DiskReadBytesPersec){$disk.DiskReadBytesPersec/1e6})
        write=$(if($null -ne $disk.DiskWriteBytesPersec){$disk.DiskWriteBytesPersec/1e6})
        volumes=$volumes
    }
}

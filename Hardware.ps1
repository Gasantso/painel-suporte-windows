function Read-HardwareClass ($ClassName,[string[]]$Fields) {
    try { Get-CimInstance -ClassName $ClassName -Property $Fields -ErrorAction Stop }
    catch { Write-Verbose "Consulta indisponível: $ClassName" }
}

function Get-HardwareSummary {
    $cpu=@(Read-HardwareClass Win32_Processor Name,NumberOfCores,NumberOfLogicalProcessors)
    $ram=@(Read-HardwareClass Win32_PhysicalMemory Capacity,SMBIOSMemoryType)
    $gpu=@(Read-HardwareClass Win32_VideoController Name)
    $disks=@(Read-HardwareClass Win32_DiskDrive Model,Size)
    $pc=Read-HardwareClass Win32_ComputerSystem Manufacturer,Model
    $bios=Read-HardwareClass Win32_BIOS SMBIOSBIOSVersion
    $board=Read-HardwareClass Win32_BaseBoard Product
    $types=@{20='DDR';21='DDR2';24='DDR3';26='DDR4';27='LPDDR';28='LPDDR2';29='LPDDR3';30='LPDDR4';34='DDR5';35='LPDDR5'}
    $sizes=@($ram | Where-Object Capacity -gt 0)
    $total=if ($sizes.Count -and $sizes.Count -eq $ram.Count) {
        '{0:0.##} GiB' -f (($sizes | Measure-Object Capacity -Sum).Sum / 1GB)
    }
    $modules=@(foreach ($m in $sizes) {
        ('{0:0.##} GiB {1}' -f ($m.Capacity/1GB),$types[[int]$m.SMBIOSMemoryType]).Trim()
    })
    $drives=@(foreach ($drive in $disks) {
        if ($drive.Size -gt 0) { '{0} · {1:0.#} GiB' -f $drive.Model,($drive.Size/1GB) }
    })
    [pscustomobject]@{
        Processador=($cpu.Name | Sort-Object -Unique) -join ' + '
        Nucleos=$(if ($cpu.Count -and !@($cpu | Where-Object NumberOfCores -le 0).Count) {($cpu | Measure-Object NumberOfCores -Sum).Sum})
        Logicos=$(if ($cpu.Count -and !@($cpu | Where-Object NumberOfLogicalProcessors -le 0).Count) {($cpu | Measure-Object NumberOfLogicalProcessors -Sum).Sum})
        RAM=$total
        Modulos=$modules -join ' + '
        Video=($gpu.Name | Sort-Object -Unique) -join [Environment]::NewLine
        Unidades=$drives -join [Environment]::NewLine
        Fabricante=$pc.Manufacturer
        Modelo=$pc.Model
        PlacaMae=($board.Product -join ', ')
        BIOS=$bios.SMBIOSBIOSVersion
    }
}

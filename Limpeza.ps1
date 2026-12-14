function Initialize-LocalFiles {
    if (!('LocalFiles' -as [type])) { Add-Type -Path "$PSScriptRoot\Arquivos.cs" }
}
function Get-CheckedDirectory ([string]$Root) {
    $dir = [IO.DirectoryInfo]::new($Root)
    if ($dir.FullName -notmatch '^[A-Za-z]:\\' -or [IO.DriveInfo]::new($dir.Root.Name).DriveType -ne 'Fixed') {throw 'Caminho não local'}
    for ($p=$dir; $p; $p=$p.Parent) {
        if (!$p.Exists -or ($p.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw 'Raiz indisponível'}
    }
    $dir
}
function Get-UserTempRoot {
    $expected=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Temp'
    $actual=[IO.Path]::GetFullPath($env:TEMP).TrimEnd('\')
    if ($actual -ne $expected) {throw 'TEMP redirecionado'}
    (Get-CheckedDirectory $expected).FullName
}
function Measure-TempPreview ([string]$Root,[hashtable]$Plan=@{}) {
    $dir=Get-CheckedDirectory $Root
    $limit=[datetime]::UtcNow.AddDays(-7)
    $bytes=$total=0L
    $items=[Collections.Generic.List[object]]::new()
    foreach ($file in $dir.EnumerateFiles()) {
        $total++
        if (($file.Attributes -band 5143) -or $file.LastWriteTimeUtc -ge $limit -or $file.CreationTimeUtc -ge $limit -or $file.Extension -ne '.tmp') {continue}
        $items.Add(@{Name=$file.Name;Size=$file.Length;Write=$file.LastWriteTimeUtc.ToFileTimeUtc();Created=$file.CreationTimeUtc.ToFileTimeUtc()})
        $bytes+=$file.Length
    }
    $Plan.Items=$items
    $Plan.Root=$dir.FullName
    $Plan.Expires=[datetime]::UtcNow.AddMinutes(2)
    $Plan.Key=[guid]::NewGuid().ToString('N')
    [pscustomobject]@{TotalRaiz=$total;ArquivosTMP=$items.Count;Bytes=$bytes;MiB=[math]::Round($bytes/1MB,2);OutrosOuRecentes=$total-$items.Count}
}
function Invoke-TempCleanup ($Plan,[string]$Key) {
    if (!$Key -or $Key -cne $Plan.Key -or $Plan.Expires -lt [datetime]::UtcNow) {throw 'Confirmação inválida'}
    $Plan.Key=$null
    Initialize-LocalFiles
    $removed=$bytes=0L
    foreach ($item in $Plan.Items) {
        $root=Get-UserTempRoot
        if ($root -ne $Plan.Root) {throw 'Raiz alterada'}
        if ([LocalFiles]::RemoveTemp($root,$item.Name,$item.Size,$item.Write,$item.Created)) {$removed++;$bytes+=$item.Size}
    }
    @{removidos=$removed;ignorados=$Plan.Items.Count-$removed;bytes=$bytes}
}

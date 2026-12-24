# Mede a CPU do DeskWeb somada a dos processos do WebView2 que ele abriu, em % da maquina inteira.
# Uso: powershell -ExecutionPolicy Bypass -File medir-cpu.ps1 [-Segundos 30]
param([int]$Segundos = 30)

function Get-DeskWebProcessIds {
    $all = Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, Name
    $ids = @($all | Where-Object Name -eq 'deskweb.exe' | ForEach-Object ProcessId)
    do {
        $before = $ids.Count
        $ids += @($all | Where-Object { $ids -contains $_.ParentProcessId -and $ids -notcontains $_.ProcessId } |
            ForEach-Object ProcessId)
    } while ($ids.Count -gt $before)
    return $ids
}

function Get-CpuSeconds($ids) {
    $total = 0.0
    foreach ($p in Get-Process -Id $ids -ErrorAction SilentlyContinue) { $total += $p.TotalProcessorTime.TotalSeconds }
    return $total
}

$ids = Get-DeskWebProcessIds
if (-not $ids) { Write-Host 'O DeskWeb nao esta aberto.'; exit 1 }
$clock = [Diagnostics.Stopwatch]::StartNew()
$start = Get-CpuSeconds $ids
Start-Sleep -Seconds $Segundos
$used = (Get-CpuSeconds $ids) - $start
$cores = [Environment]::ProcessorCount
$percent = 100 * $used / $clock.Elapsed.TotalSeconds / $cores
$memory = (Get-Process -Id $ids -ErrorAction SilentlyContinue | Measure-Object WorkingSet64 -Sum).Sum / 1MB
'{0:N1}% da maquina ({1:N1}% de um nucleo, {2} nucleos), {3:N0} MB, {4} processos' -f `
    $percent, ($percent * $cores), $cores, $memory, $ids.Count

# Windows Yangilash V8 - kirish nuqtasi. PowerShell 2.0+
$ErrorActionPreference = "Stop"
$Papka = Split-Path -Parent $MyInvocation.MyCommand.Path
try {
    . (Join-Path $Papka "yukla.ps1")
    Import-Yv6Modullar $Papka @("xavfsizlik", "cpu", "diagnostika", "iso", "ilova", "platforma")
    # PowerShell 7 da Get-WmiObject yo'q: diagnostika ishlamaydi
    if (-not (Get-Command Get-WmiObject -ErrorAction SilentlyContinue)) { throw "Bu PowerShell da Get-WmiObject yo'q (PowerShell 7?). YANGILASH.bat orqali Windows PowerShell da ishga tushiring." }
    # Bir vaqtda ikkinchi nusxa boshlanmaydi. Istisno = oldingi egasi o'lgan, qulf bizniki.
    try { $qulf = New-Object System.Threading.Mutex($false, "Global\YangilashV6") }
    catch { throw "Dastur boshqa hisobda ishlayotgan bo'lishi mumkin, qulf ochilmadi: $($_.Exception.Message)" }
    $bosh = $true
    try { $bosh = $qulf.WaitOne(0, $false) } catch { }
    if (-not $bosh) { throw "Dastur allaqachon ishlayapti: ikkinchi marta boshlanmaydi." }
    $M = New-Muhit
    exit (Start-Yangilash $M)
} catch {
    Write-Host "XATO: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "Yuqoridagi sababni tuzating; modul xatosi bo'lsa ZIP arxiv to'liq ochilganini tekshiring." -ForegroundColor Yellow
    try {
        $log = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "YangilashV6_xato.log")
        [System.IO.File]::AppendAllText($log, "$(Get-Date) $($_.Exception.Message)`r`n$($_.InvocationInfo.PositionMessage)`r`n", [System.Text.Encoding]::UTF8)
        Write-Host "Xato jurnali: $log"
    } catch { Write-Host "Xato jurnalga yozilmadi: $($_.Exception.Message)" -ForegroundColor Yellow }
    exit 1
}

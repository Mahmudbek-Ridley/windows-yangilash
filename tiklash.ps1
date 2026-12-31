# Zaxiradan YANGI papkaga tiklash. Mavjud fayllarga tegmaydi. PowerShell 2.0+
$ErrorActionPreference = "Stop"
$Papka = Split-Path -Parent $MyInvocation.MyCommand.Path
# Har bir xato jurnalga ham yoziladi (modul yuklanmagan bo'lsa ham)
function Write-TiklashXato($Matn) {
    try {
        $log = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "YangilashV6_xato.log")
        [System.IO.File]::AppendAllText($log, "$(Get-Date) TIKLASH: $Matn`r`n", [System.Text.Encoding]::UTF8)
        Write-Host "Xato jurnali: $log"
    } catch { Write-Host "Xato jurnalga yozilmadi: $($_.Exception.Message)" -ForegroundColor Yellow }
}
try {
    . (Join-Path $Papka "yukla.ps1")
    Import-Yv6Modullar $Papka @("xavfsizlik")
    $z = "$(Read-Host 'Zaxira papkasi (ichida manifest.tsv bor)')".Trim().Trim('"')
    $y = "$(Read-Host 'Tiklanadigan YANGI papka (masalan D:\Tiklangan)')".Trim().Trim('"')
    if (-not $z -or -not $y) { Write-Host "Ikkala yo'l ham kerak." -ForegroundColor Red; exit 1 }
    Write-Host "Tekshirilib tiklanmoqda... (to'xtatish: Q)"
    $x = Restore-Zaxira $z $y -Bekor { try { while ([Console]::KeyAvailable) { if ([Console]::ReadKey($true).Key -eq "Q") { return $true } } } catch { }; return $false }
    if ($x) { Write-Host $x -ForegroundColor Red; Write-TiklashXato $x; Write-Host "Hisobot (yaratilgan bo'lsa): $($y.TrimEnd('\')).tiklash_*.txt"; exit 1 }
    Write-Host "Hisobot fayli: $($y.TrimEnd('\')).tiklash_*.txt"
    Write-Host "Tiklandi va SHA-256 bilan tekshirildi: $y" -ForegroundColor Green
    exit 0
} catch { Write-Host "XATO: $($_.Exception.Message)" -ForegroundColor Red; Write-TiklashXato $_.Exception.Message; exit 1 }

# Tezkor rejim: tekshirish + zaxira. O'rnatishga TEGMAYDI. PowerShell 2.0+
$ErrorActionPreference = "Stop"
$Papka = Split-Path -Parent $MyInvocation.MyCommand.Path
try {
    . (Join-Path $Papka "yukla.ps1")
    Import-Yv6Modullar $Papka @("xavfsizlik", "cpu", "diagnostika", "iso", "ilova", "platforma")
    $soat = [System.Diagnostics.Stopwatch]::StartNew()
    $M = New-Muhit
    Write-Host "Kompyuter tekshirilmoqda..."
    $i = & $M.Tizim
    foreach ($q in @(Get-Hisobot $i (Get-Moslik $i))) {
        $rang = @{ "HA" = "Green"; "?" = "Yellow"; "YOQ" = "Red" }["$($q.Holat)"]
        if ($rang) { Write-Host $q.Matn -ForegroundColor $rang } else { Write-Host $q.Matn }
    }
    $manba = @(& $M.Papkalar)
    Write-Host "`nZaxiraga olinadigan papkalar:" -ForegroundColor Yellow
    foreach ($p in $manba) { Write-Host "  $p" }
    Write-Host "AppData, brauzer va dastur ma'lumotlari hamda boshqa foydalanuvchilar KIRMAYDI."
    $disk = "$(Read-Host 'Tashqi disk (masalan E), faqat tekshirish uchun Enter')".Trim()
    if ($disk) {
        if ($disk -match '^[A-Za-z]:?\\?$') { $disk = $disk.Substring(0, 1) + ":\" }
        $x = & $M.DiskTekshir $disk $manba
        if ($x) { throw $x }
        $vaqt = Get-Date -Format 'yyyyMMdd_HHmmss'
        $dest = [System.IO.Path]::Combine($disk, "Zaxira_$($env:COMPUTERNAME)_$vaqt")
        Write-Host "Zaxira olinmoqda (to'xtatish: Q)..."
        $r = New-Zaxira -Manbalar $manba -Manzil $dest -Bekor $M.Bekor -Jurnal (Join-Path $M.DataDir "zaxira_$vaqt.txt")
        if (-not $r.Ok) { throw "Zaxira to'liq emas: $(@($r.Xatolar | Select-Object -First 5) -join '; ')" }
        Write-Host "ZAXIRA TAYYOR: $($r.Papka) ($($r.Soni) fayl)" -ForegroundColor Green
    } else { Write-Host "Zaxira OLINMADI (faqat tekshirildi)." -ForegroundColor Yellow }
    Write-Host ("Vaqt: {0:N1} daqiqa" -f $soat.Elapsed.TotalMinutes)
    exit 0
} catch {
    Write-Host "XATO: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

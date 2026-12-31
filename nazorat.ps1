# Qayta yuklangandan keyingi nazorat. Windowsni o'zgartirmaydi. PowerShell 2.0+
# Chiqish kodi 0 faqat: build yangilangan VA zaxiradagi fayllar joyida.
$ErrorActionPreference = "Stop"
$Papka = Split-Path -Parent $MyInvocation.MyCommand.Path
$joy = $env:LOCALAPPDATA
if (-not $joy) { $joy = [System.IO.Path]::GetTempPath() }
$joy = Join-Path $joy "YangilashV6"
try {
    if (-not (Test-Path -LiteralPath $joy)) { $null = New-Item -ItemType Directory -Path $joy }
    . (Join-Path $Papka "yukla.ps1")
    Import-Yv6Modullar $Papka @("xavfsizlik", "cpu", "diagnostika")
    if (-not (Get-Command Get-WmiObject -ErrorAction SilentlyContinue)) { throw "Bu PowerShell da Get-WmiObject yo'q (PowerShell 7?). NAZORAT.bat orqali ishga tushiring." }
    # RunOnce va qo'lda NAZORAT.bat bir vaqtda ishlamasin
    $qulf = New-Object System.Threading.Mutex($false, "Local\YangilashV6Nazorat")
    $bosh = $true
    try { $bosh = $qulf.WaitOne(0, $false) } catch { }
    if (-not $bosh) { Write-Host "Nazorat allaqachon boshqa oynada ishlayapti." -ForegroundColor Yellow; exit 1 }
    $data = Join-Path "$env:ProgramData" "YangilashV6"
    $h = Get-Holat (Join-Path $data "holat.txt")
    if (-not $h) { Write-Host "Yangilash boshlanmagan (holat fayli yo'q)." -ForegroundColor Yellow; exit 1 }
    if ($h["dastur"] -and -not (Test-Path -LiteralPath $h["dastur"])) {
        Write-Host "Diqqat: dastur papkasi yo'qolgan yoki ko'chirilgan: $($h['dastur'])" -ForegroundColor Yellow
    }
    $i = Get-Tizim
    $yuklash = [long]0
    try { $yuklash = [System.Management.ManagementDateTimeConverter]::ToDateTime((Get-WmiObject Win32_OperatingSystem).LastBootUpTime).ToUniversalTime().Ticks } catch { }
    $setup = (@(Get-Process -Name setupprep, setuphost -ErrorAction SilentlyContinue).Count -gt 0)
    $baho = Get-HolatBaho $h $i.Build $i.Tahrir $yuklash $setup
    Write-Host "Zaxira fayllari tekshirilmoqda..."
    # Yangilashdan keyin tashqi disk boshqa harf olishi mumkin (Join-Path yo'q diskda xato beradi)
    $z = "$($h['zaxira'])"
    if ($z -match '^[A-Za-z]:\\.' -and -not (Test-Path -LiteralPath ([System.IO.Path]::Combine($z, "manifest.tsv")))) {
        foreach ($d in [System.IO.DriveInfo]::GetDrives()) {
            $c = [System.IO.Path]::Combine($d.Name, $z.Substring(3))
            if (Test-Path -LiteralPath ([System.IO.Path]::Combine($c, "manifest.tsv"))) { $z = $c; Write-Host "Zaxira boshqa harfda topildi: $z" -ForegroundColor Yellow; break }
        }
    }
    $n = Get-NazoratNatija $baho $z
    $q = @("Nazorat: $(Get-Date)", "Build: $($h['build']) -> $($i.Build)", "Windows yangilanishi: $($n.Baho)", "Fayllar: $($n.Fayllar)", "Litsenziya: $($i.Litsenziya)")
    if ($null -eq $i.QurilmaXato) { $q += "Qurilmalar: UNKNOWN" } else { $q += "Xatoli qurilmalar: $(@($i.QurilmaXato).Count)"; $q += @($i.QurilmaXato) }
    $q += @($n.Farq)
    if ($n.Kod -eq 0) { $q += "YAKUN: MUVAFFAQIYATLI" } else { $q += "YAKUN: TASDIQLANMADI (C:\`$WINDOWS.~BT\Sources\Panther va C:\Windows\Panther jurnallarini ko'ring)" }
    # Ro'yxat uzun bo'lsa ham YAKUN qatori ekranda ko'rinsin
    $ekran = $q
    if ($q.Count -gt 30) { $ekran = @($q | Select-Object -First 28) + @("... (to'liq ro'yxat hisobot faylida)", $q[$q.Count - 1]) }
    foreach ($x in $ekran) { Write-Host $x }
    $f = Join-Path $joy "nazorat_$(Get-Date -Format 'yyyyMMdd_HHmmss').txt"
    [System.IO.File]::WriteAllLines($f, [string[]]$q, [System.Text.Encoding]::UTF8)
    Write-Host "Hisobot: $f"
    if ($n.Kod -ne 0) { Write-Host "Keyinroq qayta tekshirish uchun NAZORAT.bat ni qo'lda oching." -ForegroundColor Yellow }
    # Bir martalik tabrik: faqat tasdiqlangan muvaffaqiyatda (Kod 0), har bir yangilash urinishi uchun bir marta.
    # CreateNew: belgi fayli allaqachon bo'lsa (yoki yozib bo'lmasa) yozuv chiqmaydi.
    $urinish = [long]0
    if ($n.Kod -eq 0 -and [long]::TryParse("$($h['vaqt'])", [ref]$urinish)) {
        try {
            $belgi = New-Object System.IO.FileStream((Join-Path $joy "tabrik_$urinish.belgi"), [System.IO.FileMode]::CreateNew)
            $belgi.Close()
            Write-Host ""
            Write-Host "Mahmudbek Siz bilan birga ishlash xar doim maroqli" -ForegroundColor Green
        } catch { }
    }
    exit $n.Kod
} catch {
    Write-Host "XATO: $($_.Exception.Message)" -ForegroundColor Red
    try { [System.IO.File]::AppendAllText((Join-Path $joy "nazorat_xato.log"), "$(Get-Date) $($_.Exception.Message)`r`n") } catch { }
    exit 1
}

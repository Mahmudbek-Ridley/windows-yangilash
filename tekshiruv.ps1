# V9 sinovlari. Hech narsa o'rnatmaydi. Faqat TEMP ichidagi o'z papkasiga yozadi va uni o'chirmaydi.
param([string]$Natija = "")
$Papka = Split-Path -Parent $MyInvocation.MyCommand.Path
$Win = ([System.IO.Path]::DirectorySeparatorChar -eq '\')
if (-not $Natija) { $Natija = Join-Path $Papka "TEST-NATIJA.txt" }
$script:ok = 0; $script:fail = 0; $script:skip = 0
$script:log = New-Object System.Collections.ArrayList
function Yoz($s, $rang) { [void]$script:log.Add($s); if ($rang) { Write-Host $s -ForegroundColor $rang } else { Write-Host $s } }
function Check($nom, [scriptblock]$s) {
    # Faqat bitta mantiqiy $true muvaffaqiyat: ortiqcha chiqishlar "o'tdi" bo'lib ko'rinmasin
    try { $q = @(& $s); $javob = ($q.Count -eq 1 -and $q[0] -is [bool] -and $q[0]) } catch { $javob = $false; $nom = "$nom ($($_.Exception.Message))" }
    if ($javob) { $script:ok++; Yoz "[O'TDI] $nom" "Green" } else { $script:fail++; Yoz "[XATO]  $nom" "Red" }
}
function WinCheck($nom, [scriptblock]$s) { if ($Win) { Check $nom $s } else { $script:skip++; Yoz "[O'TKAZILDI: Windows kerak] $nom" "Yellow" } }
function Guruh($n) { Yoz ""; Yoz "--- $n" }

Yoz "Sinov: $(Get-Date)"
Yoz "PowerShell: $($PSVersionTable.PSVersion); OS: $([Environment]::OSVersion.VersionString)"

Guruh "Statik tekshiruvlar"
$kodlar = @(Get-ChildItem -Path $Papka | Where-Object { ".ps1", ".psm1" -contains $_.Extension })
foreach ($f in $kodlar) {
    Check "Sintaksis: $($f.Name)" {
        $err = $null
        $null = [System.Management.Automation.PSParser]::Tokenize([System.IO.File]::ReadAllText($f.FullName), [ref]$err)
        @($err | Where-Object { $_ }).Count -eq 0
    }
}
Check "PowerShell 2.0 da yo'q konstruksiyalar ishlatilmagan (statik qidiruv)" {
    $naqsh = '\s-in\s|\s-notin\s|-shl\b|-shr\b|\[ordered\]|::new\(|\[pscustomobject\]|Get-CimInstance|Get-Content[^\r\n]*-Raw|\$PSItem|\$PSScriptRoot|\$PSCommandPath|IsNullOrWhiteSpace|\[System\.Management\.Automation\.PSTypeName\]|ConvertTo-Json|ConvertFrom-Json|DisableNameChecking'
    $topildi = @($kodlar | Where-Object { $_.Name -ne "tekshiruv.ps1" } | Where-Object { [System.IO.File]::ReadAllText($_.FullName) -match $naqsh })
    foreach ($x in $topildi) { Yoz "   $($x.Name): $($matches[0])" }
    $topildi.Count -eq 0
}

Guruh "Modullar va C#"
try {
    . (Join-Path $Papka "yukla.ps1")
    $hamma = @("xavfsizlik", "cpu", "diagnostika", "iso", "ilova", "platforma")
    Import-Yv6Modullar $Papka $hamma
} catch { Check "Modullarni yuklash ($($_.Exception.Message))" { $false }; [System.IO.File]::WriteAllLines($Natija, [string[]]$script:log.ToArray([string])); exit 1 }
Check "Modullar takror yuklanadi" { Import-Yv6Modullar $Papka $hamma; [bool](Get-Command Start-Yangilash) }
Check "native.cs kompilyatsiyasi va takror chaqiruv" { (Initialize-Native) -and (Initialize-Native) }
Check "cpuid.cs kompilyatsiyasi" { Initialize-Cpuid }
WinCheck "kernel32: SSE2 va firmware kodi" { [YangilashV6.Native]::IsProcessorFeaturePresent(10) -and [YangilashV6.Native]::FirmwareKodi() -ne 0 }
WinCheck "CPUID haqiqiy bajarilishi (SSE2 belgisi)" { $r = [YangilashV6.Cpuid]::Ol(1); ($r[3] -band 0x4000000) -ne 0 }

function Fake($o) {
    $b = New-BoshTizim
    $v = @{ Nomi = "soxta"; Major = 10; Build = 19045; OsBit = 64; CpuArch = "x64"; Cpu64 = $true
        CpuNomi = "Intel(R) Core(TM) i5-8250U CPU @ 1.60GHz"; Yadro = 4; MHz = 1800; RamGB = 8; RamAniq = $true
        DiskBayt = 256000000000; DiskTur = "SSD"; BolimGB = 237; BoshGB = 100
        TpmBor = "HA"; TpmVersiya = "2.0"; Tpm20 = "HA"; TpmYoqilgan = "HA"; TpmReady = "HA"
        Uefi = "UEFI"; SbQollab = "HA"; SbYoqilgan = "HA"; Nx = $true; Sse2 = $true; Pae = $true
        Sse42 = "HA"; Popcnt = "HA"; Cx16 = "HA"; Lahf = "HA"; PrefetchW = "HA"
        QurilmaXato = @(); Admin = $true; Tahrir = "Professional"; Til = "en-US"; Litsenziya = "FAOLLASHTIRILGAN"
        Xizmatlar = @(); QaytaYuklash = $false }
    foreach ($k in @($o.Keys)) { $v[$k] = $o[$k] }
    foreach ($k in @($v.Keys)) { $b.$k = $v[$k] }
    return $b
}
function Mos($o) { Get-Moslik (Fake $o) }

Guruh "Windows versiyalari va rasmiy yo'l"
Check "Windows 10 -> Windows 11" { $m = Mos @{}; $m.Maqsad -eq "Windows11" -and $m.Natija -eq "MOS" }
Check "Windows 7 SP1 -> Windows 10, baho W10 talablari bo'yicha" { $m = Mos @{ Major = 6; Minor = 1; Build = 7601 }; $m.Maqsad -eq "Windows10" -and $m.MaqsadNatija -eq "MOS" }
Check "Windows 8, 8.1, 11, Server, noma'lum: maqsad yo'q" {
    $null -eq (Mos @{ Major = 6; Minor = 2; Build = 9200 }).Maqsad -and $null -eq (Mos @{ Major = 6; Minor = 3; Build = 9600 }).Maqsad -and
    $null -eq (Mos @{ Build = 26100 }).Maqsad -and $null -eq (Mos @{ Server = $true }).Maqsad -and (Mos @{ Major = 0 }).Natija -eq "ANIQLANMADI"
}
Check "32-bit va eski build rad etiladi" { $null -eq (Mos @{ OsBit = 32 }).Maqsad -and $null -eq (Mos @{ Build = 18363 }).Maqsad }

Guruh "[S4-S5] TPM"
function T($sorov, $wmi, $gt) { Get-TpmHolat $sorov $wmi $gt 10 }
$w20 = New-Object PSObject -Property @{ SpecVersion = "2.0, 0, 1.38"; IsEnabled_InitialValue = $true }
Check "So'rov xatosi 'TPM yo'q' deb hisoblanmaydi" { (T $false $null $null).Bor -eq "UNKNOWN" }
Check "Muvaffaqiyatli bo'sh so'rov -> yo'q; Windows 7 da UNKNOWN" { (T $true $null $null).Bor -eq "YOQ" -and (Get-TpmHolat $true $null $null 6).Bor -eq "UNKNOWN" }
Check "Versiya, 2.0, Enabled, Ready alohida" { $r = T $true $w20 (New-Object PSObject -Property @{ TpmPresent = $true; TpmReady = $false }); $r.Versiya -eq "2.0" -and $r.Tpm20 -eq "HA" -and $r.Yoqilgan -eq "HA" -and $r.Ready -eq "YOQ" }
Check "[S4] TPM mavjud emas -> QISMAN MOS" { (Mos @{ TpmBor = "YOQ"; Tpm20 = "UNKNOWN"; TpmYoqilgan = "UNKNOWN" }).Natija -eq "QISMAN MOS" }
Check "[S5] TPM UNKNOWN -> ANIQLANMADI" { (Mos @{ TpmBor = "UNKNOWN"; Tpm20 = "UNKNOWN"; TpmYoqilgan = "UNKNOWN" }).Natija -eq "ANIQLANMADI" }
Check "TPM 1.2 -> MOS EMAS" { (Mos @{ Tpm20 = "YOQ"; TpmVersiya = "1.2" }).Natija -eq "MOS EMAS" }

Guruh "[S6-S7] Secure Boot"
function SB($u, $b, $r, $c) { $x = Get-SecureBootHolat $u $b $r $c; "$($x.Qollab)/$($x.Yoqilgan)" }
Yoz ("  UEFI: 1=" + (SB "UEFI" 1 $null $null) + " 0=" + (SB "UEFI" 0 $null $null) + " -203=" + (SB "UEFI" -203 $null $null) + " -1314=" + (SB "UEFI" -1314 $null $null)) "Gray"
Check "UEFI: yoqilgan / o'chiq / qo'llamaydi / noma'lum" { (SB "UEFI" 1 $null $null) -eq "HA/HA" -and (SB "UEFI" 0 $null $null) -eq "HA/YOQ" -and (SB "UEFI" -203 $null $null) -eq "YOQ/YOQ" -and (SB "UEFI" -1314 $null $null) -eq "UNKNOWN/UNKNOWN" }
Check "Cmdlet va reyestr manbalari" { (SB "UEFI" $null $null 0) -eq "HA/YOQ" -and (SB "UEFI" $null 1 $null) -eq "HA/HA" -and (SB "UEFI" $null 0 $null) -eq "UNKNOWN/YOQ" }
Check "Legacy BIOS va noma'lum firmware" { (SB "BIOS" $null $null $null) -eq "UNKNOWN/YOQ" -and (SB "UNKNOWN" $null 0 $null) -eq "UNKNOWN/UNKNOWN" }
Check "[S6] Secure Boot o'chiq, imkoniyat bor -> MOS" { (Mos @{ SbYoqilgan = "YOQ" }).Natija -eq "MOS" }
Check "[S7] Secure Boot UNKNOWN -> ANIQLANMADI" { (Mos @{ SbQollab = "UNKNOWN"; SbYoqilgan = "UNKNOWN" }).Natija -eq "ANIQLANMADI" }

Guruh "[S8-S9] CPU (rasmiy sahifalardagi qoidalar)"
function C($n, $k) { $r = Get-CpuRoyxat $n; if ($r -ne $k) { Yoz "   $n => $r (kutilgan $k)" }; $r -eq $k }
$jadval = @(
    @("Intel(R) Core(TM) i5-8250U CPU @ 1.60GHz", "HA"), @("11th Gen Intel(R) Core(TM) i7-1165G7 @ 2.80GHz", "HA"), @("Intel(R) Core(TM) i7-1065G7 CPU", "HA"),
    @("13th Gen Intel(R) Core(TM) i9-13900K", "HA"), @("Intel(R) Core(TM) i7-7800X CPU", "HA"), @("Intel(R) Core(TM) 5 120U", "HA"),
    @("Intel(R) Celeron(R) N4020 CPU @ 1.10GHz", "HA"), @("Intel(R) Pentium(R) Gold G5400 CPU", "HA"), @("Intel(R) Xeon(R) Gold 6230 CPU", "HA"),
    @("Intel(R) Core(TM) i7-7700 CPU", "YOQ"), @("Intel(R) Core(TM) i5-4460 CPU", "YOQ"), @("Intel(R) Core(TM) i3 CPU M 380", "YOQ"),
    @("Intel(R) Core(TM)2 Duo CPU E8400", "YOQ"), @("Intel(R) Celeron(R) CPU N3350", "YOQ"), @("Intel(R) Xeon(R) CPU E5-2670", "YOQ"),
    @("AMD Ryzen 5 3600 6-Core Processor", "HA"), @("AMD Ryzen 7 5800X3D 8-Core Processor", "HA"), @("AMD Ryzen 7 1700 Eight-Core Processor", "YOQ"),
    @("AMD Ryzen 5 2500U with Radeon Vega", "YOQ"), @("AMD FX(tm)-6300 Six-Core Processor", "YOQ"),
    @("Intel(R) Core(TM) i7-7820HQ CPU", "?"), @("Intel(R) Core(TM) Ultra 7 155H", "?"), @("AMD Ryzen 7 9800X3D 8-Core Processor", "?"),
    @("QEMU Virtual CPU version 2.5+", "?"), @("", "?"))
Check "CPU jadvali ($($jadval.Count) model)" { $ok = $true; foreach ($j in $jadval) { if (-not (C $j[0] $j[1])) { $ok = $false } }; $ok }
Check "[S8] Qo'llab-quvvatlanmaydigan CPU -> MOS EMAS" { (Mos @{ CpuNomi = "Intel(R) Core(TM) i5-4460 CPU" }).Natija -eq "MOS EMAS" }
Check "[S9] Noma'lum CPU -> ANIQLANMADI, maqsad bo'lsa ham to'siq bor" { $m = Mos @{ CpuNomi = "Nomalum CPU" }; $m.Natija -eq "ANIQLANMADI" -and @($m.Toskinlar).Count -gt 0 }
Check "POPCNT yo'q -> MOS EMAS; noma'lum -> ANIQLANMADI" { (Mos @{ Popcnt = "YOQ" }).Natija -eq "MOS EMAS" -and (Mos @{ Popcnt = "?" }).Natija -eq "ANIQLANMADI" }
Check "CPUID registrlarini talqin qilish" { $a = ConvertFrom-Cpuid @(0, 0, 0x902000, 0) @(0, 0, 0x101, 0); $b = ConvertFrom-Cpuid $null $null; $a.Sse42 -eq "HA" -and $a.Popcnt -eq "HA" -and $a.Cx16 -eq "HA" -and $a.Lahf -eq "HA" -and $b.Popcnt -eq "?" }

Guruh "RAM, disk, xizmatlar"
Check "Chegaralar" { (Get-RamHolat 3.8 4 $false) -eq "?" -and (Get-RamHolat 3 4 $true) -eq "YOQ" -and (Get-DiskHolat 32000000000 63000000000 60000000000) -eq "YOQ" }
Check "Joy kam / qayta yuklash / xizmat o'chiq -> QISMAN" { (Mos @{ BoshGB = 5 }).Natija -eq "QISMAN MOS" -and (Mos @{ QaytaYuklash = $true }).Natija -eq "QISMAN MOS" -and (Mos @{ Xizmatlar = @(New-Object PSObject -Property @{ Nom = "CryptSvc"; Rejim = "Disabled"; Holat = "Stopped" }) }).Natija -eq "QISMAN MOS" }
Check "Hisobot yaratiladi" { @(Get-Hisobot (Fake @{}) (Mos @{})).Count -gt 25 }

$t = Join-Path ([System.IO.Path]::GetTempPath()) ("yv6_" + [guid]::NewGuid().ToString("N"))
$null = New-Item -ItemType Directory -Path $t
function Yol { $p = $t; foreach ($a in $args) { $p = [System.IO.Path]::Combine($p, $a) }; return $p }
function Fayl($yol, $matn) { $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($yol)); [System.IO.File]::WriteAllText($yol, $matn) }
function New-SoxtaWim($yol, $arch, $build, $tahrir, $til) {
    $xml = "<WIM><IMAGE INDEX=`"1`"><NAME>sinov</NAME><WINDOWS><ARCH>$arch</ARCH><EDITIONID>$tahrir</EDITIONID><INSTALLATIONTYPE>Client</INSTALLATIONTYPE><LANGUAGES><LANGUAGE>$til</LANGUAGE></LANGUAGES><VERSION><MAJOR>10</MAJOR><BUILD>$build</BUILD></VERSION></WINDOWS></IMAGE></WIM>"
    $x = [System.Text.Encoding]::Unicode.GetPreamble() + [System.Text.Encoding]::Unicode.GetBytes($xml)
    $h = New-Object byte[] 208
    [System.Text.Encoding]::ASCII.GetBytes("MSWIM").CopyTo($h, 0)
    [BitConverter]::GetBytes([uint16]1).CopyTo($h, 42); [BitConverter]::GetBytes([int]1).CopyTo($h, 44)
    [BitConverter]::GetBytes([long]$x.Length).CopyTo($h, 72); $h[79] = 2; [BitConverter]::GetBytes([long]208).CopyTo($h, 80)
    $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($yol))
    [System.IO.File]::WriteAllBytes($yol, [byte[]]($h + $x))
}
function New-Media($nom, $arch, $build, $tahrir, $til) {
    Fayl (Yol $nom "setup.exe") "soxta"; New-SoxtaWim (Yol $nom "sources" "boot.wim") $arch $build "WindowsPE" $til
    New-SoxtaWim (Yol $nom "sources" "install.wim") $arch $build $tahrir $til
    return (Yol $nom)
}

Guruh "[S1-S3] ISO va SHA-256"
$yaxshi = New-Media "m11" 9 22631 "Professional" "en-US"
function Sina($media, $o) { @(Test-MediaMoslik (Get-MediaMalumot $media) (Fake $o) "Windows11") -join ";" }
Check "Mos media qabul qilinadi" { (Sina $yaxshi @{}) -eq "" }
Check "[S1] Noto'g'ri ISO: arxitektura, til, nashr, Windows 10" { (Sina (New-Media "arm" 12 22631 "Professional" "en-US") @{}) -like "Arxitektura*" -and (Sina $yaxshi @{ Til = "ru-RU" }) -like "Til*" -and (Sina $yaxshi @{ Tahrir = "Core" }) -like "Nashr*" -and (Sina (New-Media "m10" 9 19041 "Professional" "en-US") @{}) -like "ISO Windows11 emas*" }
Check "[S2] Buzilgan ISO: kesilgan WIM, WIM emas, fayllar yo'q" {
    $m = New-Media "kes" 9 22631 "Professional" "en-US"; $f = Yol "kes" "sources" "install.wim"; $b = [System.IO.File]::ReadAllBytes($f); [System.IO.File]::WriteAllBytes($f, [byte[]]$b[0..250])
    $n = New-Media "yolg" 9 22631 "Professional" "en-US"; Fayl (Yol "yolg" "sources" "install.wim") ("x" * 500)
    @((Get-MediaMalumot $m).Xatolar).Count -gt 0 -and @((Get-MediaMalumot $n).Xatolar).Count -gt 0 -and @((Get-MediaMalumot $t).Xatolar).Count -ge 2
}
Fayl (Yol "abc") "abc"
Check "Ma'lum SHA-256" { (Get-Sha256 (Yol "abc")) -eq "BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD" }
Check "[S3] Noto'g'ri SHA-256 / format / fayl yo'q" { (Test-Xesh (Yol "abc") "123") -and (Test-Xesh (Yol "abc") ("0" * 64)) -and (Test-Xesh (Yol "yoq") ("0" * 64)) }

Guruh "Jismoniy disk qoidasi"
$raqam = { param($h) if ($h -eq "C:" -or $h -eq "D:") { 0 } elseif ($h -eq "E:") { 1 } elseif ($h -eq "V:") { 2 } }
function Disk($d) { Get-DiskXatosi -Disk $d -Manbalar @("C:\a") -TizimHarf "C:" -Raqamlar $raqam -Virtual { param($n) $n -eq 2 } }
Check "Faqat boshqa jismoniy, virtual bo'lmagan disk" { (Disk "E:\") -eq "" -and (Disk "D:\") -and (Disk "V:\") -and (Disk "Z:\") -and (Disk "E:\papka") }

Guruh "[S10-S11] BitLocker"
function D1($p, $c, $id) { New-Object PSObject -Property @{ Disk = "C:"; Himoya = $p; Shifr = $c; KalitIdlar = @($id) } }
function BL($holat, $d) { New-Object PSObject -Property @{ Holat = $holat; Disklar = @($d) } }
Check "Xulosa: o'chiq, yoqilgan, to'xtatilgan, noma'lum" {
    (Get-BitLockerXulosa (BL "OK" (D1 0 0 $null))) -eq "O'CHIQ" -and (Get-BitLockerXulosa (BL "OK" (D1 1 1 "x"))) -eq "YOQILGAN" -and (Get-BitLockerXulosa (BL "OK" (D1 0 1 "x"))) -eq "YOQILGAN" -and
    (Get-BitLockerXulosa (BL "OK" (D1 2 1 "x"))) -eq "UNKNOWN" -and (Get-BitLockerXulosa (BL "OK" (D1 $null 0 "x"))) -eq "UNKNOWN" -and (Get-BitLockerXulosa (BL "UNKNOWN" @())) -eq "UNKNOWN" -and (Get-BitLockerXulosa (BL "OK" @((D1 0 0 $null), (D1 $null $null $null)))) -eq "UNKNOWN"
}

Guruh "[S12-S15] Zaxira"
$src = Yol "manba"
Fayl (Yol "manba" "a.txt") "salom"; Fayl (Yol "manba" "ichki papka" "b [1].txt") "dunyo"; Fayl (Yol "manba" ".yashirin") "h"
$z = Yol "zaxira"
Check "[S14] Joy yetmasa hech narsa yaratilmaydi" { $x = New-Zaxira -Manbalar $src -Manzil (Yol "z0") -BoshJoy 1; -not $x.Ok -and -not (Test-Path (Yol "z0")) -and -not (Test-Path (Yol "z0.qisman")) }
Check "Manba yo'q / nisbiy / manba ichida" { -not (New-Zaxira -Manbalar (Yol "yoq") -Manzil (Yol "z1")).Ok -and -not (New-Zaxira -Manbalar "manba" -Manzil (Yol "z2")).Ok -and -not (New-Zaxira -Manbalar $src -Manzil (Yol "manba" "z")).Ok }
Check "Zaxira, har bir fayl jurnalda" { $x = New-Zaxira -Manbalar @($src, (Yol "manba" "ichki papka")) -Manzil $z -Jurnal (Yol "zj.txt"); $x.Ok -and $x.Soni -eq 3 -and @([System.IO.File]::ReadAllLines((Yol "zj.txt")) | Where-Object { $_ -match "OK`t" }).Count -eq 3 -and -not (Test-Path (Yol "zaxira.qisman")) }
Check "Qayta tekshirish va farq yo'q" { $v = Test-Zaxira $z; $v.Ok -and @(Get-ZaxiraFarqi $v).Count -eq 0 }
Check "Mavjud zaxira ustiga yozilmaydi" { -not (New-Zaxira -Manbalar $src -Manzil $z).Ok }
Check "[S15] To'xtatilgan zaxira tayyor deb belgilanmaydi" {
    $script:k = 0; $x = New-Zaxira -Manbalar $src -Manzil (Yol "zb") -Bekor { $script:k++; $script:k -gt 1 }
    -not $x.Ok -and -not (Test-Path (Yol "zb")) -and (Test-Path (Yol "zb.qisman" "TUGALLANMAGAN.txt")) -and -not (Test-Zaxira (Yol "zb.qisman")).Ok
}
Check "Nusxalash paytida o'zgargan fayl aniqlanadi (zaxira yaroqsiz)" {
    Fayl (Yol "m2" "1.txt") "1"; Fayl (Yol "m2" "2.txt") "2"
    $x = New-Zaxira -Manbalar (Yol "m2") -Manzil (Yol "z3") -Bekor { if (Test-Path (Yol "m2" "2.txt")) { try { [System.IO.File]::Delete((Yol "m2" "2.txt")) } catch { } }; $false }
    -not $x.Ok -and -not (Test-Path (Yol "z3")) -and (Test-Path (Yol "z3.qisman"))
}
Check "[S12] Zaxirada fayl yetishmaydi" { $null = New-Zaxira -Manbalar $src -Manzil (Yol "z4"); Move-Item -LiteralPath (Yol "z4" "fayllar" "0_manba" "a.txt") -Destination (Yol "olib_qoyildi"); -not (Test-Zaxira (Yol "z4")).Ok }
Check "[S13] Zaxira fayli o'zgargan" { $null = New-Zaxira -Manbalar $src -Manzil (Yol "z5"); Fayl (Yol "z5" "fayllar" "0_manba" "a.txt") "boshq"; -not (Test-Zaxira (Yol "z5")).Ok }
Check "Manba o'zgarishi: hajm va vaqt bir xil bo'lsa ham SHA-256 ushlaydi" {
    $f = Yol "manba" "a.txt"; $vaqt = (Get-Item $f).LastWriteTimeUtc; [System.IO.File]::WriteAllText($f, "salum"); [System.IO.File]::SetLastWriteTimeUtc($f, $vaqt)
    "$(Get-ZaxiraFarqi (Test-Zaxira $z))" -match "O'zgargan"
}
Check "Xavfli yo'lli manifest rad etiladi" { $null = New-Zaxira -Manbalar $src -Manzil (Yol "zx"); $f = Yol "zx" "manifest.tsv"; [System.IO.File]::WriteAllText($f, ([System.IO.File]::ReadAllText($f) -replace "`ta\.txt`t", "`t../../a.txt`t")); -not (Test-Zaxira (Yol "zx")).Ok }

Guruh "[S16] Tiklash"
Check "To'liq tiklash va alohida hisobot" { (Restore-Zaxira $z (Yol "tik") -Hisobot (Yol "tik.hisobot")) -eq "" -and [System.IO.File]::ReadAllText((Yol "tik" "0_manba" "ichki papka" "b [1].txt")) -eq "dunyo" -and [System.IO.File]::ReadAllText((Yol "tik.hisobot")) -match "TO'LIQ TIKLANDI" }
Check "Mavjud papka / zaxira ichiga tiklanmaydi" { (Restore-Zaxira $z (Yol "tik")) -and (Restore-Zaxira $z (Yol "zaxira" "ich")) }
Check "Joy yetmasa boshlanmaydi" { (Restore-Zaxira $z (Yol "t2") -BoshJoy 1) -and -not (Test-Path (Yol "t2")) -and -not (Test-Path (Yol "t2.qisman")) }
Check "To'xtatilgan tiklash tayyor deb belgilanmaydi" { (Restore-Zaxira $z (Yol "t3") -Bekor { $true }) -and -not (Test-Path (Yol "t3")) -and (Test-Path (Yol "t3.qisman" "TUGALLANMAGAN.txt")) }
Check "[S16] Tiklash o'rtasida xato: aniq hisobot, natija yo'q" {
    $null = New-Zaxira -Manbalar $src -Manzil (Yol "z6")
    $x = Restore-Zaxira (Yol "z6") (Yol "t4") -Hisobot (Yol "t4.hisobot") -Bekor { [System.IO.File]::WriteAllText((Yol "z6" "fayllar" "0_manba" "a.txt"), "buzildi"); $false }
    $x -match "tiklanmadi" -and -not (Test-Path (Yol "t4")) -and [System.IO.File]::ReadAllText((Yol "t4.hisobot")) -match "XATO.*a\.txt"
}

Guruh "Butun oqim (soxta muhit; haqiqiy Setup EMAS)"
$oqimSrc = Yol "oqim_manba"; Fayl (Yol "oqim_manba" "hujjat.txt") "muhim"
Fayl (Yol "w.iso") "soxta iso"; $isoXesh = Get-Sha256 (Yol "w.iso")
$maxfiyId = "{ABCDEF12-3456-7890-ABCD-EF1234567890}"
$script:n = 0
function Oqim($sozlama) {
    $script:n++
    $data = Yol "data$($script:n)"; $disk = Yol "disk$($script:n)"
    $null = [System.IO.Directory]::CreateDirectory($data); $null = [System.IO.Directory]::CreateDirectory($disk)
    $script:S = @{ Javob = @{ "^Davom etamizmi" = "ha"; "ISO faylining" = (Yol "w.iso"); "SHA-256" = $isoXesh; "Tanlang" = "1"; "Yana papka" = ""; "muhim fayllaringiz" = "ha"
            "Tashqi disk" = $disk; "zaxira oynasi" = "yoq"; "EULA" = "ha"; "Moslik tekshiruvi" = "ha"; "ORNAT" = "ORNAT"; "kiritdingizmi" = "yoq"; "baribir zaxira" = "yoq"; "QO'LDA" = "yoq"; "Oldingi urinish" = "yoq"; "Identifier" = "ABCDEF12" }
        Tizim = (Fake @{}); Kod = "C1900210"; Ornat = @(); Skan = @(); Uzildi = 0; Disk = ""; SkanPaytida = $null; OrnatXato = $false; Imzo = $null; Batareya = $false
        BL = (BL "OK" (D1 0 0 $null)); Boshqa = ""; OrnatPaytida = $null; Nazorat = ""; Matn = New-Object System.Collections.ArrayList; Data = $data }
    if ($sozlama) { & $sozlama }
    $M = @{ DataDir = $data; DasturPapka = $Papka }
    $M.Yoz = { param($x, $r) [void]$script:S.Matn.Add("$x") }
    $M.Sora = { param($s) if ($s -cmatch 'ORNAT' -and $script:S.OrnatPaytida) { & $script:S.OrnatPaytida }; foreach ($k in @($script:S.Javob.Keys)) { if ($s -match $k) { return $script:S.Javob[$k] } }; throw "kutilmagan savol: $s" }
    $M.Tizim = { $script:S.Tizim }
    $M.Papkalar = { $oqimSrc }
    $M.Bekor = { $false }
    $M.DiskTekshir = { param($d, $x) $script:S.Disk }
    $M.Ulash = { param($iso) if ($script:S.Media) { return $script:S.Media }; New-Object PSObject -Property @{ Papka = $yaxshi; Ulandi = $true; Xato = "" } }
    $M.Uzish = { param($iso) $script:S.Uzildi++ }
    $M.Imzo = { param($p) $script:S.Imzo }
    $M.TizimObrazi = { }
    $M.BitLocker = { $script:S.BL }
    $M.Batareya = { $script:S.Batareya }
    $M.Skan = { param($setup, $a) $script:S.Skan += $a; if ($script:S.SkanPaytida) { & $script:S.SkanPaytida }; $script:S.Kod }
    $M.Ornat = { param($setup, $a) if ($script:S.OrnatXato) { throw "setup ochilmadi" }; $script:S.Ornat += $a }
    $M.Nazorat = { $script:S.Nazorat }
    if ($script:S.Boshqa) { $M.BoshqaFoydalanuvchi = { $script:S.Boshqa } }
    $M.Yuklash = { [long]$script:S.Yuklash }
    $M.SetupIshlayapti = { $false }
    $script:S.Chiqish = Start-Yangilash $M
}
function Matn { @($script:S.Matn) -join "`n" }
function Toxtadi($naqsh) { $script:S.Chiqish -eq 1 -and @($script:S.Ornat).Count -eq 0 -and (Matn) -match $naqsh }
function Holati { Get-Holat (Join-Path $script:S.Data "holat.txt") }

Check "Muvaffaqiyatli oqim (Setup soxta)" { Oqim; if ($script:S.Chiqish -ne 0) { Yoz (Matn) }
    $script:S.Chiqish -eq 0 -and @($script:S.Ornat)[0] -eq "/auto upgrade /eula accept" -and @($script:S.Skan)[0] -match "scanonly" -and (Holati)["bosqich"] -eq "ornatish" -and (Holati)["runonce"] -eq "ha" }
Check "Mos emas / UNKNOWN PC: ISO so'ralmaydi" { Oqim { $script:S.Tizim = Fake @{ CpuNomi = "Nomalum" } }; (Toxtadi "taklif qilinmaydi") -and @($script:S.Skan).Count -eq 0 }
Check "Mos emas Windows 7: o'rnatilmaydi, lekin zaxira olinadi" { Oqim { $script:S.Tizim = Fake @{ Major = 6; Minor = 1; Build = 7601; RamGB = 0.5 }; $script:S.Javob["baribir zaxira"] = "ha" }; (Toxtadi "taklif qilinmaydi") -and (Matn) -match "Zaxira to'liq va tekshirilgan" }
Check "[S1] Oqimda noto'g'ri ISO: ISO uziladi" { Oqim { $script:S.Tizim = Fake @{ Til = "ru-RU" } }; (Toxtadi "Til mos emas") -and $script:S.Uzildi -eq 1 }
Check "Oqimda noto'g'ri SHA-256 va imzo" { Oqim { $script:S.Javob["SHA-256"] = "0" * 64 }; $a = Toxtadi "SHA-256 mos emas"; Oqim { $script:S.Imzo = "imzo yaroqsiz" }; $a -and (Toxtadi "imzo yaroqsiz") }
Check "Zaxirasiz o'rnatilmaydi" { Oqim { $script:S.Javob["Tanlang"] = "0" }; Toxtadi "Zaxirasiz" }
Check "[S10] BitLocker yoqilgan: to'g'ri Identifier bilan davom etadi, ID jurnalga yozilmaydi" {
    Oqim { $script:S.BL = BL "OK" (D1 1 1 $maxfiyId) }
    $j = [System.IO.File]::ReadAllText((Join-Path $script:S.Data "jurnal.txt"))
    $script:S.Chiqish -eq 0 -and $j -notmatch "ABCDEF12" -and (Matn) -notmatch "ABCDEF12"
}
Check "[S10] Noto'g'ri Identifier yoki kalit himoyachisi yo'q" { Oqim { $script:S.BL = BL "OK" (D1 1 1 $maxfiyId); $script:S.Javob["Identifier"] = "00000000" }; $a = Toxtadi "Identifier mos emas"; Oqim { $script:S.BL = BL "OK" (D1 1 1 $null) }; $a -and (Toxtadi "himoyachisi yo'q") }
Check "[S11] BitLocker UNKNOWN -> boshlanmaydi" { Oqim { $script:S.BL = BL "UNKNOWN" @() }; (Toxtadi "BitLocker holati UNKNOWN") -and @($script:S.Skan).Count -eq 0 }
Check "[S11] Scan paytida BitLocker noma'lum bo'lib qolsa to'xtaydi" { Oqim { $script:S.SkanPaytida = { $script:S.BL = BL "UNKNOWN" @() } }; Toxtadi "tayyor emas" }
Check "[S14] Scan paytida joy tugasa to'xtaydi" { Oqim { $script:S.SkanPaytida = { $script:S.Tizim = Fake @{ BoshGB = 3 } } }; Toxtadi "tayyor emas" }
Check "Scan paytida manba o'zgarsa to'xtaydi" { Oqim { $script:S.SkanPaytida = { Fayl (Yol "oqim_manba" "keyin$($script:n).txt") "x" } }; Toxtadi "Zaxira dolzarb" }
Check "[S17] Compatibility Scan xatolari" { $ok = $true; foreach ($kod in "C1900204", "C1900208", "C190020E", "UNKNOWN", "00000000") { Oqim { $script:S.Kod = $kod }; if (-not (Toxtadi "Compatibility Scan o'tmadi: 0x$kod")) { $ok = $false } }; $ok }
Check "ORNAT yozilmasa hech narsa bo'lmaydi" { Oqim { $script:S.Javob["ORNAT"] = "ornat" }; (Toxtadi "Tasdiqlanmadi") -and -not (Holati) }
Check "Setup ochilmasa holat 'xato'" { Oqim { $script:S.OrnatXato = $true }; (Toxtadi "KUTILMAGAN XATO") -and (Holati)["bosqich"] -eq "xato" }
Check "[S18] RunOnce xatosi: jurnalda, tasdiqsiz o'rnatilmaydi" { Oqim { $script:S.Nazorat = "reyestr yozilmadi" }; (Toxtadi "RunOnce o'rnatilmadi") -and [System.IO.File]::ReadAllText((Join-Path $script:S.Data "jurnal.txt")) -match "reyestr yozilmadi" }
Check "[S18] RunOnce ishlamagan: keyingi ishga tushirishda tugallanmagani aniqlanadi" {
    Oqim { Set-Holat (Join-Path $script:S.Data "holat.txt") @{ bosqich = "ornatish"; maqsad = "Windows11"; build = 19045; vaqt = 5 } }
    Toxtadi "TUGALLANMAGAN"
}

Guruh "[S18] RunOnce yozilishi va nazorat bahosi"
$script:reg = @{}
function global:New-ItemProperty { param($Path, $Name, $Value, $PropertyType, [switch]$Force) if ($global:yv6RegXato) { throw "ruxsat yo'q" }; $global:yv6Reg = New-Object PSObject; Add-Member -InputObject $global:yv6Reg -MemberType NoteProperty -Name $Name -Value $Value }
function global:Get-ItemProperty { param($Path) $global:yv6Reg }
$global:yv6RegXato = $false
Check "Nazorat fayllari nusxalanadi va RunOnce qayta o'qiladi" {
    $x = Register-Nazorat (Yol "dd") $Papka
    $cmd = "$($global:yv6Reg.'!YangilashV61')".Trim('"')
    if ($x) { Yoz "   $x" }
    $x -eq "" -and (Test-Path -LiteralPath $cmd) -and (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $cmd) "nazorat.ps1"))
}
Check "RunOnce yozish xatosi qaytariladi" { $global:yv6RegXato = $true; (Register-Nazorat (Yol "dd2") $Papka) -match "ruxsat" }
Remove-Item function:\New-ItemProperty; Remove-Item function:\Get-ItemProperty
Check "Holat baholari: faqat bittasi muvaffaqiyat" {
    $h = @{ bosqich = "ornatish"; maqsad = "Windows11"; build = "19045"; vaqt = "100"; tahrir = "Professional" }
    (Get-HolatBaho $h 26100 "Professional" 200 $false) -eq "MUVAFFAQIYAT" -and (Get-HolatBaho $h 26100 "Core" 200 $false) -eq "NASHR O'ZGARGAN" -and
    (Get-HolatBaho $h 19045 "Professional" 200 $false) -eq "TUGALLANMAGAN" -and (Get-HolatBaho $h 19045 "Professional" 50 $false) -eq "QAYTA YUKLANMAGAN" -and
    (Get-HolatBaho $h 26100 "Professional" 200 $true) -eq "JARAYONDA" -and (Get-HolatBaho $h 0 "" 0 $false) -eq "UNKNOWN" -and (Get-HolatBaho @{ bosqich = "xato" } 26100 "" 0 $false) -eq "SETUP BOSHLANMADI"
}
Check "Build yangi bo'lsa ham fayllar tekshirilmasa/farq bo'lsa kod 1" {
    Fayl (Yol "n_m" "f.txt") "1"; $null = New-Zaxira -Manbalar (Yol "n_m") -Manzil (Yol "n_z")
    $a = (Get-NazoratNatija "MUVAFFAQIYAT" (Yol "n_z")).Kod; $b = (Get-NazoratNatija "MUVAFFAQIYAT" (Yol "yoq_disk")).Kod; $c = (Get-NazoratNatija "TUGALLANMAGAN" (Yol "n_z")).Kod
    Move-Item -LiteralPath (Yol "n_m" "f.txt") -Destination (Yol "kochdi")
    $a -eq 0 -and $b -eq 1 -and $c -eq 1 -and (Get-NazoratNatija "MUVAFFAQIYAT" (Yol "n_z")).Kod -eq 1
}

Guruh "[S19-S20] Modul yuklanmasligi va papka ko'chirilishi (alohida PowerShell jarayonida)"
$psExe = (Get-Process -Id $PID).Path
function Nusxa($nom) { $d = Yol $nom; $null = [System.IO.Directory]::CreateDirectory($d); foreach ($f in @(Get-ChildItem -Path $Papka | Where-Object { ".ps1", ".psm1", ".cs" -contains $_.Extension })) { [System.IO.File]::Copy($f.FullName, (Join-Path $d $f.Name)) }; return $d }
function Ishga($skript, $kirish) { $o = $kirish | & $psExe -NoProfile -ExecutionPolicy Bypass -File $skript 2>&1; New-Object PSObject -Property @{ Kod = $LASTEXITCODE; Matn = (@($o) -join "`n") } }
Check "[S19] Modul yo'q -> aniq xato, kod 1" { $d = Nusxa "s19a"; Remove-Item -LiteralPath (Join-Path $d "iso.psm1"); $r = Ishga (Join-Path $d "yangilash.ps1") ""; $r.Kod -eq 1 -and $r.Matn -match "Modul fayli yo'q" }
Check "[S19] Buzilgan modul -> aniq xato, kod 1" { $d = Nusxa "s19b"; [System.IO.File]::WriteAllText((Join-Path $d "cpu.psm1"), "function {{{"); $r = Ishga (Join-Path $d "yangilash.ps1") ""; $r.Kod -eq 1 -and $r.Matn -match "cpu\.psm1" }
Check "[S20] Bo'shliqli yangi joyga ko'chirilgan dastur ishlaydi" { $d = Nusxa "ko'chirilgan papka (1)"; $r = Ishga (Join-Path $d "tiklash.ps1") @($z, (Yol "kochirilgan_tiklash")); if ($r.Kod -ne 0) { Yoz $r.Matn }; $r.Kod -eq 0 -and (Test-Path (Yol "kochirilgan_tiklash" "0_manba" "a.txt")) }

Guruh "V6.2: cpu.psm1"
Check "Xeon W-2400/3400, 4-5 avlod Scalable, Z1 Extreme" { (C "Intel(R) Xeon(R) w7-2495X" "HA") -and (C "Intel(R) Xeon(R) W-2495X CPU" "HA") -and (C "Intel(R) Xeon(R) Gold 6430" "HA") -and (C "INTEL(R) XEON(R) PLATINUM 8580" "HA") -and (C "AMD Ryzen Z1 Extreme" "HA") }
Check "Pentium 44xxU avtomatik rad etilmaydi; eski Pentium rad etiladi" { (C "Intel(R) Pentium(R) CPU 4415U @ 2.30GHz" "?") -and (C "Intel(R) Pentium(R) CPU 3558U @ 1.70GHz" "YOQ") -and (C "AMD Athlon 200GE with Radeon Vega Graphics" "YOQ") }

Guruh "V6.2: diagnostika.psm1"
Check "CPUID kengaytirilgan leaf chegarasi" { (Test-CpuidKengaytma @(-2147483640, 0, 0, 0)) -and -not (Test-CpuidKengaytma @(5, 0, 0, 0)) -and -not (Test-CpuidKengaytma $null) }
Check "64-bit CPU + 32-bit Windows: model tekshiriladi, o'rnatish yo'q" { $m = Mos @{ OsBit = 32; CpuArch = "x86" }; $null -eq $m.Maqsad -and @($m.W11 | Where-Object { $_.Nom -eq "Protsessor rasmiy ro'yxatda" })[0].Holat -eq "HA" }
Check "Diagnostika ogohlantirishlari hisobotga tushadi" { "$(@(Get-Hisobot (Fake @{ Ogohlar = @('sinov-ogoh') }) (Mos @{}) | ForEach-Object { $_.Matn }))" -match "sinov-ogoh" }

Guruh "V6.2: iso.psm1"
function New-Swm($yol, $qism, $soni, $guid) {
    $h = New-Object byte[] 208
    [System.Text.Encoding]::ASCII.GetBytes("MSWIM").CopyTo($h, 0); $h[24] = $guid
    [BitConverter]::GetBytes([uint16]$qism).CopyTo($h, 40); [BitConverter]::GetBytes([uint16]$soni).CopyTo($h, 42)
    $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($yol))
    [System.IO.File]::WriteAllBytes($yol, $h)
}
Check "SWM: to'liq to'plam qabul; yo'q qism, boshqa GUID, takror raqam rad" {
    $a = Yol "swm" "install.swm"; $b = Yol "swm" "install2.swm"; $c = Yol "swm" "boshqa.swm"; $d = Yol "swm" "takror.swm"
    New-Swm $a 1 2 7; New-Swm $b 2 2 7; New-Swm $c 2 2 9; New-Swm $d 1 2 7
    (Test-SwmQismlari @($a, $b) 2) -eq "" -and (Test-SwmQismlari @($a) 2) -and (Test-SwmQismlari @($a, $c) 2) -and (Test-SwmQismlari @($a, $d) 2)
}
Check "Pro Workstation / Pro Education nashrlari o'z nashriga mos" { (@(Get-MosTahrirlar "ProfessionalWorkstation") -contains "ProfessionalWorkstation") -and (@(Get-MosTahrirlar "ProfessionalEducation") -contains "ProfessionalEducation") -and @(Get-MosTahrirlar "EnterpriseS").Count -eq 0 }

Guruh "V6.2: xavfsizlik.psm1"
WinCheck "Disk ildizi slashsiz ham ildiz deb olinadi" { (Test-Ichida "$($env:SystemDrive)\a\b" $env:SystemDrive) }
Check "Tiklash mavjud hisobot faylini ustidan yozmaydi" { Fayl (Yol "eski.hisobot") "eski"; $null = Restore-Zaxira (Yol "z_yoq") (Yol "t9") -Hisobot (Yol "eski.hisobot"); [System.IO.File]::ReadAllText((Yol "eski.hisobot")) -eq "eski" }

Guruh "V6.2: ilova.psm1 (soxta muhit)"
Check "Boshqa hisobda UAC: tasdiqsiz zaxira boshlanmaydi" { Oqim { $script:S.Boshqa = "PC\ali" }; Toxtadi "papkalarini to'liq yo'l" }
Check "Boshqa hisob tasdiqlansa davom etadi" { Oqim { $script:S.Boshqa = "PC\ali"; $script:S.Javob["kiritdingizmi"] = "ha" }; $script:S.Chiqish -eq 0 }
Check "ORNAT paytida BitLocker UNKNOWN bo'lsa o'rnatilmaydi" { Oqim { $script:S.OrnatPaytida = { $script:S.BL = BL "UNKNOWN" @() } }; Toxtadi "endi UNKNOWN" }
Check "ORNAT paytida quvvat uzilsa o'rnatilmaydi" { Oqim { $script:S.OrnatPaytida = { $script:S.Batareya = $true } }; Toxtadi "Quvvat manbai" }

Guruh "V6.2: yukla.ps1 va BAT"
Check "[ ] belgili papka: aniq xato" { $x = ""; try { Import-Yv6Modullar (Yol "a[1]") @("cpu") } catch { $x = "$($_.Exception.Message)" }; $x -match "ko'chiring" }
Check "BAT fayllar: ASCII va CRLF" { $ok = $true; foreach ($f in @(Get-ChildItem -Path $Papka | Where-Object { $_.Extension -eq ".bat" })) { $m = [System.IO.File]::ReadAllText($f.FullName); if ($m -match '[^\x00-\x7F]' -or $m -match '(?<!\r)\n') { $ok = $false } }; $ok }

Guruh "Platforma"
function global:Get-AuthenticodeSignature { param($FilePath) @{ Status = $global:yv6Imzo; SignerCertificate = @{ Subject = "CN=x, O=Microsoft Corporation" } } }
Check "Imzo: yaroqli qabul, imzosiz rad" { $global:yv6Imzo = "Valid"; $a = @(Test-Imzo $yaxshi).Count; $global:yv6Imzo = "NotSigned"; $a -eq 0 -and @(Test-Imzo $yaxshi).Count -eq 1 }
Remove-Item function:\Get-AuthenticodeSignature
function global:Get-AuthenticodeSignature { param($FilePath) @{ Status = "Valid"; SignerCertificate = @{ Subject = 'CN="O=Microsoft Corporation", O=Boshqa' } } }
Check "Imzo: CN ichidagi soxta 'O=Microsoft' rad etiladi" { @(Test-Imzo $yaxshi).Count -eq 1 }
Remove-Item function:\Get-AuthenticodeSignature
WinCheck "Setup darhol xato kodi bilan yopilsa aniqlanadi" { $x = ""; try { Start-SetupOrnatish $env:ComSpec "/c exit 5" -Kutish 15 } catch { $x = "$($_.Exception.Message)" }; $x -match "0x00000005" }
WinCheck "Setup kod 0 bilan jarayonsiz yopilsa ham xato" { $x = ""; try { Start-SetupOrnatish $env:ComSpec "/c exit 0" -Kutish 15 } catch { $x = "$($_.Exception.Message)" }; $x -match "topilmadi" }
if ($Win -and -not (Get-Command Get-WmiObject -ErrorAction SilentlyContinue)) { $script:skip++; Yoz "[O'TKAZILDI: Get-WmiObject yo'q, Windows PowerShell kerak] Haqiqiy diagnostika" "Yellow" }
else { WinCheck "Haqiqiy diagnostika (faqat o'qish)" { $i = Get-Tizim; foreach ($q in @(Get-Hisobot $i (Get-Moslik $i))) { Yoz $q.Matn }; $i.Major -gt 0 -and $i.RamGB -gt 0 } }
WinCheck "Haqiqiy BitLocker so'rovi yiqilmaydi" { "OK", "UNKNOWN" -contains (Get-BitLockerHolati).Holat }
WinCheck "Foydalanuvchi papkalari" { @(Get-FoydalanuvchiPapkalari).Count -gt 0 }

Guruh "V7: haqiqiy diagnostika kodi, soxta WMI/reyestr (haqiqiy Windows EMAS)"
$eskiEnv = @($env:SystemDrive, $env:PROCESSOR_ARCHITECTURE, $env:PROCESSOR_ARCHITEW6432, $env:windir)
$env:SystemDrive = "C:"; $env:windir = $t
function global:Obj($h) { New-Object PSObject -Property $h }
function global:Get-WmiObject {
    param($Class, $Filter, $Namespace, $Query, $Authentication, $ErrorAction)
    $w = $global:yv7
    if ($w.Buzuq) { throw "WMI ishlamayapti" }
    if ($Class -eq "Win32_OperatingSystem") { return Obj @{ Version = $w.Ver; Caption = "soxta"; ProductType = 1; TotalVisibleMemorySize = 8300000; LastBootUpTime = "" } }
    if ($Class -eq "Win32_Processor") { return Obj @{ Name = "Intel(R) Core(TM) i5-8250U"; NumberOfCores = 4; MaxClockSpeed = 1800; Architecture = $w.Arch; DataWidth = 64 } }
    if ($Class -eq "Win32_Tpm") { if ($w.Tpm) { return Obj @{ SpecVersion = "$($w.Tpm), 0, 1.38"; IsEnabled_InitialValue = $true } }; return }
}
function global:Get-ItemProperty {
    param($Path, $ErrorAction)
    $w = $global:yv7
    if ($Path -like "*SecureBoot\State") { if ($null -eq $w.Sb) { throw "yo'q" }; return Obj @{ UEFISecureBootEnabled = $w.Sb } }
    if ($Path -like "*CurrentControlSet\Control") { return Obj @{ PEFirmwareType = $w.Fw } }
    throw "yo'q"
}
function global:Get-Tpm { throw "soxta" }
function global:Confirm-SecureBootUEFI { throw "soxta" }
$diag = Get-Module diagnostika
& $diag { function script:Test-Admin { $true }; function script:Initialize-Native { $false }; function script:Initialize-Cpuid { $false } }
function Diag($o) {
    $global:yv7 = @{ Ver = "10.0.19045"; Arch = 9; Tpm = "2.0"; Fw = 2; Sb = 1; Os = "AMD64"; Wow = $null; Buzuq = $false }
    foreach ($k in @($o.Keys)) { $global:yv7[$k] = $o[$k] }
    $env:PROCESSOR_ARCHITECTURE = $global:yv7.Os; $env:PROCESSOR_ARCHITEW6432 = $global:yv7.Wow
    Get-Tizim 3>$null
}
$versiyalar = @(
    @("6.1.7601", "Windows 7 SP1"), @("6.1.7600", "Windows 7 (SP1 o'rnatilmagan)"), @("6.2.9200", "Windows 8"),
    @("6.3.9600", "Windows 8.1"), @("10.0.19045", "Windows 10"), @("10.0.26100", "Windows 11"))
foreach ($v in $versiyalar) {
    Check "Aniqlash: $($v[0]) -> $($v[1])" { $i = Diag @{ Ver = $v[0] }; (Get-WindowsNomi $i) -eq $v[1] }
}
Check "Windows 8/8.1: maqsad yo'q, toza o'rnatish ogohlantirishi bor" {
    $ok = $true
    foreach ($v in "6.2.9200", "6.3.9600") { $m = Get-Moslik (Diag @{ Ver = $v }); if ($m.Maqsad -or "$($m.Toskinlar)" -notmatch "toza o'rnatish") { $ok = $false } }
    $ok
}
Check "32-bit OS / 64-bit OS / 32-bit jarayon (WOW64)" {
    (Diag @{ Os = "x86"; Arch = 0 }).OsBit -eq 32 -and (Diag @{}).OsBit -eq 64 -and (Diag @{ Os = "x86"; Wow = "AMD64" }).OsBit -eq 64
}
Check "UEFI va Legacy BIOS" { (Diag @{ Fw = 2 }).Uefi -eq "UEFI" -and (Diag @{ Fw = 1 }).Uefi -eq "BIOS" }
Check "Secure Boot yoqilgan / o'chiq / noma'lum" { (Diag @{ Sb = 1 }).SbYoqilgan -eq "HA" -and (Diag @{ Sb = 0 }).SbYoqilgan -eq "YOQ" -and (Diag @{ Sb = $null }).SbYoqilgan -eq "UNKNOWN" }
Check "TPM 2.0 bor / 1.2 / yo'q; Windows 7 da ko'rinmasa UNKNOWN" {
    (Diag @{}).Tpm20 -eq "HA" -and (Diag @{ Tpm = "1.2" }).Tpm20 -eq "YOQ" -and (Diag @{ Tpm = $null }).TpmBor -eq "YOQ" -and (Diag @{ Tpm = $null; Ver = "6.1.7601" }).TpmBor -eq "UNKNOWN"
}
Check "Protsessor arxitekturasi bo'sh bo'lsa x86 deb taxmin qilinmaydi" { (Diag @{ Arch = $null }).CpuArch -eq "?" }
Check "Disk ma'lumoti bo'sh bo'lsa bo'sh joy UNKNOWN (0 GB emas)" { (Diag @{}).BoshGB -eq -1 }
Check "WMI umuman ishlamasa natija ANIQLANMADI, maqsad yo'q" { $m = Get-Moslik (Diag @{ Buzuq = $true }); $m.Natija -eq "ANIQLANMADI" -and -not $m.Maqsad }

function global:New-Vol($p, $c) {
    $v = Obj @{ DriveLetter = "C:"; DeviceID = "x"; P = $p; C = $c }
    Add-Member -InputObject $v -MemberType ScriptMethod -Name GetProtectionStatus -Value { Obj @{ ReturnValue = 0; ProtectionStatus = $this.P } }
    Add-Member -InputObject $v -MemberType ScriptMethod -Name GetConversionStatus -Value { Obj @{ ReturnValue = 0; ConversionStatus = $this.C } }
    Add-Member -InputObject $v -MemberType ScriptMethod -Name GetKeyProtectors -Value { param($x) Obj @{ ReturnValue = 0; VolumeKeyProtectorID = @("{ID}") } }
    return $v
}
function global:Get-WmiObject { param($Class, $Filter, $Namespace, $Query, $Authentication, $ErrorAction)
    if ($Class -eq "Win32_DiskDrive") { if ($global:yv7Model -eq "xato") { throw "x" }; return Obj @{ Model = $global:yv7Model } }
    New-Vol $global:yv7P $global:yv7P }
Check "BitLocker yoqilgan va o'chirilgan (platforma kodi)" {
    $global:yv7P = 1; $a = Get-BitLockerXulosa (Get-BitLockerHolati); $global:yv7P = 0; $b = Get-BitLockerXulosa (Get-BitLockerHolati)
    $a -eq "YOQILGAN" -and $b -eq "O'CHIQ"
}
Check "Virtual disk / Storage Spaces / model o'qilmadi -> rad" {
    $global:yv7Model = "Samsung T7"; $a = Test-VirtualDisk 1; $r = @(foreach ($n in "Microsoft Virtual Disk", "Microsoft Storage Space Device", "", "xato") { $global:yv7Model = $n; Test-VirtualDisk 1 })
    -not $a -and @($r | Where-Object { -not $_ }).Count -eq 0
}
Remove-Item function:\Get-WmiObject, function:\Get-ItemProperty, function:\Get-Tpm, function:\Confirm-SecureBootUEFI, function:\Obj, function:\New-Vol
$env:SystemDrive = $eskiEnv[0]; $env:PROCESSOR_ARCHITECTURE = $eskiEnv[1]; $env:PROCESSOR_ARCHITEW6432 = $eskiEnv[2]; $env:windir = $eskiEnv[3]
Import-Yv6Modullar $Papka $hamma

Guruh "V7: regressiyalar"
Check "7-avlod Pentium 44xx avtomatik 'mos' emas; Pentium Silver N5000 mos" { (C "Intel(R) Pentium(R) Gold 4415Y CPU" "?") -and (C "Intel(R) Pentium(R) Silver N5000 CPU" "HA") }
Check "boot.wim buzilgan bo'lsa media rad etiladi" { $m = New-Media "bootx" 9 22631 "Professional" "en-US"; Fayl (Yol "bootx" "sources" "boot.wim") ("x" * 500); "$((Get-MediaMalumot $m).Xatolar)" -match "boot.wim buzilgan" }
Check "Manifestda '.. ' yo'li rad etiladi" { $null = New-Zaxira -Manbalar $src -Manzil (Yol "zz"); $f = Yol "zz" "manifest.tsv"; [System.IO.File]::WriteAllText($f, ([System.IO.File]::ReadAllText($f) -replace "`ta\.txt`t", "`t.. /a.txt`t")); "$((Test-Zaxira (Yol "zz")).Xatolar)" -match "Xavfli" }
Check "UNC va disk ildiziga tiklash rad etiladi" { (Restore-Zaxira $z "\\server\ulush\x") -match "UNC|to'liq" -and (Restore-Zaxira $z ([System.IO.Path]::GetPathRoot($t))) -match "ildizi" }
Check "Bo'sh holat fayli 'oldingi urinish' hisoblanmaydi" { Fayl (Yol "bosh_holat.txt") ""; $null -eq (Get-Holat (Yol "bosh_holat.txt")) }
Check "Tasdiqdan keyin BitLocker o'zgarsa (yangi kalit ID) o'rnatilmaydi" { Oqim { $script:S.BL = BL "OK" (D1 1 1 $maxfiyId); $script:S.OrnatPaytida = { $script:S.BL = BL "OK" (D1 1 1 "{99999999-0000}") } }; Toxtadi "tasdiqdan keyin" }
Check "ORNAT paytida BitLocker o'chirilsa ham to'xtaydi" { Oqim { $script:S.BL = BL "OK" (D1 1 1 $maxfiyId); $script:S.OrnatPaytida = { $script:S.BL = BL "OK" (D1 0 0 $null) } }; Toxtadi "tasdiqdan keyin" }
Check "ORNAT paytida joy tugasa to'xtaydi" { Oqim { $script:S.OrnatPaytida = { $script:S.Tizim = Fake @{ BoshGB = 2 } } }; Toxtadi "holati o'zgardi" }
Check "ORNAT paytida yangi fayl paydo bo'lsa to'xtaydi" { Oqim { $script:S.OrnatPaytida = { Fayl (Yol "oqim_manba" "ornat$($script:n).txt") "x" } }; Toxtadi "zaxiradan keyin" }

Guruh "V7: jarayonning o'rtada o'ldirilishi (alohida jarayon)"
$u = Yol ("Ish " + [string][char]0x0424 + [char]0x0430 + [char]0x0439 + [char]0x043B + " & (1) 'x'")
foreach ($raqam in 1..5) { Fayl ([System.IO.Path]::Combine($u, "f$raqam.txt")) "$raqam" }
function Ps1($nom, $matn) { $p = Yol $nom; [System.IO.File]::WriteAllText($p, $matn, [System.Text.Encoding]::UTF8); return $p }
function Q($s) { "'" + $s.Replace("'", "''") + "'" }
$modul = Q (Join-Path $Papka "xavfsizlik.psm1")
Check "Zaxira o'rtasida jarayon o'ldirilsa, natija zaxira hisoblanmaydi; manba butun" {
    $s = Ps1 "kill1.ps1" "Import-Module $modul; `$script:k = 0; `$null = New-Zaxira -Manbalar $(Q $u) -Manzil $(Q (Yol "kz")) -Bekor { `$script:k++; if (`$script:k -eq 3) { Stop-Process -Id `$PID -Force; Start-Sleep 5 }; `$false }"
    $null = Ishga $s ""
    -not (Test-Path (Yol "kz")) -and (Test-Path (Yol "kz.qisman")) -and -not (Test-Zaxira (Yol "kz.qisman")).Ok -and @([System.IO.Directory]::GetFiles($u)).Count -eq 5
}
Check "Kirillcha/maxsus belgili papka: zaxira, tekshirish, tiklash" { $a = New-Zaxira -Manbalar $u -Manzil (Yol "kz2"); $a.Ok -and (Test-Zaxira (Yol "kz2")).Ok -and (Restore-Zaxira (Yol "kz2") (Yol ($([string][char]0x0422) + " tik"))) -eq "" }
Check "Tiklash o'rtasida jarayon o'ldirilsa, tayyor papka paydo bo'lmaydi" {
    $s = Ps1 "kill2.ps1" "Import-Module $modul; `$script:k = 0; `$null = Restore-Zaxira $(Q (Yol "kz2")) $(Q (Yol "kt")) -Bekor { `$script:k++; if (`$script:k -eq 3) { Stop-Process -Id `$PID -Force; Start-Sleep 5 }; `$false }"
    $null = Ishga $s ""
    -not (Test-Path (Yol "kt")) -and (Test-Path (Yol "kt.qisman")) -and (Test-Zaxira (Yol "kz2")).Ok
}

Guruh "V7: Setup ishga tushishi (soxta Start-Process)"
function global:Start-Process { param($FilePath, $ArgumentList, [switch]$PassThru, $ErrorAction)
    if ($global:yv7Kod -eq "xato") { throw "ochilmadi" }
    New-Object PSObject -Property @{ Handle = 1; ExitCode = $global:yv7Kod } | Add-Member -MemberType ScriptMethod -Name WaitForExit -Value { param($ms) $true } -PassThru }
function global:Get-Process { param($Name, $Id, $ErrorAction) if ($global:yv7Jarayon) { 1 } }
function Setup($kod) { $global:yv7Kod = $kod; try { Start-SetupOrnatish "setup.exe" "/auto upgrade" 1; "ok" } catch { "$($_.Exception.Message)" } }
Check "Ochilmadi / xato kodi / kod 0 jarayonsiz / allaqachon ishlayapti" {
    $global:yv7Jarayon = $false; $a = Setup "xato"; $b = Setup 5; $c = Setup 0; $global:yv7Jarayon = $true; $d = Setup 0
    $a -match "ochilmadi" -and $b -match "0x00000005" -and $c -match "topilmadi" -and $d -match "allaqachon"
}
Remove-Item function:\Start-Process, function:\Get-Process

Guruh "V7: qayta yuklashdan keyin nazorat.ps1 (soxta WMI, haqiqiy reboot EMAS)"
function Nazorat($build, $zaxira) {
    if (-not $zaxira) { $zaxira = Yol "kz2" }
    $pd = Yol "pd_$build"; $null = [System.IO.Directory]::CreateDirectory((Join-Path $pd "YangilashV6"))
    Set-Holat ((Join-Path (Join-Path $pd "YangilashV6") "holat.txt")) @{ bosqich = "ornatish"; maqsad = "Windows11"; build = 19045; vaqt = 5; zaxira = $zaxira }
    $s = Ps1 "naz_$build.ps1" @"
`$env:ProgramData = $(Q $pd); `$env:LOCALAPPDATA = $(Q $pd); `$env:SystemDrive = 'C:'
function global:Get-WmiObject { param(`$Class, `$Filter, `$Namespace, `$Query, `$Authentication, `$ErrorAction)
    if (`$Class -eq 'Win32_OperatingSystem') { New-Object PSObject -Property @{ Version = '10.0.$build'; ProductType = 1; TotalVisibleMemorySize = 8000000 } } }
& $(Q (Join-Path $Papka "nazorat.ps1"))
exit `$LASTEXITCODE
"@
    return (Ishga $s "")
}
Check "Build yangilangan va fayllar joyida -> kod 0" { $r = Nazorat 26100; if ($r.Kod -ne 0) { Yoz $r.Matn }; $r.Kod -eq 0 -and $r.Matn -match "YAKUN: MUVAFFAQIYATLI" }
Check "Build o'zgarmagan -> kod 1, TASDIQLANMADI" { $r = Nazorat 19045; $r.Kod -eq 1 -and $r.Matn -match "TASDIQLANMADI" }

Guruh "V8: bir martalik yozuv va nazorat tuzatishlari"
$tabrik = "Mahmudbek Siz bilan birga ishlash xar doim maroqli"
function Belgilar($build) { @([System.IO.Directory]::GetFiles((Join-Path (Yol "pd_$build") "YangilashV6"), "tabrik_*.belgi")).Count }
Check "Yozuv: muvaffaqiyatsiz nazoratda chiqmaydi va belgi yaratilmaydi" { $r = Nazorat 19045; $r.Matn -notmatch $tabrik -and (Belgilar 19045) -eq 0 }
Check "Yozuv: ikkinchi muvaffaqiyatli nazoratda takrorlanmaydi" { $r = Nazorat 26100; $r.Kod -eq 0 -and $r.Matn -notmatch $tabrik -and (Belgilar 26100) -eq 1 }
Check "Yozuv: birinchi muvaffaqiyatda bir marta, eng oxirida" {
    $r = Nazorat 22631; $q = @($r.Matn -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $r.Kod -eq 0 -and $q[$q.Count - 1] -eq $tabrik -and @($q | Where-Object { $_ -eq $tabrik }).Count -eq 1
}
Check "Yozuv: oddiy tekshiruv oqimida (yangilash.ps1 modullari) yo'q" { @($kodlar | Where-Object { "nazorat.ps1", "tekshiruv.ps1" -notcontains $_.Name -and [System.IO.File]::ReadAllText($_.FullName) -match $tabrik }).Count -eq 0 }
Check "desktop.ini / Thumbs.db o'zgarishi nazoratni yiqitmaydi; o'rnatishdan oldin esa aniqlanadi" {
    Fayl (Yol "ini_m" "a.txt") "1"; Fayl (Yol "ini_m" "desktop.ini") "eski"; Fayl (Yol "ini_m" "Thumbs.db") "eski"
    $null = New-Zaxira -Manbalar (Yol "ini_m") -Manzil (Yol "ini_z")
    Fayl (Yol "ini_m" "desktop.ini") "yangi"; Fayl (Yol "ini_m" "Thumbs.db") "yangi"
    $a = (Get-NazoratNatija "MUVAFFAQIYAT" (Yol "ini_z")).Kod; $b = @(Get-ZaxiraFarqi (Test-Zaxira (Yol "ini_z"))).Count
    Fayl (Yol "ini_m" "a.txt") "2"
    $a -eq 0 -and $b -eq 2 -and (Get-NazoratNatija "MUVAFFAQIYAT" (Yol "ini_z")).Kod -eq 1
}
Check "Uzun nazorat ro'yxatida ham YAKUN qatori ekranda" {
    Fayl (Yol "uzun_m" "0.txt") "0"; foreach ($k in 1..40) { Fayl (Yol "uzun_m" "$k.txt") "$k" }
    $null = New-Zaxira -Manbalar (Yol "uzun_m") -Manzil (Yol "uzun_z")
    foreach ($k in 1..40) { Fayl (Yol "uzun_m" "$k.txt") "boshqa" }
    $r = Nazorat 26200 (Yol "uzun_z")
    $r.Kod -eq 1 -and $r.Matn -match "YAKUN: TASDIQLANMADI" -and $r.Matn -notmatch $tabrik
}

Guruh "V9: tuzatishlar (soxta muhit)"
$w7 = @{ Major = 6; Minor = 1; Build = 7601; Tahrir = "HomePremium" }
$m10 = New-Media "m10v9" 9 19045 "Core" "en-US"
function Oqim7($papka) {
    Oqim { $script:S.Tizim = Fake $w7; $script:S.Media = New-Object PSObject -Property @{ Papka = ""; Ulandi = $false; Xato = "x"; Qolda = $true }
        $script:S.Javob["ISO ochilgan"] = $papka; $script:S.Javob["ishonchingiz"] = "ha" }
}
Check "Windows 7 -> 10 oqimi: EULA kalitisiz, holatda kutilgan nashr" {
    Oqim7 $m10; if ($script:S.Chiqish -ne 0) { Yoz (Matn) }
    $script:S.Chiqish -eq 0 -and @($script:S.Ornat)[0] -eq "/auto upgrade" -and (Holati)["maqsad"] -eq "Windows10" -and (Holati)["tahrir"] -eq "Core"
}
Check "Windows 7 ga Windows 11 ISO berilsa boshlanmaydi" { Oqim7 $yaxshi; (Toxtadi "ISO Windows10 emas") -and @($script:S.Skan).Count -eq 0 }
Check "SP1 siz yoki arxitekturasi noma'lum Windows 7: maqsad yo'q" { $null -eq (Mos @{ Major = 6; Minor = 1; Build = 7600 }).Maqsad -and $null -eq (Mos @{ Major = 6; Minor = 1; Build = 7601; CpuArch = "?" }).Maqsad }
Check "Windows 10 yo'lida muvaffaqiyat bahosi" { $h = @{ bosqich = "ornatish"; maqsad = "Windows10"; build = "7601"; tahrir = "Core" }; (Get-HolatBaho $h 19045 "Core" 0 $false) -eq "MUVAFFAQIYAT" -and (Get-HolatBaho $h 7601 "Core" 0 $false) -eq "TUGALLANMAGAN" }
Check "cpu-qoshimcha: faqat aniq nom mos keladi" { $f = Yol "cpu-q.txt"; Fayl $f "# izoh`r`nIntel(R) Core(TM) Ultra 7 155H"; (Test-CpuQoshimcha "Intel Core Ultra 7 155H" $f) -and -not (Test-CpuQoshimcha "Intel Core Ultra 7 155" $f) -and -not (Test-CpuQoshimcha "" $f) -and -not (Test-CpuQoshimcha "x" (Yol "yoq.txt")) }
Check "cpu-qoshimcha fayli: UNKNOWN -> HA, YOQ o'zgarmaydi" {
    $d = Yol "cpuq"; $null = [System.IO.Directory]::CreateDirectory($d); [System.IO.File]::Copy((Join-Path $Papka "cpu.psm1"), (Join-Path $d "cpu.psm1"))
    Fayl (Yol "cpuq" "cpu-qoshimcha.txt") "Intel Core Ultra 7 155H`r`nIntel Core i5-4460 CPU"
    Import-Module (Join-Path $d "cpu.psm1") -Force -Global
    $ok = (Get-CpuRoyxat "Intel(R) Core(TM) Ultra 7 155H") -eq "HA" -and (Get-CpuRoyxat "Intel(R) Core(TM) i5-4460 CPU") -eq "YOQ"
    Remove-Module cpu; Import-Yv6Modullar $Papka $hamma; $ok
}
Check "Zaxira qamrovi haqida xabar (ACL)" { Oqim; (Matn) -match "KIRMAYDI: ACL" }
Check "Profilda AppData bor bo'lsa ham oqim yakunlanadi (`$m / `$M to'qnashuvi)" {
    $eski = $env:USERPROFILE; $prof = Yol "profil"; $null = [System.IO.Directory]::CreateDirectory((Join-Path $prof "AppData"))
    try { $env:USERPROFILE = $prof; Oqim; $script:S.Chiqish -eq 0 -and (Matn) -match "maxsus papkalar: AppData" } finally { $env:USERPROFILE = $eski }
}
Check "Qayta yuklanmagan urinish ustidan ikkinchi marta boshlanmaydi" {
    Oqim { Set-Holat (Join-Path $script:S.Data "holat.txt") @{ bosqich = "ornatish"; maqsad = "Windows11"; build = 19045; vaqt = 100 }; $script:S.Yuklash = [long]50; $script:S.Javob["Oldingi urinish"] = "ha" }
    (Toxtadi "qayta yuklanmagan") -and @($script:S.Skan).Count -eq 0
}

Yoz ""
Yoz "NATIJA: o'tdi $($script:ok), xato $($script:fail), o'tkazib yuborildi $($script:skip)"
Yoz "Sinov qilinmaydi: haqiqiy Setup, ISO ulash, Authenticode, RunOnce ishga tushishi, qayta yuklash, icacls, BAT/UAC."
[System.IO.File]::WriteAllLines($Natija, [string[]]$script:log.ToArray([string]), [System.Text.Encoding]::UTF8)
if ($script:fail -gt 0) { exit 1 }
exit 0

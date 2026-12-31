# Xesh, zaxira, tekshirish, tiklash, holat va jurnal. PowerShell 2.0+
# Hech bir funksiya fayl o'chirmaydi. Nusxalashda mavjud fayl ustiga yozilmaydi.

function Get-Sha256 {
    param([string]$Yol)
    $s = New-Object System.IO.FileStream($Yol, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
    try {
        try { $a = [System.Security.Cryptography.SHA256]::Create() }
        catch { Add-Type -AssemblyName System.Core; $a = New-Object System.Security.Cryptography.SHA256CryptoServiceProvider }
        return ([System.BitConverter]::ToString($a.ComputeHash($s)) -replace '-', '')
    } finally { $s.Close() }
}

function Test-Xesh {
    # Bo'sh matn = mos. Aks holda xato sababi.
    param([string]$Yol, [string]$Kutilgan)
    if (-not $Yol -or -not (Test-Path -LiteralPath $Yol -PathType Leaf)) { return "Fayl topilmadi: $Yol" }
    $k = "$Kutilgan".Trim()
    if ($k -notmatch '^[0-9A-Fa-f]{64}$') { return "SHA-256 64 ta 0-9/A-F belgidan iborat bo'lishi kerak." }
    if ((Get-Sha256 $Yol) -ne $k) { return "SHA-256 mos emas: fayl buzilgan yoki boshqa fayl." }
    return ""
}

function Test-Joy {
    param([double]$Kerak, [double]$Bosh)
    return ($Bosh -ge ($Kerak * 1.05 + 100MB))
}

function Test-ToliqYol {
    # Nisbiy yo'l (yoki faqat "E:") PowerShell va .NET da har xil papkani bildirishi mumkin
    param([string]$Yol)
    if (-not $Yol) { return $false }
    if ([System.IO.Path]::DirectorySeparatorChar -eq '\') { return ($Yol -match '^([A-Za-z]:\\|\\\\[^\\]+\\[^\\]+)') }
    return [System.IO.Path]::IsPathRooted($Yol)
}

function Test-Ichida {
    param([string]$Yol, [string]$Ota)
    $ch = [System.IO.Path]::DirectorySeparatorChar
    # "D:" (slashsiz) .NET uchun D diskdagi JORIY papka; disk ildizi deb olinadi
    if ($Yol -match '^[A-Za-z]:$') { $Yol += $ch }
    if ($Ota -match '^[A-Za-z]:$') { $Ota += $ch }
    $a = [System.IO.Path]::GetFullPath($Yol).TrimEnd($ch) + $ch
    $b = [System.IO.Path]::GetFullPath($Ota).TrimEnd($ch) + $ch
    return $a.StartsWith($b, [System.StringComparison]::OrdinalIgnoreCase)
}

function Test-TizimHavola($x) {
    return (($x.Attributes -band [System.IO.FileAttributes]::Hidden) -and ($x.Attributes -band [System.IO.FileAttributes]::System))
}

function Get-FaylRoyxati {
    param([string]$Ildiz)
    $fayllar = New-Object System.Collections.ArrayList
    $xatolar = New-Object System.Collections.ArrayList
    $stek = New-Object System.Collections.Stack
    $stek.Push($Ildiz)
    while ($stek.Count -gt 0) {
        $p = $stek.Pop()
        try { $ichi = @((New-Object System.IO.DirectoryInfo($p)).GetFileSystemInfos()) }
        catch { [void]$xatolar.Add("O'qilmadi: $p - $($_.Exception.Message)"); continue }
        foreach ($x in $ichi) {
            if ($x -is [System.IO.DirectoryInfo]) {
                if ($x.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
                    # Windowsning yashirin tizim havolalari (My Music va h.k.) tashlab ketiladi
                    if (-not (Test-TizimHavola $x)) { [void]$xatolar.Add("Havola papka nusxalanmaydi: $($x.FullName)") }
                } else { $stek.Push($x.FullName) }
            } else { [void]$fayllar.Add($x) }
        }
    }
    return New-Object PSObject -Property @{ Fayllar = $fayllar; Xatolar = $xatolar }
}

function Get-TozaManbalar {
    # Takroriy va bir-birining ichidagi papkalarni olib tashlaydi.
    param([string[]]$Manbalar)
    $ch = [System.IO.Path]::DirectorySeparatorChar
    $t = @()
    foreach ($m in @($Manbalar | Sort-Object { $_.Length })) {
        $f = [System.IO.Path]::GetFullPath($m).TrimEnd($ch)
        $bor = $false
        foreach ($x in $t) { if (Test-Ichida $f $x) { $bor = $true } }
        if (-not $bor) { $t += $f }
    }
    return $t
}

function New-Yozuvchi([string]$Fayl) {
    if (-not $Fayl) { return $null }
    try { $w = New-Object System.IO.StreamWriter($Fayl, $true, [System.Text.Encoding]::UTF8); $w.AutoFlush = $true; return $w }
    catch { Write-Warning "Jurnal ochilmadi: $($_.Exception.Message)"; return $null }
}

function Write-Belgi([string]$Papka, [string]$Sabab) {
    try { [System.IO.File]::WriteAllText([System.IO.Path]::Combine($Papka, "TUGALLANMAGAN.txt"), "Bu papka TUGALLANMAGAN. Sabab: $Sabab`r`nUni zaxira deb hisoblamang.`r`n") }
    catch { Write-Warning "Belgi yozilmadi: $($_.Exception.Message)" }
}

function New-Zaxira {
    # Avval "<Manzil>.qisman" ga nusxalanadi; hammasi tekshirilgandagina <Manzil> ga qayta nomlanadi.
    # Hech narsa o'chirilmaydi.
    param([string[]]$Manbalar, [string]$Manzil, [double]$BoshJoy = -1, [scriptblock]$Bekor, [string]$Jurnal)
    $ch = [System.IO.Path]::DirectorySeparatorChar
    function Natija($ok, $soni, $papka, $xato) { New-Object PSObject -Property @{ Ok = $ok; Papka = $papka; Soni = $soni; Xatolar = @($xato) } }
    if (-not (Test-ToliqYol $Manzil)) { return Natija $false 0 "" "Zaxira yo'li to'liq bo'lsin (masalan E:\Zaxira): $Manzil" }
    $Manzil = [System.IO.Path]::GetFullPath($Manzil).TrimEnd($ch)
    $ish_papka = "$Manzil.qisman"
    if ((Test-Path -LiteralPath $Manzil) -or (Test-Path -LiteralPath $ish_papka)) { return Natija $false 0 "" "Zaxira papkasi allaqachon bor: $Manzil" }

    $xato = @()
    foreach ($m in $Manbalar) {
        if (-not (Test-ToliqYol $m) -or -not (Test-Path -LiteralPath $m -PathType Container)) { $xato += "Manba papka topilmadi yoki yo'l to'liq emas: $m" }
    }
    if ($xato.Count -gt 0) { return Natija $false 0 "" $xato }

    $ish = New-Object System.Collections.ArrayList
    $manbaQator = @()
    $jami = 0
    $n = 0
    foreach ($to in @(Get-TozaManbalar $Manbalar)) {
        if (Test-Ichida $Manzil $to) { $xato += "Zaxira manba ichida bo'lmasin: $to"; continue }
        $di = New-Object System.IO.DirectoryInfo($to + $ch)
        if (($di.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -and $di.Parent) { $xato += "Manba papka havola (junction/OneDrive): $to"; continue }
        $barg = $di.Name -replace '[\\/:]', ''
        if (-not $barg) { $barg = "disk" }
        $nom = "$($n)_$barg"
        $r = Get-FaylRoyxati ($to + $ch)
        $xato += @($r.Xatolar)
        foreach ($f in $r.Fayllar) {
            if (-not $f.FullName.StartsWith($to + $ch, [System.StringComparison]::OrdinalIgnoreCase)) { $xato += "Kutilmagan yo'l: $($f.FullName)"; continue }
            [void]$ish.Add((New-Object PSObject -Property @{ N = $n; Yol = $f.FullName; Rel = $f.FullName.Substring($to.Length + 1); Nom = $nom; Hajm = $f.Length; Vaqt = $f.LastWriteTimeUtc.Ticks }))
            $jami += $f.Length
        }
        $manbaQator += "S`t$n`t$to$ch`t$nom"
        $n++
    }
    if ($xato.Count -gt 0) { return Natija $false 0 "" $xato }
    if ($ish.Count -eq 0) { return Natija $false 0 "" "Nusxalanadigan fayl topilmadi." }
    if ($BoshJoy -lt 0) {
        try { $BoshJoy = (New-Object System.IO.DriveInfo([System.IO.Path]::GetPathRoot($Manzil))).AvailableFreeSpace }
        catch { return Natija $false 0 "" "Zaxira diskining bo'sh joyi aniqlanmadi: $($_.Exception.Message)" }
    }
    if (-not (Test-Joy $jami $BoshJoy)) {
        return Natija $false 0 "" ("Joy yetmaydi: kerak {0:N2} GB, bo'sh {1:N2} GB." -f ($jami / 1GB), ($BoshJoy / 1GB))
    }

    $ildiz = [System.IO.Path]::Combine($ish_papka, "fayllar")
    $null = [System.IO.Directory]::CreateDirectory($ildiz)
    $qatorlar = New-Object System.Collections.ArrayList
    [void]$qatorlar.Add("V6`t$env:COMPUTERNAME`t$([DateTime]::UtcNow.Ticks)`t$($ish.Count)")
    foreach ($s in $manbaQator) { [void]$qatorlar.Add($s) }
    $w = New-Yozuvchi $Jurnal
    $k = 0
    try {
        foreach ($f in $ish) {
            if ($Bekor -and (& $Bekor)) {
                Write-Belgi $ish_papka "foydalanuvchi to'xtatdi"
                if ($w) { $w.WriteLine("BEKOR`t$k / $($ish.Count)") }
                return Natija $false 0 $ish_papka "Foydalanuvchi to'xtatdi. Zaxira TUGALLANMAGAN: $ish_papka"
            }
            $k++
            Write-Progress -Activity "Zaxira va tekshirish (to'xtatish: Q)" -Status "$k / $($ish.Count)" -PercentComplete ([int](100 * $k / $ish.Count))
            try {
                $dst = [System.IO.Path]::Combine([System.IO.Path]::Combine($ildiz, $f.Nom), $f.Rel)
                $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($dst))
                $h1 = Get-Sha256 $f.Yol
                [System.IO.File]::Copy($f.Yol, $dst, $false)
                $h2 = Get-Sha256 $dst
                $h3 = Get-Sha256 $f.Yol
                if ($h2 -ne $h1) { throw "nusxa xeshi manbaga mos emas" }
                if ($h3 -ne $h1) { throw "manba nusxalash paytida o'zgardi" }
                [void]$qatorlar.Add("F`t$($f.N)`t$($f.Rel)`t$($f.Hajm)`t$($f.Vaqt)`t$h1")
                if ($w) { $w.WriteLine("OK`t$($f.Yol)`t$h1") }
            } catch {
                $xato += "Nusxalanmadi: $($f.Yol) - $($_.Exception.Message)"
                if ($w) { $w.WriteLine("XATO`t$($f.Yol)`t$($_.Exception.Message)") }
            }
        }
    } finally {
        if ($w) { $w.Close() }
        Write-Progress -Activity "Zaxira va tekshirish" -Status "tayyor" -Completed
    }
    if ($xato.Count -gt 0) { Write-Belgi $ish_papka "nusxalash xatolari"; return Natija $false 0 $ish_papka $xato }
    try {
        [System.IO.File]::WriteAllLines([System.IO.Path]::Combine($ish_papka, "manifest.tsv"), [string[]]$qatorlar.ToArray([string]), [System.Text.Encoding]::UTF8)
        [System.IO.Directory]::Move($ish_papka, $Manzil)
    } catch {
        Write-Belgi $ish_papka "yakunlashda xato"
        return Natija $false 0 $ish_papka "Zaxira yakunlanmadi: $($_.Exception.Message)"
    }
    return Natija $true $ish.Count $Manzil @()
}

function Test-XavfliNisbiy([string]$p) {
    return (-not $p -or [System.IO.Path]::IsPathRooted($p) -or $p.Contains(":") -or $p -match '(^|[\\/])\.[\. ]*([\\/]|$)')
}

function Test-Zaxira {
    # Manifest bo'yicha har bir faylni qayta xeshlaydi.
    param([string]$Papka, [scriptblock]$Bekor)
    $r = New-Object PSObject -Property @{ Ok = $false; Xatolar = @(); Fayllar = @(); Manbalar = @(); Kompyuter = ""; Vaqt = [DateTime]::MinValue; Papka = $Papka }
    if (-not (Test-ToliqYol $Papka)) { $r.Xatolar = @("Zaxira papkasining to'liq yo'lini kiriting: $Papka"); return $r }
    if ($Papka.TrimEnd('\', '/') -match '\.qisman$' -or (Test-Path -LiteralPath ([System.IO.Path]::Combine($Papka, "TUGALLANMAGAN.txt")))) { $r.Xatolar = @("Bu TUGALLANMAGAN zaxira: $Papka"); return $r }
    $mf = [System.IO.Path]::Combine($Papka, "manifest.tsv")
    if (-not (Test-Path -LiteralPath $mf)) { $r.Xatolar = @("manifest.tsv yo'q: zaxira tugallanmagan yoki papka noto'g'ri."); return $r }
    try {
        $q = @([System.IO.File]::ReadAllLines($mf))
        $bosh = $q[0].Split("`t")
        if ($bosh.Length -ne 4 -or $bosh[0] -ne "V6") { throw "manifest formati V6 emas" }
        $r.Kompyuter = $bosh[1]
        $r.Vaqt = New-Object System.DateTime -ArgumentList ([long]$bosh[2]), ([System.DateTimeKind]::Utc)
        $papkalar = @{}
        $manba = @{}
        $fayllar = New-Object System.Collections.ArrayList
        $xato = @()
        foreach ($s in $q) {
            $p = $s.Split("`t")
            if ($p[0] -eq "S") {
                if ($p.Length -ne 4 -or (Test-XavfliNisbiy $p[3])) { throw "S qatori buzilgan" }
                $manba[$p[1]] = $p[2]; $papkalar[$p[1]] = $p[3]; $r.Manbalar += $p[2]
            }
            if ($p[0] -ne "F") { continue }
            if ($p.Length -ne 6 -or -not $papkalar.ContainsKey($p[1])) { throw "F qatori buzilgan" }
            if (Test-XavfliNisbiy $p[2]) { $xato += "Xavfli yo'l: $($p[2])"; continue }
            if ($Bekor -and (& $Bekor)) { throw "foydalanuvchi to'xtatdi" }
            $nis = [System.IO.Path]::Combine($papkalar[$p[1]], $p[2])
            $y = [System.IO.Path]::Combine([System.IO.Path]::Combine($Papka, "fayllar"), $nis)
            if (-not (Test-Path -LiteralPath $y -PathType Leaf)) { $xato += "Yo'q: $nis" }
            elseif ((Get-Sha256 $y) -ne $p[5]) { $xato += "Buzilgan: $nis" }
            [void]$fayllar.Add((New-Object PSObject -Property @{ Nisbiy = $nis; Yol = $y; Xesh = $p[5]; Hajm = [long]$p[3]; Vaqt = [long]$p[4]; Asl = [System.IO.Path]::Combine($manba[$p[1]], $p[2]) }))
        }
        if ($fayllar.Count -ne [int]$bosh[3] -or $fayllar.Count -eq 0) { $xato += "Fayllar soni manifestga mos emas." }
        $r.Fayllar = $fayllar
        $r.Xatolar = $xato
        $r.Ok = ($xato.Count -eq 0)
    } catch { $r.Xatolar = @("Zaxira tekshirilmadi: $($_.Exception.Message)") }
    return $r
}

function Get-ZaxiraFarqi {
    # Manbalar zaxiradan keyin o'zgarganmi (SHA-256)? Faqat o'qiydi. Bo'sh natija = farq yo'q.
    # -YangisizHam: yangi fayllarni hisobga olmaydi (yangilashdan keyingi nazorat uchun).
    # -Tez: SHA-256 o'rniga hajm va vaqt (o'rnatishdan bevosita oldingi qisqa tekshiruv).
    param($Zaxira, [switch]$YangisizHam, [switch]$Tez)
    $bor = @{}
    foreach ($f in @($Zaxira.Fayllar)) {
        $bor[$f.Asl.ToLower()] = $true
        # Windows bu xizmat fayllarini o'zi qayta yozadi: yangilashdan keyingi nazoratda hisobga olinmaydi
        if ($YangisizHam -and "desktop.ini", "thumbs.db" -contains [System.IO.Path]::GetFileName($f.Asl)) { continue }
        if (-not (Test-Path -LiteralPath $f.Asl -PathType Leaf)) { "Asl joyida yo'q: $($f.Asl)"; continue }
        try {
            if ($Tez) {
                $a = New-Object System.IO.FileInfo($f.Asl)
                if ($a.Length -ne $f.Hajm -or $a.LastWriteTimeUtc.Ticks -ne $f.Vaqt) { "O'zgargan: $($f.Asl)" }
            } elseif ((Get-Sha256 $f.Asl) -ne $f.Xesh) { "O'zgargan: $($f.Asl)" }
        }
        catch { "O'qilmadi (tekshirib bo'lmadi): $($f.Asl)" }
    }
    if ($YangisizHam) { return }
    $ch = [System.IO.Path]::DirectorySeparatorChar
    foreach ($m in @($Zaxira.Manbalar)) {
        if (-not (Test-Path -LiteralPath $m -PathType Container)) { "Manba papka yo'q: $m"; continue }
        $r = Get-FaylRoyxati ($m.TrimEnd($ch) + $ch)
        foreach ($e in $r.Xatolar) { $e }
        foreach ($f in $r.Fayllar) { if (-not $bor.ContainsKey($f.FullName.ToLower())) { "Zaxirada yo'q (yangi fayl): $($f.FullName)" } }
    }
}

function Restore-Zaxira {
    # "<Manzil>.qisman" ga tiklanadi; hammasi tekshirilgandagina <Manzil> ga qayta nomlanadi.
    # Hisobot har doim alohida yangi faylga yoziladi. Bo'sh matn = muvaffaqiyat.
    param([string]$Papka, [string]$Manzil, [double]$BoshJoy = -1, [scriptblock]$Bekor, [string]$Hisobot)
    if (-not (Test-ToliqYol $Manzil)) { return "Tiklash papkasining to'liq yo'lini kiriting: $Manzil" }
    if ($Manzil.StartsWith("\\")) { return "Tarmoq (UNC) papkasiga tiklash qo'llanmaydi: mahalliy diskdagi papkani kiriting." }
    $Manzil = [System.IO.Path]::GetFullPath($Manzil)
    if ($Manzil -eq [System.IO.Path]::GetPathRoot($Manzil)) { return "Disk ildiziga tiklanmaydi: yangi papka nomini kiriting (masalan D:\Tiklangan)." }
    $Manzil = $Manzil.TrimEnd([System.IO.Path]::DirectorySeparatorChar)
    $ish = "$Manzil.qisman"
    if ((Test-Path -LiteralPath $Manzil) -or (Test-Path -LiteralPath $ish)) { return "Tiklash papkasi allaqachon bor: $Manzil" }
    if ((Test-ToliqYol $Papka) -and (Test-Ichida $Manzil $Papka)) { return "Tiklash papkasi zaxira ichida bo'lmasin." }
    if (-not $Hisobot) { $Hisobot = "$Manzil.tiklash_$(Get-Date -Format 'yyyyMMdd_HHmmssfff').txt" }
    # Mavjud fayl ustiga hech qachon yozilmaydi
    if (Test-Path -LiteralPath $Hisobot) { $Hisobot = "$Hisobot.$([guid]::NewGuid().ToString('N')).txt" }
    $qator = New-Object System.Collections.ArrayList
    [void]$qator.Add("Tiklash: $(Get-Date)  Zaxira: $Papka  Manzil: $Manzil")
    $javob = ""
    try {
        $t = Test-Zaxira $Papka
        if (-not $t.Ok) { $javob = "Zaxira tekshiruvdan o'tmadi: " + (@($t.Xatolar) -join "; ") }
        else {
            $jami = 0
            foreach ($f in $t.Fayllar) { $jami += $f.Hajm }
            if ($BoshJoy -lt 0) { $BoshJoy = (New-Object System.IO.DriveInfo([System.IO.Path]::GetPathRoot($Manzil))).AvailableFreeSpace }
            if (-not (Test-Joy $jami $BoshJoy)) { $javob = "Tiklash uchun joy yetmaydi." }
            else {
                $null = [System.IO.Directory]::CreateDirectory($ish)
                $xato = 0
                foreach ($f in $t.Fayllar) {
                    if ($Bekor -and (& $Bekor)) { $javob = "Foydalanuvchi to'xtatdi. Tiklash TUGALLANMAGAN: $ish"; break }
                    try {
                        $dst = [System.IO.Path]::Combine($ish, $f.Nisbiy)
                        $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($dst))
                        [System.IO.File]::Copy($f.Yol, $dst, $false)
                        if ((Get-Sha256 $dst) -ne $f.Xesh) { throw "SHA-256 mos emas" }
                        [void]$qator.Add("OK`t$($f.Nisbiy)")
                    } catch { $xato++; [void]$qator.Add("XATO`t$($f.Nisbiy)`t$($_.Exception.Message)") }
                }
                if (-not $javob -and $xato -gt 0) { $javob = "$xato ta fayl tiklanmadi. Tiklash TUGALLANMAGAN: $ish" }
                if (-not $javob) { [System.IO.Directory]::Move($ish, $Manzil) }
            }
        }
    } catch { $javob = "Tiklashda xato: $($_.Exception.Message)" }
    if ($javob -and (Test-Path -LiteralPath $ish)) { Write-Belgi $ish $javob }
    [void]$qator.Add($(if ($javob) { "NATIJA: MUVAFFAQIYATSIZ - $javob" } else { "NATIJA: TO'LIQ TIKLANDI" }))
    try { [System.IO.File]::WriteAllLines($Hisobot, [string[]]$qator.ToArray([string]), [System.Text.Encoding]::UTF8) }
    catch {
        Write-Warning "Hisobot yozilmadi: $($_.Exception.Message)"
        if ($javob) { $javob = "$javob (Hisobot fayli ham yozilmadi)" }
    }
    return $javob
}

function Write-Jurnal {
    param([string]$Fayl, [string]$Matn)
    try {
        [System.IO.File]::AppendAllText($Fayl, "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $Matn`r`n", [System.Text.Encoding]::UTF8)
    } catch { Write-Warning "Jurnalga yozilmadi: $($_.Exception.Message)" }
}

function Set-Holat {
    param([string]$Fayl, [hashtable]$Qiymatlar)
    $q = @(foreach ($k in @($Qiymatlar.Keys)) { "$k=$($Qiymatlar[$k])" })
    [System.IO.File]::WriteAllLines($Fayl, [string[]]$q, [System.Text.Encoding]::UTF8)
}

function Get-Holat {
    param([string]$Fayl)
    if (-not (Test-Path -LiteralPath $Fayl)) { return $null }
    $h = @{}
    foreach ($s in @([System.IO.File]::ReadAllLines($Fayl))) {
        $p = $s.Split([char[]]"=", 2)
        if ($p.Length -eq 2) { $h[$p[0]] = $p[1] }
    }
    if ($h.Count -eq 0) { return $null }
    return $h
}

function Get-HolatBaho {
    # Faqat "MUVAFFAQIYAT" muvaffaqiyat hisoblanadi.
    param($Holat, [int]$Build, [string]$Tahrir, [long]$Yuklash, [bool]$SetupIshlayapti)
    if (-not $Holat) { return "" }
    if ($Holat["bosqich"] -eq "xato") { return "SETUP BOSHLANMADI" }
    if ($Holat["bosqich"] -ne "ornatish") { return "UNKNOWN" }
    if ($SetupIshlayapti) { return "JARAYONDA" }
    $eski = 0
    if (-not [int]::TryParse("$($Holat['build'])", [ref]$eski) -or $Build -le 0) { return "UNKNOWN" }
    $w11 = ($Holat["maqsad"] -eq "Windows11" -and $Build -ge 22000)
    $w10 = ($Holat["maqsad"] -eq "Windows10" -and $Build -ge 10240 -and $Build -lt 22000)
    if (($w11 -or $w10) -and $Build -gt $eski) {
        if ($Holat["tahrir"] -and $Tahrir -and $Tahrir -ne "UNKNOWN" -and $Holat["tahrir"] -ne $Tahrir) { return "NASHR O'ZGARGAN" }
        return "MUVAFFAQIYAT"
    }
    $vaqt = [long]0
    if ([long]::TryParse("$($Holat['vaqt'])", [ref]$vaqt) -and $Yuklash -gt 0 -and $Yuklash -lt $vaqt) { return "QAYTA YUKLANMAGAN" }
    return "TUGALLANMAGAN"
}

function Get-NazoratNatija {
    # Yakuniy baho: build VA fayllar tekshirilgandagina Kod = 0.
    param([string]$Baho, [string]$ZaxiraPapka)
    $fayl = "TEKSHIRILMADI"; $farq = @()
    if ($ZaxiraPapka -and (Test-Path -LiteralPath $ZaxiraPapka)) {
        $t = Test-Zaxira $ZaxiraPapka
        if ($t.Ok) {
            $farq = @(Get-ZaxiraFarqi $t -YangisizHam)
            if ($farq.Count -eq 0) { $fayl = "JOYIDA" } else { $fayl = "FARQ BOR" }
        } else { $fayl = "ZAXIRA BUZILGAN"; $farq = @($t.Xatolar) }
    }
    $kod = 1
    if ($Baho -eq "MUVAFFAQIYAT" -and $fayl -eq "JOYIDA") { $kod = 0 }
    return New-Object PSObject -Property @{ Baho = $Baho; Fayllar = $fayl; Farq = $farq; Kod = $kod }
}

Export-ModuleMember -Function Test-ToliqYol, Test-Ichida, Get-Sha256, Test-Xesh, Test-Joy, New-Zaxira, Test-Zaxira, Get-ZaxiraFarqi, Restore-Zaxira, Write-Jurnal, Set-Holat, Get-Holat, Get-HolatBaho, Get-NazoratNatija

# ISO mazmunini tekshirish: WIM/ESD ichidagi XML metama'lumot o'qiladi. PowerShell 2.0+

function Read-Aniq($s, [byte[]]$b) {
    $o = 0
    while ($o -lt $b.Length) {
        $n = $s.Read($b, $o, $b.Length - $o)
        if ($n -le 0) { throw "fayl kutilganidan qisqa (buzilgan)" }
        $o += $n
    }
}

function Read-ResSarlavha([byte[]]$h, [int]$o) {
    # 7 bayt hajm + 1 bayt bayroq, 8 bayt joylashuv
    $k = New-Object byte[] 8
    [Array]::Copy($h, $o, $k, 0, 7)
    return New-Object PSObject -Property @{ Hajm = [BitConverter]::ToInt64($k, 0); Joy = [BitConverter]::ToInt64($h, $o + 8) }
}

function Get-WimMalumot {
    param([string]$Fayl)
    $s = New-Object System.IO.FileStream($Fayl, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
    try {
        $h = New-Object byte[] 208
        Read-Aniq $s $h
        if ([System.Text.Encoding]::ASCII.GetString($h, 0, 5) -ne "MSWIM") { throw "WIM/ESD fayli emas" }
        $qism = [BitConverter]::ToUInt16($h, 42)
        $soni = [BitConverter]::ToInt32($h, 44)
        $jadval = Read-ResSarlavha $h 48
        $x = Read-ResSarlavha $h 72
        if ($jadval.Joy -lt 0 -or $jadval.Joy + $jadval.Hajm -gt $s.Length) { throw "WIM jadvali fayldan tashqarida (kesilgan fayl)" }
        if ($x.Hajm -le 2 -or $x.Hajm -gt 32MB -or $x.Joy -lt 208 -or $x.Joy + $x.Hajm -gt $s.Length) { throw "WIM XML bo'limi buzilgan" }
        $null = $s.Seek($x.Joy, [System.IO.SeekOrigin]::Begin)
        $b = New-Object byte[] ([int]$x.Hajm)
        Read-Aniq $s $b
    } finally { $s.Close() }
    $matn = [System.Text.Encoding]::Unicode.GetString($b).TrimStart([char]0xFEFF).TrimEnd([char]0)
    $xml = New-Object System.Xml.XmlDocument
    $xml.XmlResolver = $null
    $xml.LoadXml($matn)
    $rasmlar = @()
    foreach ($im in @($xml.SelectNodes("/WIM/IMAGE"))) {
        function Q($p) { $n = $im.SelectSingleNode($p); if ($n) { return $n.InnerText.Trim() } return "" }
        $arch = @{ "0" = "x86"; "9" = "x64"; "12" = "ARM64" }[(Q "WINDOWS/ARCH")]
        $build = 0
        $null = [int]::TryParse((Q "WINDOWS/VERSION/BUILD"), [ref]$build)
        $tillar = @($im.SelectNodes("WINDOWS/LANGUAGES/LANGUAGE") | ForEach-Object { $_.InnerText.Trim() })
        $rasmlar += New-Object PSObject -Property @{
            Index = $im.GetAttribute("INDEX"); Nom = (Q "NAME"); Arch = "$arch"; Build = $build
            Tahrir = (Q "WINDOWS/EDITIONID"); Tur = (Q "WINDOWS/INSTALLATIONTYPE"); Tillar = $tillar
        }
    }
    if ($rasmlar.Count -eq 0 -or $rasmlar.Count -ne $soni) { throw "WIM ichidagi nashrlar soni mos emas" }
    return New-Object PSObject -Property @{ Rasmlar = $rasmlar; QismSoni = $qism }
}

function Test-SwmQismlari {
    # Har bir install*.swm sarlavhasi: imzo, bitta to'plam (GUID), 1..N qism raqami. Bo'sh = yaroqli.
    param([string[]]$Fayllar, [int]$Soni)
    $guid = ""
    $raqamlar = @{}
    foreach ($y in $Fayllar) {
        $nom = [System.IO.Path]::GetFileName($y)
        try {
            $s = New-Object System.IO.FileStream($y, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
            try {
                $h = New-Object byte[] 208
                Read-Aniq $s $h
                $uz = $s.Length
            } finally { $s.Close() }
        } catch { return "$nom o'qilmadi: $($_.Exception.Message)" }
        if ([System.Text.Encoding]::ASCII.GetString($h, 0, 5) -ne "MSWIM") { return "$nom WIM qismi emas" }
        $g = [System.BitConverter]::ToString($h, 24, 16)
        if (-not $guid) { $guid = $g } elseif ($g -ne $guid) { return "$nom boshqa to'plamga tegishli (GUID mos emas)" }
        $q = [int][BitConverter]::ToUInt16($h, 40)
        if ($q -lt 1 -or $q -gt $Soni -or $raqamlar.ContainsKey($q) -or [int][BitConverter]::ToUInt16($h, 42) -ne $Soni) { return "$nom qism raqami noto'g'ri" }
        $raqamlar[$q] = $true
        $j = Read-ResSarlavha $h 48
        if ($j.Joy -lt 0 -or $j.Joy + $j.Hajm -gt $uz) { return "$nom kesilgan" }
    }
    if ($raqamlar.Count -ne $Soni) { return "SWM qismlari to'liq emas: $($raqamlar.Count) / $Soni" }
    return ""
}

function Get-MediaMalumot {
    param([string]$Papka)
    $r = New-Object PSObject -Property @{ Xatolar = @(); Rasmlar = @(); Setup = ""; Wim = "" }
    if (-not $Papka -or -not (Test-Path -LiteralPath $Papka)) { $r.Xatolar = @("Papka topilmadi: $Papka"); return $r }
    $setup = [System.IO.Path]::Combine($Papka, "setup.exe")
    if (-not (Test-Path -LiteralPath $setup)) { $r.Xatolar += "setup.exe topilmadi: $Papka" } else { $r.Setup = $setup }
    $src = [System.IO.Path]::Combine($Papka, "sources")
    if (-not (Test-Path -LiteralPath ([System.IO.Path]::Combine($src, "boot.wim")))) { $r.Xatolar += "sources/boot.wim topilmadi." }
    $boot = [System.IO.Path]::Combine($src, "boot.wim")
    if (Test-Path -LiteralPath $boot) {
        try { $null = Get-WimMalumot $boot } catch { $r.Xatolar += "boot.wim buzilgan: $($_.Exception.Message)" }
    }
    foreach ($f in "install.wim", "install.esd", "install.swm") {
        $y = [System.IO.Path]::Combine($src, $f)
        if (-not (Test-Path -LiteralPath $y)) { continue }
        $r.Wim = $y
        try {
            $w = Get-WimMalumot $y
            $r.Rasmlar = @($w.Rasmlar)
            if ($f -eq "install.swm") {
                $qismlar = @(Get-ChildItem -LiteralPath $src | Where-Object { $_.Name -match '^install\d*\.swm$' } | ForEach-Object { $_.FullName })
                if ($qismlar.Count -ne $w.QismSoni) { $r.Xatolar += "SWM qismlari to'liq emas: $($qismlar.Count) / $($w.QismSoni)" }
                else { $x = Test-SwmQismlari $qismlar $w.QismSoni; if ($x) { $r.Xatolar += $x } }
            }
        } catch { $r.Xatolar += "$f o'qilmadi: $($_.Exception.Message)" }
        break
    }
    if (-not $r.Wim) { $r.Xatolar += "sources/install.wim (.esd/.swm) topilmadi." }
    return $r
}

function Get-MosTahrirlar {
    # Fayl va dasturlarni saqlab yangilash mumkin bo'lgan maqsad nashrlar (ehtiyotkor ro'yxat).
    param([string]$Tahrir)
    $j = @{
        "Starter" = @("Core"); "HomeBasic" = @("Core"); "HomePremium" = @("Core"); "Core" = @("Core")
        "HomeBasicN" = @("CoreN"); "HomePremiumN" = @("CoreN"); "CoreN" = @("CoreN")
        "CoreSingleLanguage" = @("CoreSingleLanguage"); "CoreCountrySpecific" = @("CoreCountrySpecific")
        "Professional" = @("Professional"); "Ultimate" = @("Professional"); "ProfessionalWMC" = @("Professional")
        "ProfessionalN" = @("ProfessionalN"); "UltimateN" = @("ProfessionalN")
        "Enterprise" = @("Enterprise"); "EnterpriseN" = @("EnterpriseN")
        "Education" = @("Education"); "EducationN" = @("EducationN")
        "ProfessionalEducation" = @("ProfessionalEducation"); "ProfessionalEducationN" = @("ProfessionalEducationN")
        "ProfessionalWorkstation" = @("ProfessionalWorkstation"); "ProfessionalWorkstationN" = @("ProfessionalWorkstationN")
    }
    if ($j.ContainsKey($Tahrir)) { return $j[$Tahrir] }
    return @()
}

function Test-MediaMoslik {
    # Sof mantiq. Bo'sh natija = mos.
    param($Media, $Tizim, [string]$Maqsad)
    $r = @($Media.Rasmlar)
    if ($r.Count -eq 0) { return "ISO ichidagi Windows nashrlari aniqlanmadi." }
    $kArch = "UNKNOWN"
    if ($Tizim.CpuArch -eq "ARM64") { $kArch = "ARM64" } elseif ($Tizim.OsBit -eq 64) { $kArch = "x64" } elseif ($Tizim.OsBit -eq 32) { $kArch = "x86" }
    $mos = @($r | Where-Object { $_.Tur -eq "Client" })
    if ($mos.Count -eq 0) { return "ISO oddiy (Client) Windows emas." }
    $mos = @($mos | Where-Object { ($Maqsad -eq "Windows11" -and $_.Build -ge 22000) -or ($Maqsad -eq "Windows10" -and $_.Build -ge 10240 -and $_.Build -lt 22000) })
    if ($mos.Count -eq 0) { return "ISO $Maqsad emas (build $($r[0].Build))." }
    $mos = @($mos | Where-Object { $_.Arch -eq $kArch })
    if ($mos.Count -eq 0) { return "Arxitektura mos emas: kompyuter $kArch, ISO $($r[0].Arch)." }
    if ($Tizim.Til -eq "UNKNOWN") { return "Windows o'rnatish tili aniqlanmadi." }
    $til = @($mos | Where-Object { @($_.Tillar) -contains $Tizim.Til })
    if ($til.Count -eq 0) { return "Til mos emas: Windows $($Tizim.Til), ISO $(@($mos[0].Tillar) -join ', '). Fayllar va dasturlar saqlanmaydi." }
    $tahrirlar = @(Get-MosTahrirlar $Tizim.Tahrir)
    if ($tahrirlar.Count -eq 0) { return "Nashr '$($Tizim.Tahrir)' uchun saqlab yangilash yo'li tasdiqlanmagan." }
    $nashr = @($til | Where-Object { $tahrirlar -contains $_.Tahrir })
    if ($nashr.Count -eq 0) { return "Nashr mos emas: kompyuterda $($Tizim.Tahrir), ISO da $(@($til | ForEach-Object { $_.Tahrir }) -join ', ')." }
}

Export-ModuleMember -Function Test-SwmQismlari, Get-WimMalumot, Get-MediaMalumot, Get-MosTahrirlar, Test-MediaMoslik

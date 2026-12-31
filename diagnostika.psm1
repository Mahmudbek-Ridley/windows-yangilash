# Diagnostika moduli. Faqat o'qiydi. PowerShell 2.0+
# Aniqlanmagan qiymat "UNKNOWN" yoki "?" bo'lib qoladi: taxmin qilinmaydi.
$script:Papka = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:CsFayl = Join-Path $script:Papka "native.cs"
$script:CpuidFayl = Join-Path $script:Papka "cpuid.cs"

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $pr = New-Object Security.Principal.WindowsPrincipal($id)
    return $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Initialize-Native {
    # [PSTypeName] PowerShell 2.0 da yo'q, shuning uchun try ishlatiladi
    try { $null = [YangilashV6.Native]; return $true } catch { }
    try {
        Add-Type -TypeDefinition ([System.IO.File]::ReadAllText($script:CsFayl)) -Language CSharp -ErrorAction Stop
        return $true
    } catch {
        Write-Warning "C# kodi yuklanmadi: $($_.Exception.Message)"
        return $false
    }
}

function Initialize-Cpuid {
    try { $null = [YangilashV6.Cpuid]; return $true } catch { }
    try {
        Add-Type -TypeDefinition ([System.IO.File]::ReadAllText($script:CpuidFayl)) -Language CSharp -ErrorAction Stop
        return $true
    } catch { Write-Warning "CPUID yuklanmadi (antivirus yoki siyosat): CPU belgilari UNKNOWN."; return $false }
}

function ConvertFrom-Cpuid {
    # Sof mantiq: CPUID 1 va 0x80000001 registrlaridan belgilar.
    param([int[]]$L1, [int[]]$Ext)
    $r = @{ Sse42 = "?"; Popcnt = "?"; Cx16 = "?"; Lahf = "?"; PrefetchW = "?" }
    function Get-BitHolat($v, [long]$m) { if ((([long]$v -band [long]4294967295) -band $m) -ne 0) { return "HA" } return "YOQ" }
    if ($L1) { $r.Sse42 = Get-BitHolat $L1[2] 0x100000; $r.Popcnt = Get-BitHolat $L1[2] 0x800000; $r.Cx16 = Get-BitHolat $L1[2] 0x2000 }
    if ($Ext) { $r.Lahf = Get-BitHolat $Ext[2] 0x1; $r.PrefetchW = Get-BitHolat $Ext[2] 0x100 }
    return $r
}

function Test-CpuidKengaytma {
    # CPUID 0x80000000 javobi: 0x80000001 mavjudmi? Eski CPU da aks holda boshqa ma'lumot qaytadi.
    param($Max)
    if (-not $Max) { return $false }
    $v = ([long]$Max[0]) -band [long]4294967295
    return ($v -ge [long]2147483649)
}

function Get-SecureBootHolat {
    # Sof mantiq. Uch holat alohida: firmware rejimi, qo'llab-quvvatlash, yoqilganlik.
    # Bayt: >=0 o'zgaruvchi qiymati; -203 o'zgaruvchi yo'q; boshqa manfiy = o'qilmadi; $null = urinilmadi.
    # Reyestr / Cmdlet: 1, 0 yoki $null (olinmadi).
    param([string]$Uefi, $Bayt, $Reyestr, $Cmdlet)
    if ($null -ne $Bayt) { $Bayt = [int]$Bayt }   # matn bo'lib kelsa ham son sifatida solishtiriladi
    $q = "UNKNOWN"; $y = "UNKNOWN"
    if ($Uefi -eq "BIOS") { $y = "YOQ" }   # Legacy rejimda ishlamaydi; imkoniyati aniqlanmaydi
    elseif ($Uefi -eq "UEFI") {
        if ($null -ne $Bayt -and $Bayt -ge 0) { $q = "HA"; if ($Bayt -eq 1) { $y = "HA" } else { $y = "YOQ" } }
        elseif ($Bayt -eq -203) { $q = "YOQ"; $y = "YOQ" }
        elseif ($null -ne $Cmdlet) { $q = "HA"; if ($Cmdlet -eq 1) { $y = "HA" } else { $y = "YOQ" } }
        elseif ($Reyestr -eq 1) { $q = "HA"; $y = "HA" }
        elseif ($Reyestr -eq 0) { $y = "YOQ" }
    }
    return @{ Qollab = $q; Yoqilgan = $y }
}

function Get-TpmHolat {
    # Sof mantiq. So'rov: $true = WMI so'rovi muvaffaqiyatli. Xato "TPM yo'q" degani EMAS.
    param([bool]$Sorov, $Wmi, $Cmdlet, [int]$Major)
    $r = @{ Bor = "UNKNOWN"; Versiya = "UNKNOWN"; Tpm20 = "UNKNOWN"; Yoqilgan = "UNKNOWN"; Ready = "UNKNOWN" }
    if ($Sorov) {
        if ($Wmi) {
            $r.Bor = "HA"
            if ("$($Wmi.SpecVersion)") {
                $r.Versiya = "$($Wmi.SpecVersion)".Split(',')[0].Trim()
                if ($r.Versiya -match '^2\.') { $r.Tpm20 = "HA" } elseif ($r.Versiya -match '^1\.') { $r.Tpm20 = "YOQ" }
            }
            if ($Wmi.IsEnabled_InitialValue -eq $true) { $r.Yoqilgan = "HA" }
            elseif ($Wmi.IsEnabled_InitialValue -eq $false) { $r.Yoqilgan = "YOQ" }
        } elseif ($Major -ge 10) { $r.Bor = "YOQ" }  # Windows 7 TPM 2.0 ni ko'rmasligi mumkin
    }
    if ($Cmdlet) {
        if ($r.Bor -eq "UNKNOWN" -and $Cmdlet.TpmPresent -eq $true) { $r.Bor = "HA" }
        if ($Cmdlet.TpmReady -eq $true) { $r.Ready = "HA" } elseif ($Cmdlet.TpmReady -eq $false) { $r.Ready = "YOQ" }
    }
    return $r
}

function New-BoshTizim {
    return New-Object PSObject -Property @{
        Nomi = "UNKNOWN"; Major = 0; Minor = 0; Build = 0; Server = $false
        OsBit = 0; CpuArch = "?"; Cpu64 = $null; CpuNomi = "UNKNOWN"; Yadro = 0; MHz = 0
        RamGB = 0; RamAniq = $false; DiskBayt = 0; DiskTur = "UNKNOWN"; BolimGB = 0; BoshGB = -1
        TpmBor = "UNKNOWN"; TpmVersiya = "UNKNOWN"; Tpm20 = "UNKNOWN"; TpmYoqilgan = "UNKNOWN"; TpmReady = "UNKNOWN"; TpmXizmat = "UNKNOWN"
        Uefi = "UNKNOWN"; SbQollab = "UNKNOWN"; SbYoqilgan = "UNKNOWN"
        Nx = $null; Sse2 = $null; Pae = $null; Sse42 = "?"; Popcnt = "?"; Cx16 = "?"; Lahf = "?"; PrefetchW = "?"
        KbUpdate81 = $null
        Ogohlar = @(); QurilmaXato = $null; Admin = $false; PSVersiya = $PSVersionTable.PSVersion.ToString()
        Tahrir = "UNKNOWN"; Til = "UNKNOWN"; Litsenziya = "UNKNOWN"
        Xizmatlar = $null; QaytaYuklash = $null
    }
}

function Get-Xizmatlar {
    $nomlar = "wuauserv", "BITS", "CryptSvc", "TrustedInstaller", "msiserver", "winmgmt"
    $natija = @()
    try {
        $hammasi = @(Get-WmiObject Win32_Service -ErrorAction Stop)
        foreach ($n in $nomlar) {
            $s = @($hammasi | Where-Object { $_.Name -eq $n })
            if ($s.Count -eq 1) { $natija += New-Object PSObject -Property @{ Nom = $n; Rejim = "$($s[0].StartMode)"; Holat = "$($s[0].State)" } }
            else { $natija += New-Object PSObject -Property @{ Nom = $n; Rejim = "UNKNOWN"; Holat = "UNKNOWN" } }
        }
    } catch { return $null }
    return $natija
}

function Get-Litsenziya {
    try {
        $q = "SELECT LicenseStatus FROM SoftwareLicensingProduct WHERE ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL"
        $l = @(Get-WmiObject -Query $q -ErrorAction Stop)
        if ($l.Count -eq 0) { return "UNKNOWN" }
        if (@($l | Where-Object { $_.LicenseStatus -eq 1 }).Count -gt 0) { return "FAOLLASHTIRILGAN" }
        return "FAOLLASHTIRILMAGAN"
    } catch { return "UNKNOWN" }
}

function Get-Tizim {
    $i = New-BoshTizim
    # Ogohlantirishlar hisobot (va diagnostika fayli) ga ham tushadi
    $ogoh = New-Object System.Collections.ArrayList
    function Ogoh($m) { Write-Warning $m; [void]$ogoh.Add("$m") }
    try { $i.Admin = Test-Admin } catch { }

    try {
        $os = Get-WmiObject Win32_OperatingSystem -ErrorAction Stop
        $v = New-Object System.Version -ArgumentList $os.Version
        $i.Nomi = "$($os.Caption)".Trim()
        $i.Major = $v.Major; $i.Minor = $v.Minor; $i.Build = $v.Build
        $i.Server = ($os.ProductType -ne 1)
        $i.RamGB = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
    } catch { Ogoh "Windows ma'lumoti o'qilmadi: $($_.Exception.Message)" }

    try {
        $m = Get-WmiObject Win32_PhysicalMemory -ErrorAction Stop | Measure-Object -Property Capacity -Sum
        if ($m.Sum -gt 0) { $i.RamGB = [math]::Round($m.Sum / 1GB, 1); $i.RamAniq = $true }
    } catch { }

    $arch = $env:PROCESSOR_ARCHITEW6432
    if (-not $arch) { $arch = $env:PROCESSOR_ARCHITECTURE }
    if ($arch -eq "x86") { $i.OsBit = 32 } elseif ($arch) { $i.OsBit = 64 }

    try {
        $c = @(Get-WmiObject Win32_Processor -ErrorAction Stop)[0]
        $i.CpuNomi = "$($c.Name)".Trim()
        $i.Yadro = [int]$c.NumberOfCores
        $i.MHz = [int]$c.MaxClockSpeed
        # Bo'sh qiymat [int] da 0 (x86) bo'lib qolmasin
        if ($null -ne $c.Architecture) { switch ([int]$c.Architecture) {
            0  { $i.CpuArch = "x86" }
            9  { $i.CpuArch = "x64" }
            12 { $i.CpuArch = "ARM64" }
        } }
        if ($i.CpuArch -ne "?" -and $c.DataWidth) { $i.Cpu64 = ([int]$c.DataWidth -eq 64) }
    } catch { Ogoh "Protsessor ma'lumoti o'qilmadi." }

    try {
        $d = Get-WmiObject Win32_LogicalDisk -Filter "DeviceID='$($env:SystemDrive)'" -ErrorAction Stop
        if ($null -ne $d.Size) { $i.BolimGB = [math]::Round($d.Size / 1GB, 1) }
        if ($null -ne $d.FreeSpace) { $i.BoshGB = [math]::Round($d.FreeSpace / 1GB, 1) }
    } catch { Ogoh "Disk bo'limi o'qilmadi." }

    $native = Initialize-Native
    try {
        $q = "ASSOCIATORS OF {Win32_LogicalDisk.DeviceID='$($env:SystemDrive)'} WHERE AssocClass=Win32_LogicalDiskToPartition"
        $idx = @(Get-WmiObject -Query $q -ErrorAction Stop)[0].DiskIndex
        $dd = Get-WmiObject Win32_DiskDrive -Filter "Index=$idx" -ErrorAction Stop
        $i.DiskBayt = [double]$dd.Size
        try {
            $pd = @(Get-WmiObject -Namespace "root\Microsoft\Windows\Storage" -Class MSFT_PhysicalDisk -ErrorAction Stop |
                    Where-Object { "$($_.DeviceId)" -eq "$idx" })
            if ($pd.Count -eq 1) {
                if ($pd[0].MediaType -eq 3) { $i.DiskTur = "HDD" }
                if ($pd[0].MediaType -eq 4) { $i.DiskTur = "SSD" }
            }
        } catch { }
        if ($i.DiskTur -eq "UNKNOWN" -and $native) {
            $sp = [YangilashV6.Native]::SeekPenalty([int]$idx)
            if ($sp -eq 1) { $i.DiskTur = "HDD" } elseif ($sp -eq 0) { $i.DiskTur = "SSD" }
        }
    } catch { }

    if ($native) { try {
        $i.Nx = [YangilashV6.Native]::IsProcessorFeaturePresent(12)
        $i.Sse2 = [YangilashV6.Native]::IsProcessorFeaturePresent(10)
        $i.Pae = [YangilashV6.Native]::IsProcessorFeaturePresent(9)
    } catch { Ogoh "Protsessor xususiyatlari o'qilmadi (UNKNOWN)." } }
    if (("x86", "x64" -contains $i.CpuArch) -and (Initialize-Cpuid)) {
        try {
            $ext = $null
            if (Test-CpuidKengaytma ([YangilashV6.Cpuid]::Ol([uint32]2147483648))) { $ext = [YangilashV6.Cpuid]::Ol([uint32]2147483649) }
            $f = ConvertFrom-Cpuid ([YangilashV6.Cpuid]::Ol(1)) $ext
            foreach ($k in @($f.Keys)) { $i.$k = $f[$k] }
        } catch { Ogoh "CPUID bajarilmadi: CPU belgilari UNKNOWN." }
    }
    if ($i.Sse42 -eq "?" -and $native) {
        # 38 = SSE4.2; True ishonchli, False eski Windowsda "noma'lum" bo'lishi mumkin
        try { if ([YangilashV6.Native]::IsProcessorFeaturePresent(38)) { $i.Sse42 = "HA" } } catch { }
    }

    try {
        $ft = (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control" -ErrorAction Stop).PEFirmwareType
        if ($ft -eq 1) { $i.Uefi = "BIOS" } elseif ($ft -eq 2) { $i.Uefi = "UEFI" }
    } catch { }
    if ($i.Uefi -eq "UNKNOWN" -and $native) {
        $k = 0
        try { $k = [YangilashV6.Native]::FirmwareKodi() } catch { Ogoh "Firmware turi o'qilmadi (UNKNOWN)." }
        if ($k -eq 1) { $i.Uefi = "BIOS" } elseif ($k -eq -1 -or $k -eq 998 -or $k -eq 203) { $i.Uefi = "UEFI" }
    }

    $bayt = $null; $reg = $null; $cmd = $null
    if ($i.Uefi -eq "UEFI") {
        if ($i.Admin -and $native) { try { $bayt = [YangilashV6.Native]::FirmwareBayt("SecureBoot") } catch { } }
        try {
            $sb = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State" -ErrorAction Stop
            if ($null -ne $sb.UEFISecureBootEnabled) { $reg = [int]$sb.UEFISecureBootEnabled }
        } catch { }
        if ($i.Admin -and (Get-Command Confirm-SecureBootUEFI -ErrorAction SilentlyContinue)) {
            try { $cmd = [int][bool](Confirm-SecureBootUEFI -ErrorAction Stop) } catch { }
        }
    }
    $s = Get-SecureBootHolat $i.Uefi $bayt $reg $cmd
    $i.SbQollab = $s.Qollab; $i.SbYoqilgan = $s.Yoqilgan

    $sorov = $false; $wmi = $null; $gt = $null
    if ($i.Admin) {
        try {
            $wmi = Get-WmiObject -Namespace "root\cimv2\Security\MicrosoftTpm" -Class Win32_Tpm -Authentication PacketPrivacy -ErrorAction Stop
            $sorov = $true
        } catch { Ogoh "TPM so'rovi bajarilmadi (UNKNOWN): $($_.Exception.Message)" }
        if (Get-Command Get-Tpm -ErrorAction SilentlyContinue) { try { $gt = Get-Tpm -ErrorAction Stop } catch { } }
    }
    $tp = Get-TpmHolat $sorov $wmi $gt $i.Major
    $i.TpmBor = $tp.Bor; $i.TpmVersiya = $tp.Versiya; $i.Tpm20 = $tp.Tpm20; $i.TpmYoqilgan = $tp.Yoqilgan; $i.TpmReady = $tp.Ready
    try {
        $tbs = Get-WmiObject Win32_Service -Filter "Name='TBS'" -ErrorAction Stop
        if ($tbs) { $i.TpmXizmat = "TBS: $($tbs.StartMode) / $($tbs.State)" }
        $drv = Get-WmiObject Win32_SystemDriver -Filter "Name='TPM'" -ErrorAction Stop
        if ($drv) { $i.TpmXizmat += "; TPM drayveri: $($drv.State)" }
    } catch { }

    if ($i.Major -eq 6 -and $i.Minor -eq 3) {
        try { $i.KbUpdate81 = ((Get-Item (Join-Path $env:windir "System32\ntoskrnl.exe") -ErrorAction Stop).VersionInfo.FilePrivatePart -ge 17031) } catch { }
    }

    try {
        $cv = Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction Stop
        if ($cv.EditionID) { $i.Tahrir = "$($cv.EditionID)" }
    } catch { }
    try {
        $hex = (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Nls\Language" -ErrorAction Stop).InstallLanguage
        $i.Til = (New-Object System.Globalization.CultureInfo -ArgumentList ([Convert]::ToInt32($hex, 16))).Name
    } catch { }

    $i.Litsenziya = Get-Litsenziya
    $i.Xizmatlar = Get-Xizmatlar
    try {
        $i.QaytaYuklash = ((Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending") -or
                           (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired"))
    } catch { }

    try {
        $i.QurilmaXato = @(Get-WmiObject Win32_PnPEntity -Filter "ConfigManagerErrorCode <> 0" -ErrorAction Stop |
            ForEach-Object { "$($_.Name) (kod $($_.ConfigManagerErrorCode))" })
    } catch { $i.QurilmaXato = $null; Ogoh "Qurilmalar ro'yxati o'qilmadi: $($_.Exception.Message)" }
    $i.Ogohlar = @($ogoh)
    return $i
}

function New-Talab {
    # Tuzatsa: foydalanuvchi bartaraf qila oladigan shart. Royxat: rasmiy CPU ro'yxati bilan tasdiqlanadi.
    param($Nom, $Holat, $Izoh, [switch]$Tuzatsa)
    return New-Object PSObject -Property @{ Nom = $Nom; Holat = $Holat; Izoh = $Izoh; Tuzatsa = [bool]$Tuzatsa }
}

function Get-Baho($Shart, $Malum) {
    if (-not $Malum) { return "?" }
    if ($Shart) { return "HA" }
    return "YOQ"
}

function Get-RamHolat($Ram, $Kerak, $Aniq) {
    if (-not ($Ram -gt 0)) { return "?" }
    if ($Ram -ge $Kerak) { return "HA" }
    # Ko'rinadigan RAM o'rnatilganidan biroz kam bo'ladi
    if (-not $Aniq -and $Ram -ge ($Kerak - 0.5)) { return "?" }
    return "YOQ"
}

function Get-DiskHolat($Bayt, $Ha, $Chegara) {
    # WMI hajmni nominaldan biroz kam beradi, shuning uchun oraliq "?" bo'ladi
    if (-not ($Bayt -gt 0)) { return "?" }
    if ($Bayt -ge $Ha) { return "HA" }
    if ($Bayt -ge $Chegara) { return "?" }
    return "YOQ"
}

function Get-Natija {
    param($Talablar)
    $t = @($Talablar)
    if ($t.Count -eq 0) { return "ANIQLANMADI" }
    if (@($t | Where-Object { $_.Holat -eq "YOQ" -and -not $_.Tuzatsa }).Count -gt 0) { return "MOS EMAS" }
    if (@($t | Where-Object { $_.Holat -eq "YOQ" }).Count -gt 0) { return "QISMAN MOS" }
    if (@($t | Where-Object { $_.Holat -ne "HA" }).Count -gt 0) { return "ANIQLANMADI" }
    return "MOS"
}

function Get-UmumiyTalablar($i) {
    $bosh = Get-Baho ($i.BoshGB -ge 30) ($i.BoshGB -ge 0)
    New-Talab "Tizim diskida 30 GB+ bo'sh joy" $bosh "Hozir: $(if ($i.BoshGB -ge 0) { "$($i.BoshGB) GB" } else { 'UNKNOWN' }). Joy bo'shating" -Tuzatsa

    $x = "?"; $izoh = "Xizmatlar holati o'qilmadi"
    if ($null -ne $i.Xizmatlar) {
        $yomon = @($i.Xizmatlar | Where-Object { $_.Rejim -eq "Disabled" -and "CryptSvc", "TrustedInstaller", "winmgmt" -contains $_.Nom })
        $nomalum = @($i.Xizmatlar | Where-Object { $_.Rejim -eq "UNKNOWN" })
        if ($yomon.Count -gt 0) { $x = "YOQ"; $izoh = "O'chirilgan: " + (@($yomon | ForEach-Object { $_.Nom }) -join ", ") + " (services.msc da yoqing)" }
        elseif ($nomalum.Count -eq 0) { $x = "HA"; $izoh = "CryptSvc, TrustedInstaller, winmgmt o'chirilmagan" }
    }
    New-Talab "Zarur Windows xizmatlari" $x $izoh -Tuzatsa

    $r = "?"
    if ($null -ne $i.QaytaYuklash) { $r = Get-Baho (-not $i.QaytaYuklash) $true }
    New-Talab "Kutilayotgan qayta yuklash yo'q" $r "Bo'lsa, kompyuterni qayta yuklang" -Tuzatsa
}

function ConvertTo-Holat($v) { if ($v -eq "HA" -or $v -eq "YOQ") { return $v } return "?" }

function Get-Moslik {
    # Sof mantiq: kompyuterga murojaat qilmaydi.
    param($i)
    $minRam = 1
    if ($i.OsBit -eq 64) { $minRam = 2 }
    $diskMatn = "{0:N0} GB (turi: {1}; tizim bo'limi {2} GB)" -f ($i.DiskBayt / 1000000000), $i.DiskTur, $i.BolimGB
    $umum = @(Get-UmumiyTalablar $i)

    $w10 = @(
        (New-Talab "Protsessor 1 GHz+" (Get-Baho ($i.MHz -ge 1000) ($i.MHz -gt 0)) "$($i.MHz) MHz"),
        (New-Talab "PAE" (Get-Baho $i.Pae ($null -ne $i.Pae)) "" -Tuzatsa),
        (New-Talab "NX" (Get-Baho $i.Nx ($null -ne $i.Nx)) "BIOSda NX/XD yoqing" -Tuzatsa),
        (New-Talab "SSE2" (Get-Baho $i.Sse2 ($null -ne $i.Sse2)) ""),
        (New-Talab "RAM" (Get-RamHolat $i.RamGB $minRam $i.RamAniq) "$($i.RamGB) GB, kerak $minRam GB"),
        (New-Talab "Disk 32 GB+" (Get-DiskHolat $i.DiskBayt 31000000000 28000000000) $diskMatn)
    )
    if ($i.CpuArch -eq "x64" -and $i.OsBit -eq 64) {
        $w10 += New-Talab "CMPXCHG16b (64-bit Windows 10)" (ConvertTo-Holat $i.Cx16) ""
        $w10 += New-Talab "LAHF/SAHF (64-bit Windows 10)" (ConvertTo-Holat $i.Lahf) ""
        $w10 += New-Talab "PrefetchW (64-bit Windows 10)" (ConvertTo-Holat $i.PrefetchW) ""
    }
    $w10 += $umum

    $cpu = "?"
    # 64-bit protsessorda 32-bit Windows bo'lsa ham model ro'yxatdan tekshiriladi
    if ($i.Cpu64 -eq $false) { $cpu = "YOQ" } elseif ($i.CpuArch -eq "x64" -or ($i.CpuArch -eq "x86" -and $i.Cpu64 -eq $true)) { $cpu = Get-CpuRoyxat $i.CpuNomi }
    $cpuIzoh = "$($i.CpuNomi)"
    if ($cpu -eq "?") { $cpuIzoh += " - UNKNOWN: dasturdagi rasmiy ro'yxatdan (2026-12) aniqlab bo'lmadi; QOLLANMA.txt, cpu-qoshimcha.txt" }
    if ($cpu -eq "HA" -and (Test-CpuQoshimcha $i.CpuNomi)) { $cpuIzoh += " - DIQQAT: cpu-qoshimcha.txt (foydalanuvchi ro'yxati) bo'yicha" }
    if ($cpu -eq "YOQ") { $cpuIzoh += " - rasmiy qo'llab-quvvatlanadigan seriya/modellarda yo'q" }

    $tpm = "?"; $tpmTuzatsa = $true
    $tpmIzoh = "mavjud: $($i.TpmBor), versiya: $($i.TpmVersiya), yoqilgan: $($i.TpmYoqilgan)"
    if ($i.Tpm20 -eq "YOQ") { $tpmIzoh += ". BIOSda firmware TPM (PTT/fTPM) 2.0 bor-yo'qligini tekshiring" }
    if ($i.Tpm20 -eq "YOQ") { $tpm = "YOQ"; $tpmTuzatsa = $false }
    elseif ($i.TpmBor -eq "YOQ" -or $i.TpmYoqilgan -eq "YOQ") { $tpm = "YOQ" }
    elseif ($i.TpmBor -eq "HA" -and $i.Tpm20 -eq "HA" -and $i.TpmYoqilgan -eq "HA") { $tpm = "HA" }

    $w11 = @(
        (New-Talab "64-bit protsessor" (Get-Baho $i.Cpu64 ($null -ne $i.Cpu64)) $i.CpuArch),
        (New-Talab "2+ yadro, 1 GHz+" (Get-Baho ($i.Yadro -ge 2 -and $i.MHz -ge 1000) ($i.Yadro -gt 0 -and $i.MHz -gt 0)) "$($i.Yadro) yadro, $($i.MHz) MHz"),
        (New-Talab "Protsessor rasmiy ro'yxatda" $cpu $cpuIzoh),
        (New-Talab "SSE4.2" (ConvertTo-Holat $i.Sse42) ""),
        (New-Talab "POPCNT" (ConvertTo-Holat $i.Popcnt) ""),
        (New-Talab "CMPXCHG16b" (ConvertTo-Holat $i.Cx16) ""),
        (New-Talab "LAHF/SAHF" (ConvertTo-Holat $i.Lahf) ""),
        (New-Talab "PrefetchW" (ConvertTo-Holat $i.PrefetchW) ""),
        (New-Talab "NX" (Get-Baho $i.Nx ($null -ne $i.Nx)) "" -Tuzatsa),
        (New-Talab "RAM 4 GB+" (Get-RamHolat $i.RamGB 4 $i.RamAniq) "$($i.RamGB) GB"),
        (New-Talab "Disk 64 GB+" (Get-DiskHolat $i.DiskBayt 63000000000 60000000000) $diskMatn),
        (New-Talab "TPM 2.0 (mavjud va yoqilgan)" $tpm $tpmIzoh -Tuzatsa:$tpmTuzatsa),
        (New-Talab "UEFI rejimi" (Get-Baho ($i.Uefi -eq "UEFI") ($i.Uefi -ne "UNKNOWN")) "Rejim: $($i.Uefi)" -Tuzatsa),
        (New-Talab "Secure Boot qo'llab-quvvatlanadi" (ConvertTo-Holat $i.SbQollab) "yoqilgan: $($i.SbYoqilgan) (yoqilishi shart emas)" -Tuzatsa)
    ) + $umum

    $n10 = Get-Natija $w10
    $n11 = Get-Natija $w11
    if ($i.Major -eq 0) { $n10 = "ANIQLANMADI"; $n11 = "ANIQLANMADI" }

    # Yo'llar: Windows 7 SP1 -> Windows 10 va Windows 10 -> Windows 11
    $maqsad = $null
    $t = @()
    if ($i.Server) { $t += "Server Windows qo'llab-quvvatlanmaydi." }
    elseif ($i.Major -eq 6 -and $i.Minor -eq 1) {
        if ($i.Build -lt 7601) { $t += "Windows 7: avval SP1 ni o'rnating." }
        elseif (("x86", "x64" -notcontains $i.CpuArch) -or (32, 64 -notcontains $i.OsBit)) { $t += "Kompyuter arxitekturasi aniqlanmadi yoki qo'llanmaydi." }
        else { $maqsad = "Windows10" }
    }
    elseif ($i.Major -eq 6 -and $i.Minor -eq 2) { $t += "Windows 8.0: Windows 10 ga ham to'g'ridan-to'g'ri o'tib bo'lmaydi, va yo'l hozir qo'llab-quvvatlanmaydi." }
    elseif ($i.Major -eq 6 -and $i.Minor -eq 3) { $t += "Windows 8.1: qo'llab-quvvatlash tugagan, rasman qo'llab-quvvatlanadigan joyida yangilash yo'li yo'q." }
    elseif ($i.Major -eq 10 -and $i.Build -lt 22000) {
        if ($i.Build -lt 19041) { $t += "Avval Windows 10 ni 2004 yoki yangiroq versiyaga yangilang." }
        elseif ($i.OsBit -ne 64) { $t += "32-bit Windows dan Windows 11 ga saqlab yangilab bo'lmaydi." }
        elseif ($i.CpuArch -eq "ARM64") { $t += "ARM64 kompyuterni Windows Update orqali yangilang." }
        else { $maqsad = "Windows11" }
    }
    elseif ($i.Major -eq 10) { $t += "Windows 11 allaqachon o'rnatilgan." }
    else { $t += "Windows versiyasi aniqlanmadi yoki qo'llab-quvvatlanmaydi." }
    if (-not $i.Server -and $i.Major -eq 6 -and $i.Minor -ne 1) {
        $t += "Yangiroq Windowsga o'tish uchun toza o'rnatish (yoki yangi kompyuter) kerak: dasturlar saqlanmaydi, disk o'chirilishi mumkin. Bu dastur uni BAJARMAYDI; qarorni zaxirani tekshirgandan keyin o'zingiz qabul qiling."
    }

    # Natija - Windows 11 bahosi; MaqsadNatija - tanlangan yo'l bahosi (o'rnatish shunga qaraydi)
    $talab = $w11; $mn = $n11
    if ($maqsad -eq "Windows10") { $talab = $w10; $mn = $n10 }
    if ($maqsad) {
        foreach ($x in $talab) {
            if ($x.Holat -eq "YOQ") { $t += "Bajarilmadi: $($x.Nom) - $($x.Izoh)" }
            if ($x.Holat -eq "?") { $t += "Aniqlanmadi: $($x.Nom)" }
        }
    }
    return New-Object PSObject -Property @{ W10 = $w10; W11 = $w11; NatijaW10 = $n10; Natija = $n11; MaqsadNatija = $mn; Maqsad = $maqsad; Toskinlar = $t }
}

function Get-WindowsNomi($i) {
    if ($i.Server) { return "Windows Server" }
    if ($i.Major -eq 6 -and $i.Minor -eq 1) {
        if ($i.Build -ge 7601) { return "Windows 7 SP1" }
        return "Windows 7 (SP1 o'rnatilmagan)"
    }
    if ($i.Major -eq 6 -and $i.Minor -eq 2) { return "Windows 8" }
    if ($i.Major -eq 6 -and $i.Minor -eq 3) { return "Windows 8.1" }
    if ($i.Major -eq 10 -and $i.Build -ge 22000) { return "Windows 11" }
    if ($i.Major -eq 10) { return "Windows 10" }
    return "UNKNOWN"
}

function New-Qator($Matn, $Holat) { return New-Object PSObject -Property @{ Matn = $Matn; Holat = $Holat } }

function Get-Hisobot {
    param($i, $m)
    $bit = "UNKNOWN"
    if ($i.OsBit -gt 0) { $bit = "$($i.OsBit)-bit" }
    New-Qator "=== 1. KOMPYUTER HAQIDA ===" ""
    New-Qator "Windows: $(Get-WindowsNomi $i) | $($i.Nomi)" ""
    New-Qator "Versiya: $($i.Major).$($i.Minor), build $($i.Build), $bit, nashr $($i.Tahrir), til $($i.Til)" ""
    New-Qator "Protsessor: $($i.CpuNomi) ($($i.CpuArch), $($i.Yadro) yadro)" ""
    New-Qator "RAM: $($i.RamGB) GB; disk turi: $($i.DiskTur); bo'sh joy: $(if ($i.BoshGB -ge 0) { "$($i.BoshGB) GB" } else { 'UNKNOWN' })" ""
    New-Qator "Firmware rejimi: $($i.Uefi)" ""
    New-Qator "Secure Boot qo'llab-quvvatlanadi: $($i.SbQollab); yoqilgan: $($i.SbYoqilgan)" ""
    New-Qator "TPM mavjud: $($i.TpmBor); versiya: $($i.TpmVersiya); 2.0: $($i.Tpm20); yoqilgan: $($i.TpmYoqilgan); Ready: $($i.TpmReady)" ""
    New-Qator "TPM xizmatlari: $($i.TpmXizmat)" ""
    New-Qator "CPU: SSE4.2=$($i.Sse42) POPCNT=$($i.Popcnt) CX16=$($i.Cx16) LAHF=$($i.Lahf) PrefetchW=$($i.PrefetchW)" ""
    New-Qator "Litsenziya: $($i.Litsenziya)" ""
    New-Qator "PowerShell: $($i.PSVersiya); Administrator: $(if ($i.Admin) { 'ha' } else { 'yoq' })" ""

    New-Qator "" ""
    New-Qator "=== 2. WINDOWS MOSLIGI ===" ""
    $toplam = @( @("Windows 10", $m.W10), @("Windows 11", $m.W11) )
    foreach ($juft in $toplam) {
        New-Qator "--- $($juft[0]) talablari" ""
        foreach ($x in $juft[1]) {
            $b = @{ "HA" = "[HA]      "; "?" = "[UNKNOWN] "; "YOQ" = "[YOQ]     " }[$x.Holat]
            New-Qator "  $b$($x.Nom) - $($x.Izoh)" $x.Holat
        }
    }
    New-Qator "--- Xizmatlar" ""
    if ($null -eq $i.Xizmatlar) { New-Qator "  UNKNOWN" "?" }
    else { foreach ($s in $i.Xizmatlar) { New-Qator "  $($s.Nom): $($s.Rejim) / $($s.Holat)" "" } }
    New-Qator "--- Drayver va qurilmalar" ""
    if ($null -eq $i.QurilmaXato) { New-Qator "  Qurilmalar holati o'qilmadi (UNKNOWN)" "?" }
    elseif (@($i.QurilmaXato).Count -eq 0) { New-Qator "  Hozirgi Windowsda xatoli qurilma yo'q. YANGI Windows bilan mosligi tekshirilmagan." "?" }
    else { foreach ($d in $i.QurilmaXato) { New-Qator "  Xatoli qurilma: $d" "?" } }
    New-Qator "Tekshirilmaydi: DirectX/WDDM, ekran, dasturlar mosligi (buni qisman Microsoft Setup tekshiradi)." ""
    foreach ($o in @($i.Ogohlar | Where-Object { $_ })) { New-Qator "Ogohlantirish: $o" "?" }
    if (-not $i.Admin) { New-Qator "TPM uchun dasturni administrator sifatida ishga tushiring." "?" }
    if ($i.Litsenziya -ne "FAOLLASHTIRILGAN") { New-Qator "Diqqat: litsenziya tasdiqlanmadi. Yangi Windows faollashmasligi mumkin." "?" }

    New-Qator "" ""
    New-Qator "Windows 10 apparat talablari: $($m.NatijaW10)" (@{ "MOS" = "HA"; "MOS EMAS" = "YOQ"; "QISMAN MOS" = "?"; "ANIQLANMADI" = "?" }[$m.NatijaW10])
    New-Qator "Windows 11 apparat talablari: $($m.Natija)" (@{ "MOS" = "HA"; "MOS EMAS" = "YOQ"; "QISMAN MOS" = "?"; "ANIQLANMADI" = "?" }[$m.Natija])
    New-Qator "XULOSA: $(if ($m.Maqsad) { "$($m.Maqsad) ga yo'l bor, moslik: $($m.MaqsadNatija)" } else { "bu dastur orqali o'rnatish taklif qilinmaydi" })" ""
    if (@($m.Toskinlar).Count -gt 0) {
        New-Qator "Sabablar:" ""
        foreach ($x in $m.Toskinlar) { New-Qator "  * $x" "?" }
    }
}

Export-ModuleMember -Function Test-CpuidKengaytma, Test-Admin, Initialize-Native, Initialize-Cpuid, ConvertFrom-Cpuid, Get-SecureBootHolat, Get-TpmHolat, New-BoshTizim, Get-Tizim, Get-RamHolat, Get-DiskHolat, Get-Natija, Get-Moslik, Get-WindowsNomi, Get-Hisobot

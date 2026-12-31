# Haqiqiy Windows amallari. PowerShell 2.0+
$script:Papka = Split-Path -Parent $MyInvocation.MyCommand.Path

function Get-DiskRaqamlari([string]$Harf) {
    $q = "ASSOCIATORS OF {Win32_LogicalDisk.DeviceID='$Harf'} WHERE AssocClass=Win32_LogicalDiskToPartition"
    Get-WmiObject -Query $q | ForEach-Object { $_.DiskIndex }
}

function Test-VirtualDisk($n) {
    # Model aniqlanmasa ham "virtual" deb olinadi (fail-closed)
    try { $model = "$((Get-WmiObject Win32_DiskDrive -Filter "Index=$n" -ErrorAction Stop).Model)" } catch { return $true }
    return (-not $model -or $model -match 'Virtual|Storage Space')
}

function Get-FoydalanuvchiPapkalari {
    $reg = Get-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders" -ErrorAction SilentlyContinue
    $yollar = @(
        [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('MyDocuments'),
        [Environment]::GetFolderPath('MyPictures'), [Environment]::GetFolderPath('MyMusic')
    )
    # Downloads va Videos boshqa diskka ko'chirilgan bo'lishi mumkin: reyestrdan olinadi
    foreach ($j in @(@("{374DE290-123F-4565-9164-39C4925E467B}", "Downloads"), @("My Video", "Videos"))) {
        $p = $null
        if ($reg) { $p = $reg.($j[0]) }
        if ($p) { $p = [Environment]::ExpandEnvironmentVariables($p) } else { $p = Join-Path $env:USERPROFILE $j[1] }
        $yollar += $p
    }
    if (@($yollar | Where-Object { -not $_ }).Count -gt 0) { Write-Warning "Ba'zi foydalanuvchi papkalari (Desktop/Documents/Pictures/Music) aniqlanmadi: ularni QO'LDA qo'shing." }
    foreach ($p in @($yollar | Where-Object { $_ -and -not (Test-Path -LiteralPath $_) })) { Write-Warning "Foydalanuvchi papkasi topilmadi, zaxiraga KIRMAYDI: $p" }
    $yollar | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
}

function Grant-Oqish([string]$Yol, [string]$Huquq) {
    # Oddiy foydalanuvchilar (S-1-5-32-545) uchun faqat o'qish. Xatoda to'xtaydi.
    if (-not (Get-Command icacls.exe -ErrorAction SilentlyContinue)) { return }
    $null = & icacls.exe $Yol /grant "*S-1-5-32-545:$Huquq"
    if ($LASTEXITCODE -ne 0) { throw "icacls: o'qish huquqi berilmadi: $Yol" }
}

function Initialize-DataDir {
    # Administrator bo'lsa: faqat adminlar yoza oladigan papka. Aks holda TEMP.
    if (-not (Test-Admin)) { return $env:TEMP }
    $d = Join-Path $env:ProgramData "YangilashV6"
    $oldin = Test-Path -LiteralPath $d
    if (-not $oldin) { $null = New-Item -ItemType Directory -Path $d -ErrorAction Stop }
    if ((Get-Item -LiteralPath $d -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint) { throw "$d havola papka. Uni tekshiring." }
    if ($oldin) {
        # Boshqa (admin bo'lmagan) hisob oldindan yaratgan papkadagi fayllarga ishonib bo'lmaydi
        $ega = (Get-Acl -Path $d -ErrorAction Stop).GetOwner([System.Security.Principal.SecurityIdentifier]).Value
        if ("S-1-5-32-544", "S-1-5-18" -notcontains $ega) { throw "$d egasi administrator emas. Uni tekshirib, nomini o'zgartiring va qayta boshlang." }
    }
    $null = & icacls.exe $d /setowner "*S-1-5-32-544"
    if ($LASTEXITCODE -ne 0) { throw "icacls: papka egasini o'rnatib bo'lmadi: $d" }
    $men = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    # Oddiy foydalanuvchilar jurnallar ro'yxatini ko'rmaydi: faqat o'tish va atribut (nazorat.ps1 uchun)
    $null = & icacls.exe $d /inheritance:r /grant:r "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-18:(OI)(CI)F" "*S-1-5-32-545:(X,RA,RC,S)" "*$($men):(OI)(CI)RX"
    if ($LASTEXITCODE -ne 0) { throw "icacls: papka huquqlarini o'rnatib bo'lmadi: $d" }
    # /grant:r boshqa hisoblarning oldingi (aniq berilgan) huquqlarini olib tashlamaydi
    $ortiqcha = @((Get-Acl -Path $d -ErrorAction Stop).GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier]) |
        ForEach-Object { $_.IdentityReference.Value } | Where-Object { "S-1-5-32-544", "S-1-5-18", "S-1-5-32-545", $men -notcontains $_ } | Select-Object -Unique)
    foreach ($sid in $ortiqcha) {
        $null = & icacls.exe $d /remove "*$sid"
        if ($LASTEXITCODE -ne 0) { throw "icacls: ortiqcha huquqni olib tashlab bo'lmadi: $d" }
    }
    return $d
}

function Open-Iso([string]$Iso, [string]$DataDir) {
    $r = New-Object PSObject -Property @{ Papka = ""; Ulandi = $false; Xato = ""; Qolda = $false }
    try {
        if (Get-Command Mount-DiskImage -ErrorAction SilentlyContinue) {
            $img = Get-DiskImage -ImagePath $Iso -ErrorAction Stop
            if (-not $img.Attached) { $null = Mount-DiskImage -ImagePath $Iso -ErrorAction Stop; $r.Ulandi = $true }
            $harf = $null
            for ($k = 0; $k -lt 10 -and -not $harf; $k++) {
                if ($k) { Start-Sleep -Milliseconds 500 }
                $harf = (Get-DiskImage -ImagePath $Iso -ErrorAction Stop | Get-Volume -ErrorAction Stop).DriveLetter
            }
            if (-not $harf) { $r.Xato = "disk harfi berilmadi"; return $r }
            $null = Get-PSDrive
            $r.Papka = "${harf}:\"
            return $r
        }
        $r.Qolda = $true   # Windows 7: ISO ni ulash vositasi yo'q
        $r.Xato = "Mount-DiskImage yo'q: ISO ni o'zingiz oching"
    } catch { $r.Xato = $_.Exception.Message }
    return $r
}

function Test-Imzo([string]$Media) {
    foreach ($n in "setup.exe", "sources\setupprep.exe") {
        $f = [System.IO.Path]::Combine($Media, $n)
        if (-not (Test-Path -LiteralPath $f)) { if ($n -eq "setup.exe") { "setup.exe yo'q" }; continue }
        $s = Get-AuthenticodeSignature -FilePath $f
        if (-not ($s.Status -eq "Valid" -and $s.SignerCertificate.Subject -match '(^|,\s*)O=Microsoft Corporation(,|$)')) {
            "$n Microsoft imzosi tasdiqlanmadi ($($s.Status)). Windows 7 da SHA-2 va ildiz sertifikat yangilanishlari kerak bo'lishi mumkin."
        }
    }
}

function Get-BitLockerHolati {
    # Kalitning o'zi (numerical password) HECH QACHON o'qilmaydi; faqat himoyachi ID lari.
    $r = New-Object PSObject -Property @{ Holat = "UNKNOWN"; Disklar = @(); Xato = "" }
    try {
        $vols = @(Get-WmiObject -Namespace "root\cimv2\Security\MicrosoftVolumeEncryption" -Class Win32_EncryptableVolume -Authentication PacketPrivacy -ErrorAction Stop)
        $d = @()
        foreach ($v in $vols) {
            $p = $null; $c = $null; $ids = @()
            try { $x = $v.GetProtectionStatus(); if ($x.ReturnValue -eq 0) { $p = [int]$x.ProtectionStatus } } catch { }
            try { $x = $v.GetConversionStatus(); if ($x.ReturnValue -eq 0) { $c = [int]$x.ConversionStatus } } catch { }
            try { $x = $v.GetKeyProtectors(3); if ($x.ReturnValue -eq 0) { $ids = @($x.VolumeKeyProtectorID | Where-Object { $_ }) } } catch { }
            $nom = "$($v.DriveLetter)"; if (-not $nom) { $nom = "$($v.DeviceID)" }
            $d += New-Object PSObject -Property @{ Disk = $nom; Himoya = $p; Shifr = $c; KalitIdlar = $ids }
        }
        $r.Disklar = $d
        $r.Holat = "OK"
    } catch {
        $r.Xato = $_.Exception.Message
        Write-Warning "BitLocker holati o'qilmadi (UNKNOWN). Administrator huquqi kerak. $($r.Xato)"
    }
    return $r
}

function Register-Nazorat {
    # Nazorat fayllarini himoyalangan papkaga nusxalaydi (dastur papkasi ko'chirilsa ham ishlaydi),
    # RunOnce yozadi va qayta o'qib tekshiradi. Bo'sh matn = muvaffaqiyat.
    param([string]$DataDir, [string]$Papka)
    try {
        $d = [System.IO.Path]::Combine($DataDir, "dastur_$(Get-Date -Format 'yyyyMMddHHmmssfff')")
        $null = [System.IO.Directory]::CreateDirectory($d)
        foreach ($f in "NAZORAT.bat", "nazorat.ps1", "yukla.ps1", "xavfsizlik.psm1", "cpu.psm1", "diagnostika.psm1", "native.cs", "cpuid.cs") {
            $src = [System.IO.Path]::Combine($Papka, $f); $dst = [System.IO.Path]::Combine($d, $f)
            [System.IO.File]::Copy($src, $dst, $false)
            if ((Get-Sha256 $src) -ne (Get-Sha256 $dst)) { return "Nusxa mos emas: $f" }
        }
        # Jurnallar (fayl nomlari bor) boshqa foydalanuvchilarga ochilmaydi; nazorat fayllari va holat ochiladi
        Grant-Oqish $d "(OI)(CI)RX"
        $holat = [System.IO.Path]::Combine($DataDir, "holat.txt")
        if (-not (Test-Path -LiteralPath $holat)) { [System.IO.File]::WriteAllText($holat, "") }
        Grant-Oqish $holat "R"
        $cmd = "`"$([System.IO.Path]::Combine($d, 'NAZORAT.bat'))`""
        if ($cmd.Length -gt 260) { return "RunOnce buyrug'i 260 belgidan uzun" }
        $kalit = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce"
        $null = New-ItemProperty -Path $kalit -Name "!YangilashV61" -Value $cmd -PropertyType String -Force -ErrorAction Stop
        if ((Get-ItemProperty -Path $kalit -ErrorAction Stop)."!YangilashV61" -ne $cmd) { return "RunOnce qiymati qayta o'qishda mos emas" }
        return ""
    } catch { return $_.Exception.Message }
}

function Get-OxirgiYuklash {
    try { return [System.Management.ManagementDateTimeConverter]::ToDateTime((Get-WmiObject Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime).ToUniversalTime().Ticks }
    catch { return [long]0 }
}

function Test-SetupIshlayapti { return (@(Get-Process -Name setupprep, setuphost -ErrorAction SilentlyContinue).Count -gt 0) }

function Start-SetupOrnatish {
    param([string]$Setup, [string]$Argumentlar, [int]$Kutish = 20)
    if (Test-SetupIshlayapti) { throw "Windows Setup allaqachon ishlayapti: ikkinchi marta boshlanmaydi." }
    $p = Start-Process -FilePath $Setup -ArgumentList $Argumentlar -PassThru -ErrorAction Stop
    # Handle oldindan olinmasa, Start-Process -PassThru da ExitCode bo'sh qoladi
    $null = $p.Handle
    if (-not $p.WaitForExit($Kutish * 1000)) { return }
    if ($p.ExitCode -ne 0) { throw ("setup.exe darhol yopildi, kod 0x{0:X8}" -f $p.ExitCode) }
    # Kod 0, lekin o'rnatuvchi jarayoni qolmagan bo'lsa ham boshlanmagan hisoblanadi
    # Bola jarayon bir necha soniya kechikib paydo bo'lishi mumkin
    for ($k = 0; $k -lt 10 -and -not (Test-SetupIshlayapti); $k++) { Start-Sleep -Milliseconds 500 }
    if (-not (Test-SetupIshlayapti)) { throw "setup.exe darhol yopildi (kod 0), o'rnatuvchi jarayoni topilmadi." }
}

function New-Muhit {
    $script:Data = Initialize-DataDir
    $M = @{ DataDir = $script:Data }
    $M.Yoz = { param($t, $r) if ($r) { Write-Host $t -ForegroundColor $r } else { Write-Host $t } }
    $M.Sora = { param($s) Read-Host $s }
    $M.Tizim = { Get-Tizim }
    $M.Papkalar = { Get-FoydalanuvchiPapkalari }
    $M.Bekor = {
        try { while ([Console]::KeyAvailable) { if ([Console]::ReadKey($true).Key -eq "Q") { return $true } } } catch { }
        return $false
    }
    $M.DiskTekshir = {
        param($disk, $manba)
        $x = Get-DiskXatosi -Disk $disk -Manbalar $manba -TizimHarf $env:SystemDrive -Raqamlar { param($h) Get-DiskRaqamlari $h } -Virtual {
            param($n) Test-VirtualDisk $n }
        if ($x) { return $x }
        $fs = (New-Object System.IO.DriveInfo($disk.Substring(0, 1))).DriveFormat
        if ("NTFS", "exFAT" -notcontains $fs) { return "Zaxira diski $fs formatida. NTFS yoki exFAT kerak. Dastur diskni FORMATLAMAYDI." }
        return ""
    }
    $M.Ulash = { param($iso) Open-Iso $iso $script:Data }
    $M.Uzish = { param($iso) $null = Dismount-DiskImage -ImagePath $iso -ErrorAction Stop }
    $M.Imzo = { param($media) Test-Imzo $media }
    $M.TizimObrazi = { try { Start-Process sdclt.exe } catch { Write-Host "Oyna ochilmadi. Boshqaruv panelidan oching." } }
    $M.DasturPapka = $script:Papka
    $M.BitLocker = { Get-BitLockerHolati }
    $M.Nazorat = { Register-Nazorat $script:Data $script:Papka }
    $M.Yuklash = { Get-OxirgiYuklash }
    $M.SetupIshlayapti = { Test-SetupIshlayapti }
    $M.Batareya = {
        # So'rov xatosi "quvvatda" deb hisoblanmaydi
        try { $b = @(Get-WmiObject Win32_Battery -ErrorAction Stop) }
        catch { Write-Warning "Quvvat holati o'qilmadi: $($_.Exception.Message)"; return $true }
        return (@($b | Where-Object { $_.BatteryStatus -eq 1 -or $_.BatteryStatus -eq 4 -or $_.BatteryStatus -eq 5 }).Count -gt 0)
    }
    $M.BoshqaFoydalanuvchi = {
        try {
            $u = (Get-WmiObject Win32_ComputerSystem -ErrorAction Stop).UserName
            if ($u -and $u -ne [Security.Principal.WindowsIdentity]::GetCurrent().Name) { return $u }
        } catch { Write-Warning "Tizimga kirgan foydalanuvchi aniqlanmadi: $($_.Exception.Message)" }
        return ""
    }
    $M.Skan = { param($setup, $a) $p = Start-Process -FilePath $setup -ArgumentList $a -Wait -PassThru; if ($null -eq $p.ExitCode) { "UNKNOWN" } else { "{0:X8}" -f $p.ExitCode } }
    $M.Ornat = { param($setup, $a) Start-SetupOrnatish $setup $a }
    return $M
}

Export-ModuleMember -Function Test-VirtualDisk, Get-BitLockerHolati, Register-Nazorat, Get-OxirgiYuklash, Test-SetupIshlayapti, Start-SetupOrnatish, New-Muhit, Get-DiskRaqamlari, Get-FoydalanuvchiPapkalari, Initialize-DataDir, Open-Iso, Test-Imzo

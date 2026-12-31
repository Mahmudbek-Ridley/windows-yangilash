# Asosiy jarayon. Windowsga bog'liq amallar $M (muhit) orqali chaqiriladi,
# shuning uchun butun oqim sinovda soxta muhit bilan tekshiriladi. PowerShell 2.0+

function Get-SkanIzohi([string]$Kod) {
    $j = @{
        "C1900210" = "muammo topilmadi"
        "C1900208" = "mos kelmaydigan dastur yoki drayver bor"
        "C1900204" = "fayl va dasturlarni saqlash rejimi mumkin emas (nashr, til yoki arxitektura)"
        "C1900200" = "kompyuter minimal talablarga mos emas"
        "C190020E" = "diskda joy yetmaydi"
        "80070070" = "diskda joy yetmaydi"
        "C1900101" = "drayver xatosi"
        "C1900107" = "oldingi urinish tozalanmagan yoki qayta yuklash kutilmoqda"
    }
    if ($j.ContainsKey($Kod)) { return $j[$Kod] }
    return "noma'lum natija"
}

function Get-DiskXatosi {
    # Zaxira diski manbalardan boshqa JISMONIY diskda bo'lishi shart. Bo'sh matn = yaroqli.
    param([string]$Disk, [string[]]$Manbalar, [string]$TizimHarf, [scriptblock]$Raqamlar, [scriptblock]$Virtual)
    if ($Disk -notmatch '^[A-Za-z]:\\$') { return "Faqat disk ildizini kiriting (masalan E:\)." }
    $dn = @(& $Raqamlar $Disk.Substring(0, 2).ToUpper())
    if ($dn.Count -eq 0) { return "Zaxira diski jismoniy diskka bog'lanmadi (tarmoq yoki subst disk mumkin emas)." }
    foreach ($n in $dn) { if (& $Virtual $n) { return "Zaxira diski virtual disk (VHD). Haqiqiy tashqi disk kerak." } }
    foreach ($m in @($TizimHarf) + @($Manbalar)) {
        if ($m -notmatch '^[A-Za-z]:') { return "Manba mahalliy diskda bo'lsin: $m" }
        $sn = @(& $Raqamlar $m.Substring(0, 2).ToUpper())
        if ($sn.Count -eq 0) { return "Manba diski aniqlanmadi: $m" }
        foreach ($n in $dn) { if ($sn -contains $n) { return "Zaxira diski $m bilan BIR jismoniy diskda." } }
    }
    return ""
}

function Get-BitLockerXulosa {
    # "O'CHIQ", "YOQILGAN" yoki "UNKNOWN". Bitta disk noma'lum bo'lsa ham UNKNOWN.
    param($H)
    if (-not $H -or $H.Holat -ne "OK") { return "UNKNOWN" }
    $d = @($H.Disklar | Where-Object { $_ })
    if ($d.Count -eq 0) { return "UNKNOWN" }
    $yoq = $false
    foreach ($x in $d) {
        if ($null -eq $x.Himoya -or $null -eq $x.Shifr -or (0, 1 -notcontains $x.Himoya)) { return "UNKNOWN" }
        if ($x.Himoya -eq 1 -or $x.Shifr -ne 0) { $yoq = $true }
    }
    if ($yoq) { return "YOQILGAN" }
    return "O'CHIQ"
}

function Get-ShifrlanganDisklar($H) {
    foreach ($x in @($H.Disklar | Where-Object { $_ })) { if ($x.Himoya -eq 1 -or $x.Shifr -ne 0) { $x } }
}

function Get-BitLockerIz($H) {
    # Holat "surati": himoya, shifrlash yoki kalit himoyachilari o'zgarsa farq qiladi. Jurnalga YOZILMAYDI.
    if ((Get-BitLockerXulosa $H) -eq "UNKNOWN") { return "UNKNOWN" }
    $q = @(foreach ($x in @($H.Disklar | Where-Object { $_ })) { "$($x.Disk)|$($x.Himoya)|$($x.Shifr)|$(@($x.KalitIdlar | Where-Object { $_ } | Sort-Object) -join ',')" })
    return (@($q | Sort-Object) -join ';')
}

function Show-BitLocker($M, $H) {
    Write-M $M "BitLocker (har bir disk): $(Get-BitLockerXulosa $H)" "Yellow"
    if ($H.Xato) { Write-M $M "  Sabab: $($H.Xato)" "Yellow"; Write-J $M "BitLocker o'qilmadi: $($H.Xato)" }
    foreach ($x in @($H.Disklar | Where-Object { $_ })) {
        $hm = "UNKNOWN"; if ($x.Himoya -eq 0) { $hm = "o'chiq" } elseif ($x.Himoya -eq 1) { $hm = "yoqilgan" }
        $c = "UNKNOWN"; if ($null -ne $x.Shifr) { if ($x.Shifr -eq 0) { $c = "shifrlanmagan" } else { $c = "shifrlangan yoki jarayonda" } }
        Write-M $M "  $($x.Disk): himoya $hm; $c"
    }
}

function Confirm-TiklashKaliti($M, $H) {
    # Kalit so'ralmaydi va saqlanmaydi: faqat uning Identifier boshlanishi solishtiriladi.
    $ok = @()
    foreach ($x in @(Get-ShifrlanganDisklar $H)) {
        $idlar = @($x.KalitIdlar | Where-Object { $_ })
        if ($idlar.Count -eq 0) { Stop-Yangilash "$($x.Disk): Recovery Key himoyachisi yo'q. BitLocker sozlamalarida yarating va boshqa diskka saqlang." }
        $j = (Read-Matn $M "$($x.Disk): saqlangan Recovery Key faylidagi Identifier ning dastlabki 8 belgisi (kalitning O'ZINI yozmang)").Trim('{', '}').ToUpper()
        $mos = $false
        foreach ($id in $idlar) { if ($j.Length -ge 8 -and "$id".Trim('{', '}').ToUpper().StartsWith($j.Substring(0, 8))) { $mos = $true } }
        if (-not $mos) { Stop-Yangilash "$($x.Disk): Identifier mos emas. To'g'ri Recovery Key ni toping yoki qayta saqlang." }
        $ok += $x.Disk
    }
    return $ok
}

function Get-Tayyorlik {
    # O'rnatishdan oldingi yakuniy ro'yxat. Har biri Ok bo'lmasa o'rnatilmaydi.
    param($Moslik, [string[]]$MediaXato, [string]$XeshXato, $Zaxira, [string[]]$Farq, [string]$SkanKodi, [bool]$Batareyada, $BitLocker, [string[]]$KalitTasdiq)
    function B($nom, $ok, $izoh) { New-Object PSObject -Property @{ Nom = $nom; Ok = [bool]$ok; Izoh = "$izoh" } }
    B "Kompyuter mosligi" ($Moslik.MaqsadNatija -eq "MOS" -and $Moslik.Maqsad) "$($Moslik.MaqsadNatija) $(@($Moslik.Toskinlar | Where-Object { $_ }) -join '; ')"
    B "ISO SHA-256" (-not $XeshXato) $XeshXato
    $mx = @($MediaXato | Where-Object { $_ })
    B "ISO mosligi va imzo" ($mx.Count -eq 0) ($mx -join "; ")
    B "Zaxira to'liq (SHA-256)" ($Zaxira -and $Zaxira.Ok) $(if ($Zaxira) { @($Zaxira.Xatolar | Select-Object -First 3) -join "; " } else { "zaxira yo'q" })
    $fq = @($Farq | Where-Object { $_ })
    B "Zaxira dolzarb" ($fq.Count -eq 0) $(if ($fq.Count) { "$($fq.Count) ta farq, masalan: $($fq[0])" })
    B "Microsoft Compatibility Scan" ($SkanKodi -eq "C1900210") "0x$SkanKodi - $(Get-SkanIzohi $SkanKodi)"
    $bx = Get-BitLockerXulosa $BitLocker
    $bok = ($bx -eq "O'CHIQ")
    if ($bx -eq "YOQILGAN") { $bok = (@(Get-ShifrlanganDisklar $BitLocker | Where-Object { @($KalitTasdiq) -notcontains $_.Disk }).Count -eq 0) }
    B "BitLocker" $bok "holat: $bx; Recovery Key tasdiqlanmagan yoki holat noma'lum"
    B "Quvvat manbai" (-not $Batareyada) $(if ($Batareyada) { "noutbukni quvvatga ulang (yoki quvvat holati aniqlanmadi)" })
}

function Stop-Yangilash($Sabab) { throw "STOP:$Sabab" }
function Write-M($M, $Matn, $Rang) { & $M.Yoz $Matn $Rang; }
function Write-J($M, $Matn) { Write-Jurnal (Join-Path $M.DataDir "jurnal.txt") $Matn }
function Read-Matn($M, $Savol) { return "$(& $M.Sora $Savol)".Trim().Trim('"') }
function Test-Ha($M, $Savol) { return ((Read-Matn $M "$Savol (ha/yoq)") -eq "ha") }

function Show-Royxat($M, $Sarlavha, $x) {
    $x = @($x | Where-Object { $_ })
    foreach ($e in $x) { Write-J $M "$Sarlavha`: $e" }
    foreach ($e in @($x | Select-Object -First 15)) { Write-M $M "  $e" "Red" }
    if ($x.Count -gt 15) { Write-M $M "  ... jami $($x.Count) ta, to'liq ro'yxat jurnalda." "Red" }
}

function Show-Hisobot($M, $qatorlar) {
    foreach ($q in $qatorlar) { Write-M $M $q.Matn (@{ "HA" = "Green"; "?" = "Yellow"; "YOQ" = "Red" }[$q.Holat]) }
}

function Show-Qamrov($M, [string[]]$Manbalar) {
    $yoq = @()
    if ($env:USERPROFILE) {
        foreach ($n in "AppData", "Favorites", "Contacts", "Saved Games", "Links", "Searches", "OneDrive") {
            $p = [System.IO.Path]::Combine($env:USERPROFILE, $n)
            if (-not (Test-Path -LiteralPath $p -PathType Container)) { continue }
            $bor = $false
            foreach ($manbaYoli in @($Manbalar | Where-Object { $_ })) { if (Test-Ichida $p $manbaYoli) { $bor = $true } }
            if (-not $bor) { $yoq += $n }
        }
    }
    $x = "Zaxiraga KIRMAYDI: ACL (fayl ruxsatlari) va egalik, qo'shimcha oqimlar, bo'sh papkalar"
    if ($yoq.Count -gt 0) { $x += "; maxsus papkalar: $($yoq -join ', ')" }
    Write-M $M "DIQQAT: $x." "Yellow"
    Write-J $M $x
}

function Invoke-ZaxiraBosqichi($M) {
    Write-M $M "`n=== 4. ZAXIRA (majburiy) ===`n1 - yangi zaxira olish   2 - mavjud zaxirani tekshirish   0 - chiqish" "Cyan"
    $tanlov = Read-Matn $M "Tanlang"
    if ($tanlov -eq "1") {
        $manba = @(& $M.Papkalar)
        Write-M $M "Nusxalanadigan papkalar:" "Yellow"
        foreach ($p in $manba) { Write-M $M "  $p" }
        Write-M $M "Boshqa foydalanuvchilar, AppData, brauzer va dastur ma'lumotlari KIRMAYDI."
        while ($true) {
            $q = Read-Matn $M "Yana papka qo'shing (to'liq yo'l) yoki Enter"
            if (-not $q) { break }
            if ((Test-ToliqYol $q) -and (Test-Path -LiteralPath $q -PathType Container)) { $manba += $q } else { Write-M $M "Papka topilmadi (masalan D:\Ishlar)." "Red" }
        }
        if ($manba.Count -eq 0) { Stop-Yangilash "Zaxira uchun papka yo'q." }
        if ($M.BoshqaFoydalanuvchi) {
            # UAC da boshqa administrator paroli kiritilsa, papkalar O'SHA hisobniki bo'ladi
            $u = "$(& $M.BoshqaFoydalanuvchi)"
            if ($u) {
                Write-M $M "DIQQAT: tizimga '$u' kirgan, dastur esa boshqa hisobda ishlayapti. Uning papkalari ro'yxatga AVTOMATIK KIRMAYDI." "Red"
                Write-J $M "Boshqa foydalanuvchi: $u"
                if (-not (Test-Ha $M "Shu foydalanuvchining papkalarini ham ro'yxatga kiritdingizmi?")) { Stop-Yangilash "'$u' papkalarini to'liq yo'l bilan qo'shib, qayta boshlang." }
            }
        }
        if (-not (Test-Ha $M "Barcha muhim fayllaringiz shu ro'yxatdami?")) { Stop-Yangilash "Ro'yxatni to'ldirib qayta boshlang." }
        $disk = Read-Matn $M "Tashqi disk (masalan E:\)"
        if ($disk -match '^[A-Za-z]:?$') { $disk = $disk.Substring(0, 1) + ":\" }
        $x = & $M.DiskTekshir $disk $manba
        if ($x) { Stop-Yangilash $x }
        $dest = [System.IO.Path]::Combine($disk, "Zaxira_$($env:COMPUTERNAME)_$(Get-Date -Format 'yyyyMMdd_HHmmss')")
        $zj = Join-Path $M.DataDir "zaxira_$(Get-Date -Format 'yyyyMMdd_HHmmss').txt"
        Write-M $M "Har bir fayl natijasi: $zj"
        $r = New-Zaxira -Manbalar $manba -Manzil $dest -Bekor $M.Bekor -Jurnal $zj
        if (-not $r.Ok) { Show-Royxat $M "Zaxira" $r.Xatolar; Stop-Yangilash "Zaxira to'liq emas. Yangilash davom etmaydi." }
        Write-J $M "Zaxira yaratildi: $($r.Papka), $($r.Soni) fayl"
        $papka = $r.Papka
    } elseif ($tanlov -eq "2") {
        $papka = Read-Matn $M "Zaxira papkasi (ichida manifest.tsv bor)"
        if (-not $papka) { Stop-Yangilash "Papka kiritilmadi." }
    } else { Stop-Yangilash "Zaxirasiz yangilash mumkin emas." }

    Write-M $M "Zaxira qayta tekshirilmoqda..."
    $t = Test-Zaxira $papka -Bekor $M.Bekor
    if (-not $t.Ok) { Show-Royxat $M "Zaxira" $t.Xatolar; Stop-Yangilash "Zaxira yaroqsiz." }
    if ($t.Kompyuter -ne "$env:COMPUTERNAME") { Stop-Yangilash "Bu zaxira boshqa kompyuterniki: $($t.Kompyuter)" }
    if (([DateTime]::UtcNow - $t.Vaqt).TotalHours -gt 24) { Stop-Yangilash "Zaxira 24 soatdan eski. Yangisini oling." }
    if ($tanlov -eq "2") {
        $x = & $M.DiskTekshir ([System.IO.Path]::GetPathRoot($papka)) $t.Manbalar
        if ($x) { Stop-Yangilash $x }
        foreach ($p in $t.Manbalar) { Write-M $M "  $p" }
        if (-not (Test-Ha $M "Shu papkalar yetarlimi?")) { Stop-Yangilash "Yangi zaxira oling." }
    }
    Write-M $M "Manba fayllar SHA-256 bilan solishtirilmoqda..."
    $farq = @(Get-ZaxiraFarqi $t)
    if ($farq.Count -gt 0) { Show-Royxat $M "Farq" $farq; Stop-Yangilash "Manba fayllar zaxiradan keyin o'zgargan. Dasturlarni yopib, yangi zaxira oling." }
    Write-M $M "Zaxira to'liq va tekshirilgan: $papka" "Green"
    Show-Qamrov $M $t.Manbalar
    return $papka
}

function Invoke-Oqim($M, $Holat) {
    $old = Get-Holat (Join-Path $M.DataDir "holat.txt")
    if ($old) {
        $os = & $M.Tizim
        $baho = Get-HolatBaho $old $os.Build $os.Tahrir (& $M.Yuklash) (& $M.SetupIshlayapti)
        Write-J $M "Oldingi yangilash holati: $baho"
        Write-M $M "Oldingi yangilash urinishi: $baho" "Yellow"
        if ($baho -eq "JARAYONDA") { Stop-Yangilash "Windows Setup hozir ishlayapti." }
        if ($baho -eq "QAYTA YUKLANMAGAN") { Stop-Yangilash "O'rnatish boshlangan, kompyuter hali qayta yuklanmagan. Avval qayta yuklang, keyin NAZORAT.bat." }
        if ($baho -ne "MUVAFFAQIYAT" -and -not (Test-Ha $M "Oldingi urinish muvaffaqiyatli emas. NAZORAT va jurnallarni ko'rdingizmi?")) { Stop-Yangilash "Avval oldingi urinishni tekshiring." }
    }
    Write-M $M "Kompyuter tekshirilmoqda..."
    $i = & $M.Tizim
    $mos = Get-Moslik $i
    $h = @(Get-Hisobot $i $mos)
    Show-Hisobot $M $h
    $f = Join-Path $M.DataDir "diagnostika_$(Get-Date -Format 'yyyyMMdd_HHmmss').txt"
    try {
        [System.IO.File]::WriteAllLines($f, [string[]]@($h | ForEach-Object { $_.Matn }), [System.Text.Encoding]::UTF8)
        Write-M $M "Hisobot: $f"
    } catch { Write-M $M "Hisobot faylga yozilmadi: $($_.Exception.Message)" "Yellow" }

    $bl = & $M.BitLocker
    Show-BitLocker $M $bl
    if (-not $mos.Maqsad -or $mos.MaqsadNatija -ne "MOS" -or @($mos.Toskinlar | Where-Object { $_ }).Count -gt 0) {
        Write-M $M "`nWindows o'rnatish taklif qilinmaydi. Sabablar yuqorida." "Red"
        foreach ($x in @($mos.Toskinlar | Where-Object { $_ })) { Write-J $M "To'siq: $x" }
        if (-not $i.Admin) { Write-M $M "Dastur administratorsiz ishlayapti: TPM va BitLocker aniqlanmaydi." "Yellow" }
        if (Test-Ha $M "Fayllaringizni baribir zaxiralaysizmi? (Windows o'zgarmaydi)") { $null = Invoke-ZaxiraBosqichi $M }
        Stop-Yangilash "Yangilash taklif qilinmaydi (moslik: $($mos.MaqsadNatija))."
    }
    if (-not $i.Admin) { Stop-Yangilash "YANGILASH.bat ni administrator sifatida ishga tushiring." }
    $maqsad = $mos.Maqsad
    if ($maqsad -eq "Windows10") {
        Write-M $M "`nYo'l: Windows 7 SP1 -> Windows 10" "Green"
        Write-M $M "DIQQAT: Windows 10 ni qo'llab-quvvatlash 2025-10-14 da tugagan. Faollashtirish (litsenziya) kafolatlanmaydi." "Yellow"
    } else { Write-M $M "`nRasmiy yo'l: Windows 10 -> Windows 11" "Green" }
    if (-not (Test-Ha $M "Davom etamizmi? (hozircha hech narsa o'rnatilmaydi)")) { Stop-Yangilash "Foydalanuvchi bekor qildi." }
    if ((Get-BitLockerXulosa $bl) -eq "UNKNOWN") { Stop-Yangilash "BitLocker holati UNKNOWN. Yangilash boshlanmaydi (manage-bde -status bilan tekshiring)." }

    Write-M $M "`n=== 3. ISO ===" "Cyan"
    $iso = Read-Matn $M "Rasmiy $maqsad ISO faylining to'liq yo'li (til: $($i.Til), nashr: $($i.Tahrir))"
    if ($iso -notmatch '\.iso$' -or -not (Test-ToliqYol $iso) -or -not (Test-Path -LiteralPath $iso -PathType Leaf)) { Stop-Yangilash "ISO fayl topilmadi: $iso" }
    $xesh = Read-Matn $M "Microsoft sahifasidagi SHA-256"
    Write-M $M "SHA-256 hisoblanmoqda, kuting..."
    $sabab = Test-Xesh $iso $xesh
    if ($sabab) { Stop-Yangilash $sabab }
    Write-J $M "ISO xeshi mos: $iso"

    $media = & $M.Ulash $iso
    # Uzish belgisi tekshiruvdan OLDIN: ulanib, harf berilmagan ISO ham uzilsin
    $Holat.Ulandi = $media.Ulandi
    $Holat.Iso = $iso
    if (-not $media.Papka -and $media.Qolda -and $maqsad -eq "Windows10") {
        Write-M $M "Windows 7 ISO ni o'zi ulay olmaydi. Shu ISO ni virtual disk dasturida oching yoki arxivator bilan bo'sh papkaga chiqaring." "Yellow"
        Write-M $M "DIQQAT: SHA-256 faqat ISO faylini tekshirdi; ochilgan papka ichi u bilan solishtirilmaydi (setup.exe imzosi tekshiriladi)." "Red"
        $p = Read-Matn $M "ISO ochilgan disk yoki papka (masalan F:\)"
        if ($p -match '^[A-Za-z]:?$') { $p = $p.Substring(0, 1) + ":\" }
        if (-not (Test-ToliqYol $p) -or -not (Test-Path -LiteralPath $p -PathType Container)) { Stop-Yangilash "Papka topilmadi: $p" }
        if (-not (Test-Ha $M "Bu papka aynan shu ISO dan ochilganiga ishonchingiz komilmi?")) { Stop-Yangilash "Tasdiqlanmadi." }
        Write-J $M "ISO qo'lda ochilgan papka: $p"
        $media.Papka = $p
    }
    if (-not $media.Papka) { Stop-Yangilash "ISO ochilmadi: $($media.Xato)" }
    $mm = Get-MediaMalumot $media.Papka
    if (@($mm.Xatolar).Count -gt 0) { Stop-Yangilash (@($mm.Xatolar) -join "; ") }
    foreach ($r in $mm.Rasmlar) { Write-M $M "  [$($r.Index)] $($r.Tahrir), build $($r.Build), $($r.Arch), $(@($r.Tillar) -join ',')" }
    $mx = @(Test-MediaMoslik $mm $i $maqsad)
    $mx += @(& $M.Imzo $media.Papka)
    $mx = @($mx | Where-Object { $_ })
    if ($mx.Count -gt 0) { Stop-Yangilash ($mx -join "; ") }
    Write-M $M "ISO mos, setup.exe imzosi tasdiqlandi." "Green"

    $zaxira = Invoke-ZaxiraBosqichi $M
    Write-M $M "Zaxira faqat tanlangan papkalarni qamraydi, Windows va dasturlarni EMAS. Tizim obrazini ham oling." "Yellow"
    if (Test-Ha $M "Windows zaxira oynasi ochilsinmi?") { & $M.TizimObrazi; $null = & $M.Sora "Tugagach Enter" }
    $blK = & $M.BitLocker
    $kalit = @(Confirm-TiklashKaliti $M $blK)
    $blIz = Get-BitLockerIz $blK

    Write-M $M "`n=== 5. MICROSOFT MOSLIK TEKSHIRUVI ===" "Cyan"
    $eula = ""
    if ($maqsad -eq "Windows11") {
        if (-not (Test-Ha $M "Windows 11 litsenziya shartlarini (EULA) o'qib, qabul qilasizmi?")) { Stop-Yangilash "EULA qabul qilinmadi." }
        $eula = " /eula accept"
    }
    if (-not (Test-Ha $M "Moslik tekshiruvi boshlansinmi? (tizim diskida vaqtinchalik fayllar yaratiladi)")) { Stop-Yangilash "Foydalanuvchi bekor qildi." }
    $kod = "$(& $M.Skan $mm.Setup "/auto upgrade /quiet /compat scanonly$eula")"
    Write-J $M "Moslik kodi 0x$kod"
    if ($kod -ne "C1900210") { Stop-Yangilash "Compatibility Scan o'tmadi: 0x$kod - $(Get-SkanIzohi $kod). Jurnal: `$WINDOWS.~BT\Sources\Panther" }

    Write-M $M "`n=== 6. YAKUNIY QAYTA TEKSHIRUV ===" "Cyan"
    $i2 = & $M.Tizim
    $mos2 = Get-Moslik $i2
    $mm2 = Get-MediaMalumot $media.Papka
    $mx2 = @($mm2.Xatolar) + @(Test-MediaMoslik $mm2 $i2 $maqsad) + @(& $M.Imzo $media.Papka)
    $xesh2 = Test-Xesh $iso $xesh
    $t2 = Test-Zaxira $zaxira -Bekor $M.Bekor
    $farq = @(Get-ZaxiraFarqi $t2)
    $tay = @(Get-Tayyorlik -Moslik $mos2 -MediaXato $mx2 -XeshXato $xesh2 -Zaxira $t2 -Farq $farq -SkanKodi $kod -Batareyada ([bool](& $M.Batareya)) -BitLocker (& $M.BitLocker) -KalitTasdiq $kalit)
    foreach ($x in $tay) {
        if ($x.Ok) { Write-M $M "  [HA]  $($x.Nom)" "Green" } else { Write-M $M "  [YOQ] $($x.Nom): $($x.Izoh)" "Red"; Write-J $M "Tayyor emas: $($x.Nom): $($x.Izoh)" }
    }
    if (@($tay | Where-Object { -not $_.Ok }).Count -gt 0) { Stop-Yangilash "Yangilashga tayyor emas." }

    Write-M $M "`nOGOHLANTIRISH: endi Windows o'zgartiriladi. O'rnatuvchi 'fayllar va dasturlarni saqlash' rejimida (/auto upgrade) o'zi davom etadi, kompyuter bir necha marta qayta yonadi." "Red"
    if ((Read-Matn $M "Boshlash uchun ORNAT deb yozing") -cne "ORNAT") { Stop-Yangilash "Tasdiqlanmadi. Hech narsa o'rnatilmadi." }
    # Tasdiq kutilgan vaqtda holat o'zgargan bo'lishi mumkin
    $bl3 = & $M.BitLocker
    if ((Get-BitLockerXulosa $bl3) -eq "UNKNOWN") { Stop-Yangilash "BitLocker holati endi UNKNOWN. Hech narsa o'rnatilmadi." }
    if (@(Get-ShifrlanganDisklar $bl3 | Where-Object { @($kalit) -notcontains $_.Disk }).Count -gt 0) { Stop-Yangilash "Yangi shifrlangan disk paydo bo'ldi: Recovery Key tasdiqlanmagan." }
    if ((Get-BitLockerIz $bl3) -ne $blIz) { Stop-Yangilash "BitLocker holati tasdiqdan keyin o'zgardi. Hech narsa o'rnatilmadi." }
    # ORNAT savoli uzoq kutgan bo'lishi mumkin: talablar, media va zaxira yana tekshiriladi
    $mos3 = Get-Moslik (& $M.Tizim)
    if ($mos3.MaqsadNatija -ne "MOS" -or $mos3.Maqsad -ne $maqsad) { Stop-Yangilash "Kompyuter holati o'zgardi (moslik: $($mos3.MaqsadNatija)). Hech narsa o'rnatilmadi." }
    if (-not (Test-Path -LiteralPath $mm.Setup)) { Stop-Yangilash "ISO uzilgan: setup.exe topilmadi." }
    if (-not (Test-Path -LiteralPath ([System.IO.Path]::Combine($zaxira, "manifest.tsv")))) { Stop-Yangilash "Zaxira diski uzilgan. Hech narsa o'rnatilmadi." }
    $farq3 = @(Get-ZaxiraFarqi $t2 -Tez)
    if ($farq3.Count -gt 0) { Show-Royxat $M "Farq" $farq3; Stop-Yangilash "Fayllar zaxiradan keyin o'zgardi. Hech narsa o'rnatilmadi." }
    if ([bool](& $M.Batareya)) { Stop-Yangilash "Quvvat manbai uzilgan yoki holati aniqlanmadi. Hech narsa o'rnatilmadi." }
    $holatFayl = Join-Path $M.DataDir "holat.txt"
    # Windows 7 -> 10 da nashr nomi qonuniy o'zgaradi (masalan HomePremium -> Core): kutilgan nashr saqlanadi
    $tahrirK = $i.Tahrir
    if ($maqsad -eq "Windows10") { $tahrirK = @(Get-MosTahrirlar $i.Tahrir)[0] }
    $h = @{ bosqich = "ornatish"; maqsad = $maqsad; build = $i.Build; tahrir = $tahrirK; vaqt = [DateTime]::UtcNow.Ticks; zaxira = $zaxira; dastur = $M.DasturPapka; runonce = "yoq" }
    $x = "$(& $M.Nazorat)"
    if ($x) {
        Write-J $M "RunOnce xatosi: $x"
        Write-M $M "Avtomatik nazorat o'rnatilmadi: $x" "Red"
        if (-not (Test-Ha $M "Qayta yuklangach NAZORAT.bat ni QO'LDA ishga tushirasizmi va davom etamizmi?")) { Stop-Yangilash "RunOnce o'rnatilmadi." }
    } else { $h.runonce = "ha" }
    Write-M $M "Qayta yuklangach nazorat oynasi chiqmasa: shu dastur papkasidagi NAZORAT.bat ni qo'lda oching ($($M.DasturPapka))." "Yellow"
    Set-Holat $holatFayl $h
    try { & $M.Ornat $mm.Setup "/auto upgrade$eula" }
    catch {
        $h.bosqich = "xato"
        Set-Holat $holatFayl $h
        throw
    }
    $Holat.Boshlandi = $true
    Write-J $M "O'rnatuvchi ishga tushirildi: $maqsad, eski build $($i.Build)"
    Write-M $M "O'rnatuvchi ochildi. Bu hali MUVAFFAQIYAT EMAS. Qayta yuklangach NAZORAT.bat natijasini ko'ring." "Yellow"
}

function Start-Yangilash {
    # 0 = o'rnatuvchi ishga tushdi; 1 = xavfsiz to'xtadi.
    param($M)
    $holat = @{ Ulandi = $false; Iso = ""; Boshlandi = $false }
    try {
        $null = Invoke-Oqim $M $holat
        return 0
    } catch {
        $x = "$($_.Exception.Message)"
        if ($x.StartsWith("STOP:")) { $x = "TO'XTADI: " + $x.Substring(5) }
        else { $x = "KUTILMAGAN XATO: $x $($_.InvocationInfo.PositionMessage)" }
        Write-J $M $x
        Write-M $M $x "Red"
        return 1
    } finally {
        if ($holat.Ulandi -and -not $holat.Boshlandi) {
            try { & $M.Uzish $holat.Iso } catch { Write-M $M "ISO uzilmadi: $($_.Exception.Message)" "Yellow" }
        }
    }
}

Export-ModuleMember -Function Get-SkanIzohi, Get-BitLockerXulosa, Get-BitLockerIz, Get-DiskXatosi, Get-Tayyorlik, Start-Yangilash

# Manba: learn.microsoft.com "Windows 11 supported Intel / AMD processors" sahifalari
# (Intel: seriyalar, sahifa 2025-10-30 da yangilangan; AMD: modellar). Ko'chirilgan: 2026-12.
# Xeon W-2400/2500/3400/3500 va 4-5 avlod Scalable: 25H2 Intel sahifasi.
# Natija: "HA", "YOQ" yoki "?" (noma'lum). PowerShell 2.0+

$script:Amd = @{
 "" = "3015e 3020e"
 "athlon" = "3000g 300ge 300u 320ge 7120e 7120u 7220e 7220u"
 "athlon gold" = "3150c 3150g 3150ge 3150u"
 "athlon silver" = "3050c 3050e 3050ge 3050u"
 "athlon gold pro" = "3125ge 3150g 3150ge 4150ge"
 "athlon pro" = "300ge 300u 3045b"
 "epyc" = "7252 7262 7272 7282 7302 7313 7343 7352 7402 7413 7443 7452 7453 7502 7513 7532 7542 7543 7552 7642 7643 7662 7663 7702 7713 7742 7763 7232p 72f3 7302p 7313p 73f3 7402p 7443p 74f3 7502p 7543p 75f3 7702p 7713p 7f32 7f52 7f72 7h12"
 "ryzen" = "z1"
 "ryzen embedded" = "r2312 r2314 r2514 r2544 v2516 v2546 v2718 v2748"
 "ryzen 3" = "3100 4100 2300x 3200g 3200ge 3200u 3250c 3250u 3300u 3350u 4300g 4300ge 4300u 5125c 5300g 5300ge 5300u 5400u 5425c 5425u 7320e 7320u 7330u 7335u 7440u 5380u"
 "ryzen 3 pro" = "3200g 3200ge 3300u 4350g 4350ge 4450u 5350g 5350ge 5450u 5475u 7330u 4355g 4355ge"
 "ryzen 5" = "2600 3600 4500 5500 5600 7600 2500x 2600e 2600x 3350g 3350ge 3400g 3400ge 3450u 3500 3500c 3500u 3500x 3550h 3580u 3600x 3600xt 4500u 4600g 4600ge 4600h 4600hs 4600u 5300g 5300ge 5425u 5500u 5560u 5600g 5600ge 5600h 5600hs 5600u 5600x 5625c 5625u 6600h 6600hs 6600u 7520u 7530u 7535hs 7535u 7540u 7600x 7640hs 7640s 7640u 7645hx 7640h"
 "ryzen 5 pro" = "2600 3600 5645 3350g 3350ge 3400g 3400ge 3500u 4650g 4650ge 4650u 5475u 5650g 5650ge 5650hs 5650hx 5650u 5675u 5750g 5750ge 6650h 6650hs 6650u 7530u 7540u 7640u 4655g 4655ge"
 "ryzen 7" = "2700 5800 7700 2700e 2700x 3700c 3700u 3700x 3750h 3780u 3800x 3800xt 4700g 4700ge 4700u 4800h 4800hs 4800u 5700g 5700ge 5700u 5700x 5800h 5800hs 5800u 5800x 5800x3d 5825c 5825u 6800h 6800hs 6800u 6810u 7700x 7730u 7735hs 7735u 7736u 7745hx 7800x3d 7840h 7840hs 7840s 7840u"
 "ryzen 7 pro" = "2700 3700 5845 2700x 3700u 4750g 4750ge 4750u 5850hs 5850hx 5850u 5875u 6850h 6850hs 6850u 6860z 7730u 7840u"
 "ryzen 9" = "5900 7900 3900 3900x 3900xt 3950x 4900h 4900hs 5900hs 5900hx 5900x 5950x 5980hs 5980hx 6900hs 6900hx 6980hs 6980hx 7845hx 7900x 7900x3d 7940h 7940hs 7945hx 7950x 7950x3d"
 "ryzen 9 pro" = "3900 5945 6950h 6950hs"
 "ryzen threadripper pro" = "3945wx 3955wx 3975wx 3995wx 5945wx 5955wx 5965wx 5975wx 5995wx"
}

# Ixtiyoriy qo'shimcha ro'yxat: rasmiy sahifadan tasdiqlangan TO'LIQ protsessor nomlari (har qatorda bittadan)
$script:Qoshimcha = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) "cpu-qoshimcha.txt"

function Test-CpuQoshimcha([string]$Nomi, [string]$Fayl = $script:Qoshimcha) {
    $n = Get-TozaCpuNomi $Nomi
    if (-not $n -or -not (Test-Path -LiteralPath $Fayl)) { return $false }
    try { $qator = @([System.IO.File]::ReadAllLines($Fayl)) } catch { Write-Warning "cpu-qoshimcha.txt o'qilmadi: $($_.Exception.Message)"; return $false }
    foreach ($q in $qator) {
        $x = Get-TozaCpuNomi $q
        if ($x -and -not $x.StartsWith("#") -and $x -eq $n) { return $true }   # faqat aniq moslik
    }
    return $false
}

function Get-TozaCpuNomi([string]$Nomi) {
    $n = $Nomi -replace '\((R|TM|C)\)', '' -replace ([string][char]0x2122), '' -replace ([string][char]0x00AE), ''
    return (($n -replace '\s+', ' ').Trim())
}

function Get-IntelHolat([string]$n) {
    if ($n -match 'i7-7820HQ') { return "?" }   # faqat ayrim qurilmalar uchun istisno
    if ($n -match 'Core Ultra') { return "?" }  # sahifada nomma-nom ko'rsatilmagan
    if ($n -match 'Core ?2 ' -or $n -match 'Core i[3579] CPU ') { return "YOQ" }
    if ($n -match 'Core i([3579])-(\d{3,5})([A-Z]{0,3}\d?)') {
        $sinf = $matches[1]; $num = $matches[2]; $suf = "$($matches[3])"
        if ($num.Length -eq 3) { return "YOQ" }
        if ($num.Length -eq 5 -or $num.StartsWith("1")) { $gen = [int]$num.Substring(0, 2) } else { $gen = [int]$num.Substring(0, 1) }
        if ($gen -ge 8 -and $gen -le 14) { return "HA" }
        if ($gen -eq 7 -and $suf -match '^(X|XE)$' -and $sinf -ne "3" -and [int]$num -ge 7600) { return "HA" }  # Core 7000X
        if ($gen -le 7) { return "YOQ" }
        return "?"
    }
    if ($n -match 'Core m[357]-8\d{3}') { return "HA" }
    if ($n -match 'Core [357] 1\d\d[A-Z]{0,2}\b') { return "HA" }  # Core Processors (Series 1)
    if ($n -match 'Celeron') {
        if ($n -match 'Celeron (CPU )?(G49\d\d|G5\d{3}|G6\d{3}|J4\d{3}|N4\d{3}|N5\d{3}|4\d{3}U|5\d{3}U|6\d{3}|7\d{3})') { return "HA" }
        if ($n -match 'Celeron (CPU )?([NJ][123]\d{3}|G1\d{3}|G3\d{3}|[12]\d{3}U)') { return "YOQ" }
        return "?"
    }
    if ($n -match 'Pentium') {
        if ($n -match 'Pentium (Gold )?(CPU )?44[01]\d[UY]') { return "?" }  # 7-avlod: nom bo'yicha tasdiqlab bo'lmaydi
        if ($n -match 'Pentium Gold (G5\d{3}|G6\d{3}|G7\d{3}|[45]\d{3}[UY]|6\d{3}Y|6405U|7505|8505)') { return "HA" }
        if ($n -match 'Pentium Silver (CPU )?([JN]5\d{3}|N6\d{3})' -or $n -match 'Pentium 6805') { return "HA" }
        if ($n -match 'Pentium CPU (G[2-4]\d{3}|N3\d{3}|J[23]\d{3}|(?!44)\d{4}[UM])') { return "YOQ" }  # 44xxU: Gold 4000U bilan ajratib bo'lmaydi
        return "?"
    }
    if ($n -match 'Xeon') {
        if ($n -match 'E[357]-\d{4}') { return "YOQ" }
        if ($n -match 'Xeon w[3579]-(2[45]|3[45])\d\d') { return "HA" }  # W-2400/2500/3400/3500 CPUID nomi
        if ($n -match 'E-2[1-4]\d\d' -or $n -match 'W-(1[01]\d{3}M|1[23]\d\d|2[1245]\d\d|3[1345]\d\d)' -or $n -match 'D-(17|18|27|28)\d\d') { return "HA" }
        if ($n -match '(Bronze|Silver|Gold|Platinum) \d[12345]\d\d') { return "HA" }
        return "?"
    }
    return "?"
}

function Get-AmdHolat([string]$n) {
    $k = $n.ToLower()
    $brend = $null; $model = $null
    if ($k -match 'ryzen threadripper pro (\d{4}wx)') { $brend = "ryzen threadripper pro"; $model = $matches[1] }
    elseif ($k -match 'ryzen embedded ([rv]\d{4})') { $brend = "ryzen embedded"; $model = $matches[1] }
    elseif ($k -match 'ryzen ([3579])( pro)? (\d{4}[a-z0-9]*)') { $brend = "ryzen $($matches[1])$($matches[2])"; $model = $matches[3] }
    elseif ($k -match 'ryzen (z1)\b') { $brend = "ryzen"; $model = $matches[1] }
    elseif ($k -match 'athlon( gold| silver)?( pro)? (\d{3,4}[a-z]{0,2})') { $brend = "athlon$($matches[1])$($matches[2])"; $model = $matches[3] }
    elseif ($k -match 'epyc (\w{4,5})') { $brend = "epyc"; $model = $matches[1] }
    elseif ($k -match '\b(3015e|3020e)\b') { $brend = ""; $model = $matches[1] }
    if ($null -ne $brend -and $script:Amd.ContainsKey($brend)) {
        if (($script:Amd[$brend] -split ' ') -contains $model) { return "HA" }
    }
    # Aniq qo'llab-quvvatlanmaydigan eski avlodlar
    if ($k -match 'ryzen [3579]( pro)? 1\d{3}' -or $k -match 'ryzen [3579]( pro)? 2\d{3}(u|h|g|ge)\b') { return "YOQ" }
    if ($k -match 'amd (fx|phenom|turion|sempron)|amd a(4|6|8|10|12)[- ]|athlon(ii| ii| 64| x[24])|athlon 2\d\d(ge|g)\b') { return "YOQ" }
    return "?"
}

function Get-CpuRoyxat([string]$Nomi) {
    $n = Get-TozaCpuNomi $Nomi
    $r = "?"
    if ($n -match 'Intel') { $r = Get-IntelHolat $n }
    elseif ($n -match 'AMD') { $r = Get-AmdHolat $n }
    # Qo'shimcha ro'yxat faqat noma'lumni aniqlaydi; "YOQ" ni o'zgartirmaydi
    if ($r -eq "?" -and (Test-CpuQoshimcha $n)) { return "HA" }
    return $r
}

Export-ModuleMember -Function Get-CpuRoyxat, Get-TozaCpuNomi, Test-CpuQoshimcha

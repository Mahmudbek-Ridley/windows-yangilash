# Modullarni qat'iy tartibda yuklaydi va tekshiradi. PowerShell 2.0+
function Import-Yv6Modullar {
    param([string]$Papka, [string[]]$Nomlar)
    $kerak = @{
        "xavfsizlik" = "New-Zaxira", "Test-Zaxira", "Restore-Zaxira", "Get-HolatBaho"
        "cpu" = "Get-CpuRoyxat"
        "diagnostika" = "Get-Tizim", "Get-Moslik"
        "iso" = "Get-MediaMalumot", "Test-MediaMoslik"
        "ilova" = "Start-Yangilash"
        "platforma" = "New-Muhit"
    }
    # Import-Module [ ] belgilarini andoza deb o'qiydi: tushunarsiz xato o'rniga aniq sabab
    if ($Papka -match '[\[\]`]') { throw "Dastur papkasi yo'lida [ ] yoki `` belgisi bor: $Papka. Papkani boshqa joyga ko'chiring." }
    foreach ($n in $Nomlar) {
        $f = Join-Path $Papka "$n.psm1"
        if (-not (Test-Path -LiteralPath $f)) { throw "Modul fayli yo'q: $f" }
        try { Import-Module $f -Force -Global -ErrorAction Stop }
        catch { throw "Modul yuklanmadi: $n.psm1 - $($_.Exception.Message)" }
        foreach ($c in @($kerak[$n])) {
            if (-not (Get-Command $c -ErrorAction SilentlyContinue)) { throw "Modul to'liq emas: $n.psm1 ($c yo'q)" }
        }
    }
}

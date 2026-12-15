# BitFit installeren - VitAll IT
# Gebruik: open Terminal en plak deze regel:
#   [Net.ServicePointManager]::SecurityProtocol='Tls12'; irm https://raw.githubusercontent.com/vitall-it/BitFit/main/installeren.ps1 | iex
# Zet BitFit in %USERPROFILE%\BitFit, maakt de snelkoppeling 'BitFit' op het bureaublad en in het
# Startmenu, en start BitFit. BitFit werkt zichzelf daarna automatisch bij.
# BitFit wordt alleen geplaatst als de digitale handtekening van VitAll IT klopt.

$bitfitFout = $null
$bitfitVersie = ''
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $basis = 'https://raw.githubusercontent.com/vitall-it/BitFit/main/'
    $sleutelXml = '<RSAKeyValue><Modulus>zdmOwT85Rz2FA/p3nVR8t/dqkY7xQSg7cB0I+G6NkgwNt7UDs9C+jPDBOevTi2Xwy2NRRorn0mE4t3XnYjn24P2Bic7RWBRwMmx1T550fdiC6AtcWh0lkSYIw7EiXuHpwF7w1UggtxmpZzrIns7+h7BkDP6P5IfG/SyiL3OqVSi/VIKKhN5sP9Ia3rDO+Q9MxcARRqQbfSHY7fnB868wYBz72Xb1QqLYXK5j3GGP2qkfcVMrzOm55C6X/K/zBodnup3kkZVSttTQFDaPkHpRieu8D8/JrC03wYrTBGdUmir6soaOMCYfm0afDh/8G70SCh3YPLkkAOFM2sFn3IcJ8DKI7Eib3Kf+NNENwf5aKnWNCxKU14b+K7i70WQQ6w5HeXlvYZWGF0Uh68BL8n6U7VrpwAVTwRz6dtE8oGhl+hao1trybGmm6g8IwqFe49R+oWVAYUqF9YlNKPLRZu/0SzTbvf4Aar/Rj1GeYaqmVHBOmP5cjN6K+lcKDxR+6wrB</Modulus><Exponent>AQAB</Exponent></RSAKeyValue>'
    $doel = Join-Path $env:USERPROFILE 'BitFit'
    $oudMap = Join-Path $doel 'oude-snelkoppelingen'
    New-Item -ItemType Directory -Path $doel, $oudMap -Force | Out-Null
    $psExe = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $q = "?t=$([DateTime]::UtcNow.Ticks)"
    # De laatste commit opvragen en de bestanden van precies die commit ophalen: die zijn meteen
    # actueel (de gewone adressen bewaart GitHub tot 5 minuten).
    try {
        $req = [System.Net.HttpWebRequest]::Create('https://api.github.com/repos/vitall-it/BitFit/commits/main')
        $req.UserAgent = 'BitFit'
        $req.Accept = 'application/vnd.github.sha'
        $req.Timeout = 20000
        $resp = $req.GetResponse()
        $commit = (New-Object System.IO.StreamReader($resp.GetResponseStream())).ReadToEnd().Trim()
        $resp.Close()
        if ($commit -match '^[0-9a-f]{40}$') { $basis = "https://raw.githubusercontent.com/vitall-it/BitFit/$commit/"; $q = '' }
    } catch { }
    $wc = New-Object System.Net.WebClient
    $wc.Headers.Add('Cache-Control', 'no-cache')
    $wc.Encoding = [System.Text.Encoding]::UTF8

    Write-Host 'BitFit ophalen van GitHub...' -ForegroundColor Cyan
    $info = $wc.DownloadString("${basis}versie.json$q") | ConvertFrom-Json
    $bitfitVersie = [string]$info.versie
    # Eerst uit de GitHub-release van deze versie (die downloads telt GitHub), anders uit de repository
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $bytes = $null; $hash = ''
    $dl = [string]$info.download
    if ($dl -match '^https://github\.com/vitall-it/BitFit/releases/download/[^/]+/BitFit\.ps1$') {
        try {
            $bytes = $wc.DownloadData($dl)
            $hash = (($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') }) -join '')
            if ($hash -ne ([string]$info.sha256).ToLower()) { $bytes = $null }
        } catch { $bytes = $null }
    }
    if (-not $bytes) {
        $bytes = $wc.DownloadData("${basis}BitFit.ps1$q")
        $hash = (($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') }) -join '')
    }

    # Controleren: controlegetal, handtekening en versienummer
    if ($hash -ne ([string]$info.sha256).ToLower()) { throw 'Het controlegetal klopt niet. Wacht vijf minuten en probeer het opnieuw (GitHub werkt dan nog bij).' }
    try { $rsa = New-Object System.Security.Cryptography.RSACng } catch { $rsa = [System.Security.Cryptography.RSA]::Create() }
    $rsa.FromXmlString($sleutelXml)
    $ok = $rsa.VerifyData([System.Text.Encoding]::UTF8.GetBytes("BitFit|$bitfitVersie|$hash"), [Convert]::FromBase64String([string]$info.handtekening),
        [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
    if (-not $ok) { throw 'De digitale handtekening klopt niet. BitFit is NIET geinstalleerd.' }
    $code = [System.Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xFEFF)
    if ($code -notmatch ("\`$script:versie = '" + [regex]::Escape($bitfitVersie) + "'")) { throw 'Het versienummer klopt niet. BitFit is NIET geinstalleerd.' }

    # Plaatsen (de vorige versie blijft bewaard)
    $bitfit = Join-Path $doel 'BitFit.ps1'
    if (Test-Path -LiteralPath $bitfit) { Copy-Item -LiteralPath $bitfit -Destination (Join-Path $doel 'BitFit-vorige.ps1') -Force }
    [IO.File]::WriteAllBytes($bitfit, $bytes)
    # Afbeeldingen: een open (oudere) BitFit kan ze vasthouden; dan blijft het bestaande bestand staan
    foreach ($n in @('BitFit-logo-zonder-punten.png', 'BitFit.ico', 'vitall-it-logo.png')) {
        $data = $wc.DownloadData("${basis}$n$q")
        try { [IO.File]::WriteAllBytes((Join-Path $doel $n), $data) }
        catch { if (-not (Test-Path -LiteralPath (Join-Path $doel $n))) { throw } }
    }

    # Kopieen van heel oude versies opruimen
    Remove-Item -LiteralPath (Join-Path $doel 'onderdelen') -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $doel 'onderdelen.json') -Force -ErrorAction SilentlyContinue

    # Oude snelkoppelingen bewaren: BitFit haalt er de pictogrammen voor de linkerbalk uit
    $bureaublad = [Environment]::GetFolderPath('Desktop')
    foreach ($n in @('Alles bijwerken', 'Software verwijderen', 'Windows versnellen')) {
        $p = Join-Path $bureaublad "$n.lnk"
        if (Test-Path -LiteralPath $p) { Move-Item -LiteralPath $p -Destination $oudMap -Force }
    }

    # Snelkoppelingen: bureaublad en Startmenu, starten als administrator
    $shell = New-Object -ComObject WScript.Shell
    foreach ($pad in @((Join-Path $bureaublad 'BitFit.lnk'), (Join-Path ([Environment]::GetFolderPath('Programs')) 'BitFit.lnk'))) {
        $sc = $shell.CreateShortcut($pad)
        $sc.TargetPath = $psExe
        $sc.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$bitfit`""
        $sc.WorkingDirectory = $doel
        $sc.IconLocation = (Join-Path $doel 'BitFit.ico') + ',0'
        $sc.Description = 'BitFit van VitAll IT - bijwerken, opruimen en versnellen (werkt zichzelf bij)'
        $sc.Save()
        $b = [IO.File]::ReadAllBytes($pad); $b[0x15] = $b[0x15] -bor 0x20; [IO.File]::WriteAllBytes($pad, $b)
    }
} catch {
    $bitfitFout = $_.Exception.Message
}

if (-not $bitfitFout -and (Test-Path -LiteralPath (Join-Path ([Environment]::GetFolderPath('Desktop')) 'BitFit.lnk'))) {
    $toon = $bitfitVersie
    $mn = [regex]::Match($code, "\`$script:versieNaam = '([^']+)'")
    if ($mn.Success) { $toon = $mn.Groups[1].Value }
    Write-Host "Klaar: BitFit $toon is geinstalleerd. BitFit wordt gestart en dit venster sluit." -ForegroundColor Green
    Start-Sleep -Seconds 2
    Start-Process -FilePath (Join-Path ([Environment]::GetFolderPath('Desktop')) 'BitFit.lnk')
    exit
} else {
    Write-Host "Installeren mislukt: $bitfitFout" -ForegroundColor Red
    Write-Host 'Dit venster blijft open; stuur een schermafbeelding naar VitAll IT.' -ForegroundColor Red
}

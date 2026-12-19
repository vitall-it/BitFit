#Requires -Version 5.1
<#
    BitFit 0.84 (19-12-2026) - VitAll IT
    Eén venster voor drie onderdelen: Software verwijderen, Software bijwerken en Windows versnellen.
    Per onderdeel vink je aan wat mag; daarna voer je één onderdeel uit of alles achter elkaar.

    BitFit gebruikt alleen wat al op deze pc staat (Windows, PowerShell, winget, Microsoft Store,
    Windows Update) en installeert zelf geen extra software, alleen nieuwe versies van BitFit.
    Nieuwe versies komen van github.com/vitall-it/BitFit en worden alleen geplaatst als de
    digitale handtekening van VitAll IT klopt.

    Logboeken en herstelgegevens: Documenten\BitFit
    Stille modus voor de geplande taak:  BitFit.ps1 -Bijwerken -Stil
#>
[CmdletBinding()]
param(
    [switch]$Bijwerken,
    [switch]$Stil,
    [switch]$GeenUpdate
)

# ------------------------------------------------------------------ opstartscherm
# PowerShell leest een script helemaal in voordat het iets doet; bij BitFit duurt dat een paar seconden.
# Daarom staat de eigenlijke code hieronder als tekst: dit korte begin is meteen gelezen, toont het
# logo, en laat daarna pas de rest inlezen.
$script:bitfitPad = $PSCommandPath
$script:bitfitMap = $PSScriptRoot

# Niet als administrator gestart? Dan eerst opnieuw starten (anders twee keer een opstartscherm)
$beheerder = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $beheerder -and $PSCommandPath) {
    $extra = ''
    if ($Bijwerken) { $extra += ' -Bijwerken' }
    if ($Stil) { $extra += ' -Stil' }
    if ($GeenUpdate) { $extra += ' -GeenUpdate' }
    try { Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`"$extra" } catch { }
    exit
}

# Het opstartscherm draait in een eigen thread met een eigen berichtenlus. Zo blijven de stippen
# springen terwijl deze thread de rest van BitFit inleest, en wordt het opstartscherm nooit de
# eigenaar van het hoofdvenster (dat sloot in 0.76 het hoofdvenster mee).
# Sluiten: $script:opstartScherm.Sluiten = $true (gebeurt zodra het hoofdvenster te zien is).
$script:opstartScherm = $null
if (-not ($Bijwerken -and $Stil)) {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        # Eigen taakbalk-identiteit: moet vóór het eerste venster (zie ook Set-TaakbalkId verderop)
        try {
            $an = New-Object System.Reflection.AssemblyName('BitFitTaakbalk')
            $asm = [System.Reflection.Emit.AssemblyBuilder]::DefineDynamicAssembly($an, [System.Reflection.Emit.AssemblyBuilderAccess]::Run)
            $tb = $asm.DefineDynamicModule('BitFitTaakbalk').DefineType('BitFitShell32', [System.Reflection.TypeAttributes]'Public, Class')
            $mt = $tb.DefinePInvokeMethod('SetCurrentProcessExplicitAppUserModelID', 'shell32.dll', [System.Reflection.MethodAttributes]'Public, Static, PinvokeImpl',
                [System.Reflection.CallingConventions]::Standard, [int], [Type[]]@([string]), [System.Runtime.InteropServices.CallingConvention]::Winapi, [System.Runtime.InteropServices.CharSet]::Unicode)
            $mt.SetImplementationFlags([System.Reflection.MethodImplAttributes]::PreserveSig)
            [void]$tb.CreateType().GetMethod('SetCurrentProcessExplicitAppUserModelID').Invoke($null, @('VitAllIT.BitFit'))
            $script:taakbalkGezet = $true
        } catch { }
        [System.Windows.Forms.Application]::EnableVisualStyles()

        $sync = [hashtable]::Synchronized(@{ Sluiten = $false; Logo = (Join-Path $PSScriptRoot 'BitFit-logo-zonder-punten.png') })
        $iss = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
        $rsOp = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace($iss)
        $rsOp.ApartmentState = 'STA'
        $rsOp.ThreadOptions = 'ReuseThread'
        $rsOp.Open()
        $rsOp.SessionStateProxy.SetVariable('sync', $sync)
        $psOp = [System.Management.Automation.PowerShell]::Create()
        $psOp.Runspace = $rsOp
        # Alleen .NET-aanroepen (geen cmdlets): deze werkruimte laadt zo min mogelijk, dus start snel
        [void]$psOp.AddScript({
            $sp = [System.Windows.Forms.Form]::new()
            $sp.FormBorderStyle = 'None'; $sp.StartPosition = 'CenterScreen'; $sp.ShowInTaskbar = $false; $sp.TopMost = $true
            $sp.BackColor = [System.Drawing.Color]::White
            $sp.Size = [System.Drawing.Size]::new(420, 190)
            $vlag = [System.Reflection.BindingFlags]'Instance,NonPublic'
            [System.Windows.Forms.Control].GetProperty('DoubleBuffered', $vlag).SetValue($sp, $true, $null)
            $beeld = $null
            try { if ([IO.File]::Exists($sync.Logo)) { $beeld = [System.Drawing.Image]::FromStream([IO.MemoryStream]::new([IO.File]::ReadAllBytes($sync.Logo))) } } catch { }
            $oranje = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 127, 39))
            $klok = [System.Diagnostics.Stopwatch]::StartNew()
            # Zelfde sprong als de stippen in het BitFit-venster, maar sneller na elkaar
            $kf = @(@(0.0, 0.0), @(0.74, 0.0), @(0.79, -0.32), @(0.84, 0.0), @(0.88, -0.12), @(0.92, 0.0), @(1.0, 0.0))
            $sp.add_Paint({
                param($afz, $e)
                try {
                    $g = $e.Graphics
                    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
                    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                    $tekstKleur = [System.Drawing.Color]::FromArgb(56, 131, 158)
                    if ($beeld) {
                        $h = [single]84
                        $w = [single]($h * $beeld.Width / $beeld.Height)
                        if ($w -gt 300) { $w = [single]300; $h = [single]($w * $beeld.Height / $beeld.Width) }
                        $x = [single]((420 - $w) / 2); $y = [single](34 + (90 - $h) / 2)
                        $g.DrawImage($beeld, $x, $y, $w, $h)
                        $em = [double]$h * 1000.0 / 980.0
                        $t = $klok.Elapsed.TotalSeconds
                        $fx = @(0.3388, 0.8004)
                        for ($i = 0; $i -lt 2; $i++) {
                            $f = (($t + 1.6 - 0.35 * $i) % 2.4) / 2.4
                            $dy = 0.0
                            for ($k = 0; $k -lt 6; $k++) {
                                $a = $kf[$k]; $b = $kf[$k + 1]
                                if ($f -ge $a[0] -and $f -le $b[0] -and $b[0] -gt $a[0]) {
                                    $u = ($f - $a[0]) / ($b[0] - $a[0])
                                    $s = $(if ($u -lt 0.5) { 4 * $u * $u * $u } else { 1 - [Math]::Pow(-2 * $u + 2, 3) / 2 })
                                    $dy = $a[1] + ($b[1] - $a[1]) * $s; break
                                }
                            }
                            $r = [single](0.0879 * $h)
                            $cx = [single]($x + $fx[$i] * $w)
                            $cy = [single]($y + 0.2164 * $h + $dy * $em)
                            $g.FillEllipse($oranje, [single]($cx - $r), [single]($cy - $r), [single](2 * $r), [single](2 * $r))
                        }
                    } else {
                        [System.Windows.Forms.TextRenderer]::DrawText($g, 'BitFit', [System.Drawing.Font]::new('Segoe UI', 36, [System.Drawing.FontStyle]::Bold), [System.Drawing.Rectangle]::new(0, 30, 420, 90), [System.Drawing.Color]::FromArgb(30, 67, 155), [System.Windows.Forms.TextFormatFlags]'HorizontalCenter,VerticalCenter')
                    }
                    [System.Windows.Forms.TextRenderer]::DrawText($g, 'BitFit start...', [System.Drawing.Font]::new('Segoe UI', 10), [System.Drawing.Rectangle]::new(0, 130, 420, 24), $tekstKleur, [System.Windows.Forms.TextFormatFlags]'HorizontalCenter,VerticalCenter')
                    $g.FillRectangle($oranje, 0, 184, 420, 6)
                } catch { }
            })
            $tik = [System.Windows.Forms.Timer]::new()
            $tik.Interval = 30
            $tik.add_Tick({ if ($sync.Sluiten) { $tik.Stop(); $sp.Close() } else { $sp.Invalidate() } })
            $tik.Start()
            [System.Windows.Forms.Application]::Run($sp)
            $tik.Dispose(); $oranje.Dispose(); if ($beeld) { $beeld.Dispose() }
        })
        $sync.Taak = $psOp.BeginInvoke()
        $script:opstartScherm = $sync
    } catch { $script:opstartScherm = $null }
}

$script:bitfitCode = @'
$ErrorActionPreference = 'Continue'
# Het pad van BitFit.ps1 zet het opstartgedeelte; los gestart (tests) valt dit terug op het eigen pad
if (-not $script:bitfitPad) { $script:bitfitPad = $PSCommandPath }
if (-not $script:bitfitMap) { $script:bitfitMap = $PSScriptRoot }
# versie = intern nummer voor het bijwerken: loopt altijd op (pc's halen alleen een hoger nummer op).
# versieNaam = het nummer dat je overal ziet. Bij een nieuwe versie gaan ze allebei 0.01 omhoog.
$script:versie = '2.56'
$script:versieNaam = '0.84'
$script:versieDatum = '19-12-2026'
$script:opstartKlok = [System.Diagnostics.Stopwatch]::StartNew()
$script:psExe = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"

# ------------------------------------------------------------------ als administrator starten
$script:isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $script:isAdmin -and $script:bitfitPad) {
    $extra = ''
    if ($Bijwerken) { $extra += ' -Bijwerken' }
    if ($Stil) { $extra += ' -Stil' }
    if ($GeenUpdate) { $extra += ' -GeenUpdate' }
    try {
        Start-Process -FilePath $script:psExe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$($script:bitfitPad)`"$extra"
    } catch { }
    exit
}

$script:stil = [bool]($Bijwerken -and $Stil)
$script:geenUpdate = [bool]$GeenUpdate

# Waar nieuwe versies staan, en de openbare sleutel waarmee BitFit hun handtekening controleert.
# De sleutel wordt ingevuld bij het uitbrengen; staat hier nog de plaatshouder, dan werkt BitFit zichzelf niet bij.
$script:updateBasis = 'https://raw.githubusercontent.com/vitall-it/BitFit/main/'
$script:updateSleutel = '<RSAKeyValue><Modulus>zdmOwT85Rz2FA/p3nVR8t/dqkY7xQSg7cB0I+G6NkgwNt7UDs9C+jPDBOevTi2Xwy2NRRorn0mE4t3XnYjn24P2Bic7RWBRwMmx1T550fdiC6AtcWh0lkSYIw7EiXuHpwF7w1UggtxmpZzrIns7+h7BkDP6P5IfG/SyiL3OqVSi/VIKKhN5sP9Ia3rDO+Q9MxcARRqQbfSHY7fnB868wYBz72Xb1QqLYXK5j3GGP2qkfcVMrzOm55C6X/K/zBodnup3kkZVSttTQFDaPkHpRieu8D8/JrC03wYrTBGdUmir6soaOMCYfm0afDh/8G70SCh3YPLkkAOFM2sFn3IcJ8DKI7Eib3Kf+NNENwf5aKnWNCxKU14b+K7i70WQQ6w5HeXlvYZWGF0Uh68BL8n6U7VrpwAVTwRz6dtE8oGhl+hao1trybGmm6g8IwqFe49R+oWVAYUqF9YlNKPLRZu/0SzTbvf4Aar/Rj1GeYaqmVHBOmP5cjN6K+lcKDxR+6wrB</Modulus><Exponent>AQAB</Exponent></RSAKeyValue>'
$script:startBijwerken = [bool]$Bijwerken
$script:map  = $script:bitfitMap
if (-not $script:map -and $script:bitfitPad) { $script:map = Split-Path -Parent $script:bitfitPad }

# ------------------------------------------------------------------ andere BitFit-vensters sluiten
# Er mag maar een BitFit tegelijk draaien. Een nieuw venster sluit oudere vensters af.
# De wekelijkse stille run wordt niet onderbroken (dat kan een installatie half laten) en
# sluit zelf geen open venster; draait er al een stille run, dan stopt de nieuwe meteen.
$script:afgesloten = @()
try {
    $ik = Get-CimInstance Win32_Process -Filter "ProcessId=$PID" -ErrorAction Stop
    $anderen = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction Stop |
        Where-Object { $_.ProcessId -ne $PID -and $_.ProcessId -ne $ik.ParentProcessId -and [string]$_.CommandLine -match '\\BitFit\.ps1' })
    if ($Stil) {
        if (@($anderen | Where-Object { [string]$_.CommandLine -match '-Stil\b' }).Count) { exit }
        $anderen = @()
    }
    foreach ($p in $anderen) {
        if ([string]$p.CommandLine -match '-Stil\b') { continue }
        try { Stop-Process -Id $p.ProcessId -Force -ErrorAction Stop; $script:afgesloten += $p.ProcessId } catch { }
    }
} catch { }

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ------------------------------------------------------------------ hulpfuncties zonder gecompileerde code
# Bewust geen Add-Type: Smart App Control blokkeert DLL's die tijdens het draaien worden gemaakt.
Add-Type -AssemblyName Microsoft.VisualBasic   # ondertekend onderdeel van Windows, wordt alleen geladen

# Paneel zonder flikkeren, voor het logo, de grafieken en de voortgangsbalken
function New-GladPaneel {
    $p = New-Object System.Windows.Forms.Panel
    $vlag = [System.Reflection.BindingFlags]'Instance,NonPublic'
    try {
        [System.Windows.Forms.Control].GetProperty('DoubleBuffered', $vlag).SetValue($p, $true, $null)
        $stijl = [System.Windows.Forms.ControlStyles]'UserPaint,AllPaintingInWmPaint,OptimizedDoubleBuffer,ResizeRedraw'
        [void][System.Windows.Forms.Control].GetMethod('SetStyle', $vlag).Invoke($p, @($stijl, $true))
    } catch { }
    return $p
}

# ------------------------------------------------------------------ werkmap en logboek
$script:werkMap = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'BitFit'
New-Item -ItemType Directory -Path $script:werkMap -Force | Out-Null
$script:stempel    = Get-Date -Format 'yyyyMMdd-HHmmss'
$script:logBestand = Join-Path $script:werkMap ("logboek-{0}{1}.txt" -f $script:stempel, $(if ($script:stil) { '-wekelijks' } else { '' }))
$script:herstelMappen = @($script:werkMap, (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Windows-versnellen'))

$script:bezig = $false            # er loopt een analyse of een uitvoering: knoppen dicht
$script:uitvoeren = $false        # er loopt een uitvoering
$script:programmatisch = $false   # vinkjes worden door het script gezet
$script:stopGevraagd = $false
$script:herstartNodig = $false
$script:herstartReden = New-Object System.Collections.Generic.List[string]
$script:HerstelInfo = New-Object System.Collections.Generic.List[object]
$script:form = $null
$script:scanModule = $null
$script:huidigeTaak = $null
$script:faseTekst = ''
$script:actieStart = $null
$script:runStart = $null
$script:runTotaal = 0
$script:runKlaar = 0
$script:runOk = 0
$script:runFout = 0
$script:vorigeRun = ''

trap {
    try { Add-Content -LiteralPath $script:logBestand -Value "FOUT: $_ (regel $($_.InvocationInfo.ScriptLineNumber))" -Encoding UTF8 } catch { }
    if (-not $script:stil) {
        [void][System.Windows.Forms.MessageBox]::Show(
            ("Er ging iets mis:`r`n{0}`r`n`r`nRegel {1}. Logboek: {2}" -f $_.Exception.Message, $_.InvocationInfo.ScriptLineNumber, $script:logBestand), 'BitFit')
    }
    break
}

# ================================================================== algemene hulpfuncties
function Write-Log([string]$Tekst = '') {
    try { Add-Content -LiteralPath $script:logBestand -Value ("{0:HH:mm:ss}  {1}" -f (Get-Date), $Tekst) -Encoding UTF8 } catch { }
}

function Update-Scherm { [System.Windows.Forms.Application]::DoEvents() }

function Wait-Even([double]$Seconden) {
    $eind = (Get-Date).AddSeconds($Seconden)
    do { Update-Scherm; Start-Sleep -Milliseconds 20 } while ((Get-Date) -lt $eind)
}

function Format-Grootte([double]$Bytes) {
    if ([Math]::Abs($Bytes) -ge 1GB) { return ('{0:N1} GB' -f ($Bytes / 1GB)) }
    if ([Math]::Abs($Bytes) -ge 1MB) { return ('{0:N0} MB' -f ($Bytes / 1MB)) }
    return ('{0:N0} KB' -f ($Bytes / 1KB))
}

function Format-Duur($Duur) {
    if ($null -eq $Duur) { return '' }
    $ts = [TimeSpan]$Duur
    if ($ts.TotalHours -ge 1) { return ('{0}:{1:mm}:{1:ss}' -f [Math]::Floor($ts.TotalHours), $ts) }
    return ('{0}:{1:ss}' -f [Math]::Floor($ts.TotalMinutes), $ts)
}

function Get-VrijeRuimte {
    try { return [double](New-Object IO.DriveInfo $env:SystemDrive).AvailableFreeSpace } catch { return [double]0 }
}

function Get-DownloadsMap {
    try {
        $pad = (New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path
        if ($pad -and (Test-Path -LiteralPath $pad)) { return $pad }
    } catch { }
    return (Join-Path $env:USERPROFILE 'Downloads')
}

function Show-Melding([string]$Tekst, [string]$Icoon = 'Information') {
    Write-Log "Melding: $($Tekst -replace "`r?`n", ' | ')"
    if ($script:stil) { return }
    [void][System.Windows.Forms.MessageBox]::Show($script:form, $Tekst, 'BitFit',
        [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]$Icoon)
}

function Show-Vraag([string]$Tekst, [string]$Icoon = 'Question') {
    if ($script:stil) { Write-Log "Vraag (stil, antwoord nee): $($Tekst -replace "`r?`n", ' | ')"; return $false }
    $r = [System.Windows.Forms.MessageBox]::Show($script:form, $Tekst, 'BitFit',
        [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]$Icoon)
    return ($r -eq [System.Windows.Forms.DialogResult]::Yes)
}

function Show-Toast([string]$Titel, [string]$Tekst) {
    try {
        [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
        [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
        $t = [Security.SecurityElement]::Escape($Titel)
        $b = [Security.SecurityElement]::Escape($Tekst)
        $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
        $xml.LoadXml("<toast><visual><binding template='ToastGeneric'><text>$t</text><text>$b</text></binding></visual></toast>")
        $app = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($app).Show([Windows.UI.Notifications.ToastNotification]::new($xml))
    } catch { }
}

# Statusregel: tijdens een uitvoering in het voortgangsblok, tijdens een analyse bij het onderdeel
function Set-Status([string]$Tekst, [int]$Procent = -1) {
    if ($script:uitvoeren) {
        $script:faseTekst = $Tekst
    } elseif ($script:scanModule -and $script:scanModule.InfoLabel) {
        $script:scanModule.InfoLabel.Text = $(if ($Procent -ge 0) { '{0}  ({1}%)' -f $Tekst, $Procent } else { $Tekst })
        $script:scanModule.InfoLabel.ForeColor = $script:kPetrol
    }
    if ($script:stil) { Write-Log $Tekst }
    Update-Voortgang
    Update-Scherm
}

function Invoke-OpAchtergrond {
    # Draait langzame opdrachten op de achtergrond, zodat het venster blijft reageren.
    # Met een tijdslimiet: antwoordt Windows niet, dan gaat BitFit verder in plaats van eindeloos te wachten.
    param([scriptblock]$Blok, [object[]]$Argumenten = @(), [double]$MaxMinuten = 60, [switch]$Stopbaar)
    $rs = New-Werkruimte
    $t = Start-InWerkruimte $rs $Blok $Argumenten
    $eind = (Get-Date).AddMinutes($MaxMinuten)
    while (-not $t.Handle.IsCompleted) {
        if ((Get-Date) -gt $eind) {
            try { [void]$t.PS.BeginStop($null, $null) } catch { }
            Write-Log "Achtergrondtaak na $MaxMinuten minuten afgebroken."
            throw "Windows reageerde na $MaxMinuten minuten nog niet; BitFit heeft het afgebroken."
        }
        if ($Stopbaar -and $script:stopGevraagd) {
            try { [void]$t.PS.BeginStop($null, $null) } catch { }
            throw 'Gestopt op jouw verzoek.'
        }
        Wait-Even 0.3
    }
    $r = Receive-Werkruimte $t
    try { $rs.Dispose() } catch { }
    if ($r.Fout) { throw $r.Fout }
    return $r.Uit
}

# Runspaces: draaien in hetzelfde proces op een eigen thread. Windows Update houdt zo zijn
# zoekresultaten vast tussen zoeken, downloaden en installeren.
function New-Werkruimte([string]$Apartment = 'MTA') {
    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = [System.Threading.ApartmentState]$Apartment
    $rs.ThreadOptions = [System.Management.Automation.Runspaces.PSThreadOptions]::ReuseThread
    $rs.Open()
    return $rs
}

function Start-InWerkruimte($Werkruimte, [scriptblock]$Blok, [object[]]$Argumenten = @()) {
    $ps = [PowerShell]::Create()
    $ps.Runspace = $Werkruimte
    [void]$ps.AddScript($Blok.ToString())
    foreach ($a in $Argumenten) { [void]$ps.AddArgument($a) }
    return @{ PS = $ps; Handle = $ps.BeginInvoke() }
}

function Receive-Werkruimte($Taak) {
    # Geeft de uitvoer terug; gooit een fout als het script zelf een fout gooide
    $uit = @(); $fout = $null
    try {
        $uit = @($Taak.PS.EndInvoke($Taak.Handle))
        $f = @($Taak.PS.Streams.Error | Select-Object -First 1)
        if ($f.Count) { $fout = $f[0].ToString() }
    } catch {
        $ex = $_.Exception
        while ($ex.InnerException) { $ex = $ex.InnerException }
        $fout = $ex.Message
    } finally {
        $Taak.PS.Dispose()
    }
    return [pscustomobject]@{ Uit = $uit; Fout = $fout }
}

# Kopieert functies uit dit script naar tekst die in een werkruimte kan draaien
function Get-FunctieCode([string[]]$Namen) {
    return (($Namen | ForEach-Object { "function $_ {`n$((Get-Command $_ -CommandType Function).Definition)`n}" }) -join "`n")
}

# Instellingen die BitFit onthoudt (Documenten\BitFit\instellingen.json)
$script:instellingenPad = Join-Path $script:werkMap 'instellingen.json'
$script:instellingen = @{ Grafieken = $false }
try {
    if (Test-Path -LiteralPath $script:instellingenPad) {
        $geladen = Get-Content -LiteralPath $script:instellingenPad -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($p in $geladen.PSObject.Properties) { $script:instellingen[$p.Name] = $p.Value }
    }
} catch { }
function Save-Instellingen {
    try { ConvertTo-Json -InputObject $script:instellingen -Depth 5 | Set-Content -LiteralPath $script:instellingenPad -Encoding UTF8 } catch { }
}

function Write-Opstart([string]$Wat) {
    if (-not $script:opstartGelogd) { $script:opstartGelogd = @{} }
    if ($script:opstartGelogd[$Wat]) { return }   # alleen bij het opstarten, niet bij elke volgende keer zoeken
    $script:opstartGelogd[$Wat] = $true
    Write-Log ('Opstart: {0} na {1:N1} s' -f $Wat, $script:opstartKlok.Elapsed.TotalSeconds)
}

function Invoke-InWerkruimte($Werkruimte, [scriptblock]$Blok, [object[]]$Argumenten = @()) {
    $t = Start-InWerkruimte $Werkruimte $Blok $Argumenten
    while (-not $t.Handle.IsCompleted) { Wait-Even 0.2 }
    return (Receive-Werkruimte $t)
}

# ================================================================== huisstijl VitAll IT
function Get-Kleur([string]$Hex) { [System.Drawing.ColorTranslator]::FromHtml($Hex) }
$script:kDonkerblauw = Get-Kleur '#1E439B'
$script:kDonkerder   = Get-Kleur '#16337A'
$script:kZijActief   = Get-Kleur '#2D55B3'
$script:kZijHover    = Get-Kleur '#264CA8'
$script:kPetrol      = Get-Kleur '#38839E'
$script:kMint        = Get-Kleur '#84CFC5'
$script:kLichtblauw  = Get-Kleur '#5EC7F2'
$script:kHelderblauw = Get-Kleur '#00A4E0'
$script:kOranje      = Get-Kleur '#FF7F27'
$script:kTekst       = Get-Kleur '#14213D'
$script:kZacht       = Get-Kleur '#3F4B5E'
$script:kLijn        = Get-Kleur '#DCE4EC'
$script:kTintBlauw   = Get-Kleur '#E8F6FD'
$script:kTintMint    = Get-Kleur '#EDF8F6'
$script:kLetOp       = [System.Drawing.Color]::FromArgb(255, 244, 205)
$script:kHoog        = [System.Drawing.Color]::Firebrick
$script:kMiddel      = [System.Drawing.Color]::DarkOrange
$script:kGrijs       = [System.Drawing.Color]::Gray
$script:kGroen       = [System.Drawing.Color]::ForestGreen
$script:kWit         = [System.Drawing.Color]::White
$script:kLichtblauw  = [System.Drawing.Color]::FromArgb(94, 199, 242)
$script:kUit         = Get-Kleur '#C9D2DC'
$script:kUitTekst    = Get-Kleur '#6B7686'
$script:wachtendeStart = $null

$script:fNormaal = New-Object System.Drawing.Font('Segoe UI', 9)
$script:fVet     = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$script:fLijst   = New-Object System.Drawing.Font('Segoe UI', 9.5)
$script:fKlein   = New-Object System.Drawing.Font('Segoe UI', 8.25)
$script:fKop     = New-Object System.Drawing.Font('Segoe UI Semibold', 14)
$script:fTegel   = New-Object System.Drawing.Font('Segoe UI Semibold', 10.5)
$script:fKnop    = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
$script:fGroot   = New-Object System.Drawing.Font('Segoe UI Semibold', 11)

# ================================================================== onderdelen en taken
# Een onderdeel (module) heeft een lijst taken. Een taak is één regel met een vinkje.
function New-Module([string]$Sleutel, [string]$Naam, [int]$Nr, [string]$Uitleg, [string[]]$Kolommen, [int[]]$Breedtes) {
    return [pscustomobject]@{
        Sleutel = $Sleutel; Naam = $Naam; Nr = $Nr; Uitleg = $Uitleg
        Kolommen = $Kolommen; Breedtes = $Breedtes
        Taken = New-Object System.Collections.Generic.List[object]
        Groepen = @()                 # @( @('sleutel', 'Naam van de groep'), ... )
        Filter = { param($t) $true }
        Sorteer = $null               # scriptblock: param($taken) -> gesorteerde taken
        Legenda = ''
        Info = ''
        Scannen = $false
        Gescand = $false
        Na = $null                    # scriptblock na uitvoeren: param($taken)
        Aantal = 0
        Pictogram = $null
        Hover = $false
        # schermonderdelen
        Paneel = $null; Lv = $null; InfoLabel = $null; DetTitel = $null; DetTekst = $null
        KnopOpenen = $null; KnopUitvoeren = $null; Knoppen = @(); ZijItem = $null
        DetPaneel = $null; OpenPaneel = $null; OpenZichtbaar = $false; VernieuwKnop = $null; PictogramBron = $null
        Snelkoppeling = $Naam; Extra = @{}
    }
}

function New-Taak {
    param(
        $Module, [string]$Groep, [string]$Titel, [string]$Toelichting = '', [string[]]$Kolommen = @(),
        [scriptblock]$Actie = $null, $Data = $null, [bool]$Gekozen = $false,
        [scriptblock]$Openen = $null, [string]$OpenenTekst = 'Openen',
        [object[]]$Kleuren = @(), $Achtergrond = $null, [string]$Kop = '', $Grijs = $null
    )
    $Module.Taken.Add([pscustomobject]@{
        Module = $Module; Groep = $Groep; Titel = $Titel; Toelichting = $Toelichting; Kolommen = $Kolommen
        Actie = $Actie; Data = $Data; KanUitvoeren = [bool]$Actie; Gekozen = ($Gekozen -and [bool]$Actie)
        Openen = $Openen; OpenenTekst = $OpenenTekst; Kleuren = $Kleuren; Achtergrond = $Achtergrond
        Kop = $Kop; Grijs = $(if ($null -ne $Grijs) { [bool]$Grijs } else { -not [bool]$Actie })
        Status = ''; Resultaat = ''; Duur = $null; Item = $null
    })
}

function Get-GekozenTaken($Module) {
    return @($Module.Taken | Where-Object { $_.Gekozen -and $_.KanUitvoeren -and $_.Status -ne 'Gedaan' })
}

function Set-ItemOpmaak($Item) {
    $t = $Item.Tag
    $n = $Item.SubItems.Count
    for ($k = 0; $k -lt $n; $k++) {
        $Item.SubItems[$k].ForeColor = $(if ($t.Grijs) { $script:kGrijs } else { $script:kTekst })
        $Item.SubItems[$k].Font = $script:fLijst
        $Item.SubItems[$k].BackColor = $(if ($t.Achtergrond) { $t.Achtergrond } else { [System.Drawing.SystemColors]::Window })
    }
    foreach ($kl in $t.Kleuren) {
        $kol = [int]$kl[0]
        if ($kol -lt $n) {
            $Item.SubItems[$kol].ForeColor = $kl[1]
            if ($kl.Count -gt 2 -and $kl[2]) { $Item.SubItems[$kol].Font = $script:fVet }
        }
    }
    $st = $n - 2
    switch -Wildcard ($t.Status) {
        'Gedaan'   { $Item.SubItems[$st].ForeColor = $script:kGroen }
        'Mislukt'  { $Item.SubItems[$st].ForeColor = $script:kHoog; $Item.SubItems[$st].Font = $script:fVet }
        'Bezig*'   { $Item.SubItems[$st].ForeColor = $script:kDonkerblauw; $Item.SubItems[$st].Font = $script:fVet }
        'Wacht*'   { $Item.SubItems[$st].ForeColor = $script:kPetrol }
    }
}

function Update-TaakItem($Taak) {
    $it = $Taak.Item
    if (-not $it -or -not $it.ListView) { return }
    $n = $it.SubItems.Count
    $it.SubItems[$n - 2].Text = $Taak.Status
    $it.SubItems[$n - 1].Text = $(if ($Taak.Duur) { Format-Duur $Taak.Duur } else { '' })
    Set-ItemOpmaak $it
}

function Set-Gekozen($Taak, [bool]$Aan) {
    if ($Aan -and (-not $Taak.KanUitvoeren -or $Taak.Status -eq 'Gedaan')) { return }
    $Taak.Gekozen = $Aan
    if ($Taak.Item -and $Taak.Item.ListView) {
        $script:programmatisch = $true
        $Taak.Item.Checked = $Aan
        $script:programmatisch = $false
    }
}

function Update-ModuleLijst($Module) {
    foreach ($t in $Module.Taken) { $t.Item = $null }
    $lv = $Module.Lv
    if (-not $lv) { Update-Tellers; return }
    $script:programmatisch = $true
    $lv.BeginUpdate()
    try {
        $lv.Items.Clear()
        $lv.Groups.Clear()
        $filter = $Module.Filter
        $taken = @($Module.Taken | Where-Object { & $filter $_ })
        if ($Module.Sorteer) { $taken = @(& $Module.Sorteer $taken) }
        $taken = @(Select-Ingeklapt $Module $taken)
        $groepen = @{}
        foreach ($g in $Module.Groepen) {
            $sleutel = $g[0]
            $aantal = @($taken | Where-Object { $_.Groep -eq $sleutel }).Count
            if ($aantal -eq 0) { continue }
            $grp = New-Object System.Windows.Forms.ListViewGroup($sleutel, ('{0}  ({1})' -f $g[1], $aantal))
            [void]$lv.Groups.Add($grp)
            $groepen[$sleutel] = $grp
        }
        $items = New-Object System.Collections.Generic.List[System.Windows.Forms.ListViewItem]
        foreach ($t in $taken) {
            $it = New-Object System.Windows.Forms.ListViewItem($(if ($t.PSObject.Properties['InklapTitel'] -and $t.InklapTitel) { [string]$t.InklapTitel } else { [string]$t.Titel }))
            $it.UseItemStyleForSubItems = $false
            foreach ($k in $t.Kolommen) { [void]$it.SubItems.Add([string]$k) }
            for ($k = $t.Kolommen.Count; $k -lt ($Module.Kolommen.Count - 3); $k++) { [void]$it.SubItems.Add('') }
            [void]$it.SubItems.Add([string]$t.Status)
            [void]$it.SubItems.Add($(if ($t.Duur) { Format-Duur $t.Duur } else { '' }))
            if ($groepen.ContainsKey($t.Groep)) { $it.Group = $groepen[$t.Groep] }
            $it.Tag = $t
            $it.Checked = [bool]$t.Gekozen
            $t.Item = $it
            Set-ItemOpmaak $it
            $items.Add($it)
        }
        if ($items.Count -gt 0) { $lv.Items.AddRange($items.ToArray()) }
    } finally {
        $lv.EndUpdate()
        $script:programmatisch = $false
    }
    Hide-AdviesVinkjes $Module
    Show-Details $Module $null
    Update-Tellers
    if ($Module.Sleutel -in 'hardware', 'versnellen', 'bijwerken') { $script:keuringVuil = $true }
    if ($Module.Extra['NaLijst']) { try { & $Module.Extra['NaLijst'] } catch { } }
}

# --- Direct openen: de laatste uitslag van elk onderdeel bewaren en bij het starten meteen tonen,
# terwijl BitFit op de achtergrond opnieuw kijkt. Een bewaarde regel is alleen om te lezen (geen vinkje);
# zodra de nieuwe uitslag er is, wordt hij vervangen.
function Get-MomentPad($Module) { Join-Path $script:werkMap "laatste-$($Module.Sleutel).xml" }

function Save-Momentopname($Module) {
    try {
        $rijen = @(foreach ($t in $Module.Taken) {
            $d = $t.Data
            @{
                Groep = [string]$t.Groep; Titel = [string]$t.Titel; Kolommen = [string[]]@($t.Kolommen); Toelichting = [string]$t.Toelichting
                Volgorde = $(if ($d -is [hashtable]) { $d['Volgorde'] } else { $null }); Impact = $(if ($d -is [hashtable]) { [string]$d['Impact'] } else { '' })
                Rood = [bool]@($t.Kleuren | Where-Object { $_ -and $_[0] -eq 0 }).Count
                Achtergrond = $(if ($t.Achtergrond -is [System.Drawing.Color]) { $t.Achtergrond.ToArgb() } else { $null })
                Grijs = [bool]$t.Grijs
            }
        })
        if (-not (Test-Path -LiteralPath $script:werkMap)) { [void](New-Item -ItemType Directory -Path $script:werkMap -Force) }
        @{ Datum = (Get-Date); Rijen = $rijen } | Export-Clixml -LiteralPath (Get-MomentPad $Module) -Depth 5
    } catch { Write-Log "Uitslag bewaren ($($Module.Naam)): $($_.Exception.Message)" }
}

function Restore-Momentopname($Module) {
    $pad = Get-MomentPad $Module
    if (-not (Test-Path -LiteralPath $pad)) { return $false }
    try {
        $m = Import-Clixml -LiteralPath $pad
        $datum = [datetime]$m.Datum
        if ($datum -lt (Get-Date).AddDays(-14)) { return $false }
        $Module.Taken.Clear()
        $kop = "(Uitslag van {0:dd-MM HH:mm}. BitFit kijkt opnieuw; daarna kun je hier weer iets aanvinken.)`r`n`r`n" -f $datum
        foreach ($r in @($m.Rijen)) {
            # 'Opnieuw opstarten' kan na een herstart al achterhaald zijn: die regel alleen uit de nieuwe analyse
            if ([string]$r.Titel -eq 'Opnieuw opstarten') { continue }
            $kl = @(); if ($r.Rood) { $kl += , @(0, $script:kHoog, $true) }
            New-Taak -Module $Module -Groep ([string]$r.Groep) -Titel ([string]$r.Titel) -Toelichting ($kop + [string]$r.Toelichting) -Kolommen @($r.Kolommen) `
                -Data @{ Volgorde = $r.Volgorde; Impact = [string]$r.Impact; Voorlopig = $true } -Kleuren $kl -Grijs ([bool]$r.Grijs) `
                -Achtergrond $(if ($null -ne $r.Achtergrond) { [System.Drawing.Color]::FromArgb([int]$r.Achtergrond) } else { $null })
        }
        $Module.Extra['Voorlopig'] = $datum
        $Module.Info = 'Uitslag van {0:dd-MM HH:mm}; BitFit kijkt opnieuw...' -f $datum
        Update-ModuleLijst $Module
        if ($Module.InfoLabel) { $Module.InfoLabel.Text = $Module.Info; $Module.InfoLabel.ForeColor = $script:kPetrol }
        return $true
    } catch { Write-Log "Bewaarde uitslag laden ($($Module.Naam)): $($_.Exception.Message)"; return $false }
}

# --- Inklappen: subregels (titel begint met ↳) horen bij de regel erboven. Ingeklapt tenzij een subregel
# snelheidswinst Hoog heeft. Klikken op de hoofdregel klapt open of dicht. Bij sorteren op winst: alles plat.
function Select-Ingeklapt($Module, $Taken) {
    $aan = [bool]$Module.Extra['Inklappen'] -and -not ($Module.Extra['InklapUit'] -and (& $Module.Extra['InklapUit']))
    if (-not $Module.Extra['Uitgeklapt']) { $Module.Extra['Uitgeklapt'] = @{} }
    $open = $Module.Extra['Uitgeklapt']
    # Eerst ouders en kinderen bepalen
    $volg = New-Object System.Collections.Generic.List[object]
    $huidig = $null
    foreach ($t in $Taken) {
        $isKind = ([string]$t.Titel) -match ('^\s*' + [char]0x21B3)
        if ($isKind -and $huidig) { $huidig.Kids.Add($t); continue }
        $huidig = @{ Ouder = $t; Kids = (New-Object System.Collections.Generic.List[object]) }
        $volg.Add($huidig)
        if ($isKind) { $huidig = $null }
    }
    $uit = New-Object System.Collections.Generic.List[object]
    foreach ($g in $volg) {
        $t = $g.Ouder; $kids = $g.Kids
        $sleutel = '{0}|{1}' -f $t.Groep, $(if ($t.Data -and $t.Data.Volgorde) { $t.Data.Volgorde } else { $t.Titel })
        $isOpen = $true
        if ($aan -and $kids -and $kids.Count) {
            if ($open.ContainsKey($sleutel)) { $isOpen = [bool]$open[$sleutel] }
            else { $isOpen = [bool]@($kids | Where-Object { $_.Data -and [string]$_.Data.Impact -eq 'Hoog' }).Count }
        }
        $pijl = $(if (-not $aan) { '' } elseif ($kids -and $kids.Count) { $(if ($isOpen) { [string][char]0x25BE + ' ' } else { [string][char]0x25B8 + ' ' }) } else { '    ' })
        $t | Add-Member -NotePropertyName InklapTitel -NotePropertyValue $(if ($aan) { $pijl + ([string]$t.Titel).TrimStart() } else { '' }) -Force
        $t | Add-Member -NotePropertyName InklapSleutel -NotePropertyValue $(if ($aan -and $kids -and $kids.Count) { $sleutel } else { '' }) -Force
        $t | Add-Member -NotePropertyName InklapOpen -NotePropertyValue $isOpen -Force
        $uit.Add($t)
        if ($kids) {
            foreach ($k in $kids) {
                $k | Add-Member -NotePropertyName InklapTitel -NotePropertyValue $(if ($aan) { '        ' + ([string]$k.Titel).TrimStart() } else { '' }) -Force
                $k | Add-Member -NotePropertyName InklapSleutel -NotePropertyValue '' -Force
                if ($isOpen) { $uit.Add($k) }
            }
        }
    }
    return $uit.ToArray()
}

function Switch-Inklap($Module, $Taak) {
    if (-not $Taak.PSObject.Properties['InklapSleutel'] -or -not $Taak.InklapSleutel) { return }
    $lv = $Module.Lv
    $top = 0; try { if ($lv.TopItem) { $top = $lv.TopItem.Index } } catch { }
    $Module.Extra['Uitgeklapt'][$Taak.InklapSleutel] = -not [bool]$Taak.InklapOpen
    Update-ModuleLijst $Module
    try { if ($lv.Items.Count) { $lv.TopItem = $lv.Items[[Math]::Min($top, $lv.Items.Count - 1)] } } catch { }
    if ($Taak.Item) { $Taak.Item.Selected = $true; $Taak.Item.Focused = $true }
    Show-Details $Module $Taak
}

# Regels die BitFit niet kan uitvoeren (adviezen, zoals hardware-upgrades) krijgen geen selectievakje.
# StateImageIndex -1 = geen afbeelding; dat werkt alleen als de lijst al op het scherm bestaat.
function Hide-AdviesVinkjes($Module) {
    $lv = $Module.Lv
    if (-not $lv -or -not $lv.IsHandleCreated) { return }
    $script:programmatisch = $true
    try {
        foreach ($it in $lv.Items) {
            if (-not $it.Tag.KanUitvoeren) { try { $it.StateImageIndex = -1 } catch { } }
        }
    } finally { $script:programmatisch = $false }
}

# Het uitlegveld heeft een vaste hoogte; lange uitleg krijgt een schuifbalk
function Set-DetailsHoogte($Module) {
    $det = $Module.DetPaneel
    if (-not $det -or -not $Module.Paneel) { return }
    # Niet KnopOpenen.Visible lezen: dat is false zolang het paneel eromheen verborgen is,
    # waardoor de knop nooit meer terugkwam. De gewenste stand staat in OpenZichtbaar.
    $Module.OpenPaneel.Visible = [bool]$Module.OpenZichtbaar
    $Module.KnopOpenen.Visible = [bool]$Module.OpenZichtbaar
    $openBreed = $(if ($Module.OpenZichtbaar) { $Module.OpenPaneel.Width } else { 0 })
    $breed = $det.ClientSize.Width - $openBreed - 12
    if ($breed -lt 150) { return }
    $vlag = [System.Windows.Forms.TextFormatFlags]'WordBreak, TextBoxControl'
    $maat = [System.Windows.Forms.TextRenderer]::MeasureText([string]$Module.DetTekst.Text, $Module.DetTekst.Font, (New-Object System.Drawing.Size($breed, 100000)), $vlag)
    $nodig = $maat.Height + $Module.DetTitel.Height + $det.Padding.Vertical + [int]($Module.DetTekst.Font.Height * 1.2)
    # Vaste hoogte, zodat de lijst erboven niet verspringt; past de uitleg niet, dan komt er een schuifbalk
    $vast = [Math]::Max([int]($Module.DetTekst.Font.Height * 8), [int]($Module.Paneel.ClientSize.Height * 0.4))
    if ($det.Height -ne $vast) { $det.Height = $vast }
    $Module.DetTekst.ScrollBars = $(if ($nodig -gt $vast) { 'Vertical' } else { 'None' })
}

# Regels die met ⚠ beginnen rood en vet maken (alleen in een RichTextBox)
function Set-WaarschuwingRood($Vak) {
    if ($Vak -isnot [System.Windows.Forms.RichTextBox]) { return }
    if (-not $script:fDetVet) { $script:fDetVet = New-Object System.Drawing.Font($Vak.Font, [System.Drawing.FontStyle]::Bold) }
    $pos = 0
    foreach ($regel in $Vak.Lines) {
        if ($regel.StartsWith([string][char]0x26A0)) {
            $Vak.Select($pos, $regel.Length)
            $Vak.SelectionColor = $script:kHoog
            $Vak.SelectionFont = $script:fDetVet
        }
        $pos += $regel.Length + 1
    }
    $Vak.Select(0, 0)
}

function Show-Details($Module, $Taak) {
    if (-not $Module.DetTitel) { return }
    if (-not $Taak) {
        $Module.DetTitel.Text = 'Klik op een regel voor uitleg'
        $Module.DetTekst.Text = $Module.Legenda
        $Module.OpenZichtbaar = $false
        Set-DetailsHoogte $Module
        return
    }
    $Module.DetTitel.Text = ([string]$Taak.Titel).Trim().TrimStart([char]0x21B3).Trim()
    $tekst = ''
    if ($Taak.Kop) { $tekst = "$($Taak.Kop)`r`n`r`n" }
    $tekst += $Taak.Toelichting
    if ($Taak.Resultaat) { $tekst += "`r`n`r`nResultaat: $($Taak.Resultaat)" }
    if ($Taak.Duur) { $tekst += "`r`nDuur: $(Format-Duur $Taak.Duur)" }
    $Module.DetTekst.Text = $tekst
    Set-WaarschuwingRood $Module.DetTekst
    $Module.OpenZichtbaar = [bool]$Taak.Openen
    if ($Taak.Openen) { $Module.KnopOpenen.Text = $Taak.OpenenTekst }
    Set-DetailsHoogte $Module
}

function Update-Tellers {
    $totaal = 0
    $delen = @()
    foreach ($mod in $script:modules) {
        $n = @(Get-GekozenTaken $mod).Count
        $mod.Aantal = $n
        $totaal += $n
        if ($n -gt 0) { $delen += ('{0}: {1}' -f $mod.Naam, $n) }
        if ($mod.KnopUitvoeren) {
            $mod.KnopUitvoeren.Text = "Alleen dit onderdeel uitvoeren ($n)"
            $mod.KnopUitvoeren.Enabled = ($n -gt 0 -and -not $script:uitvoeren -and -not $script:wachtendeStart)
        }
        foreach ($k in $mod.Knoppen) { $k.Enabled = -not $script:bezig -and -not $mod.Scannen }
        if ($mod.VernieuwKnop) { $mod.VernieuwKnop.Invalidate() }
        if ($mod.ZijItem) { $mod.ZijItem.Invalidate() }
    }
    $script:totaalGekozen = $totaal
    $script:gekozenTekst = $(if ($delen) { 'Aangevinkt: ' + ($delen -join '   ·   ') } else { 'Nog niets aangevinkt. Vink per onderdeel aan wat mag gebeuren.' })
    if ($script:knopStart) {
        if ($script:wachtendeStart) {
            $script:knopStart.Text = 'Start zodra BitFit klaar is'
            $script:knopStart.Enabled = $false
        } else {
            $script:knopStart.Text = "Alles starten ($totaal)"
            $script:knopStart.Enabled = ($totaal -gt 0 -and -not $script:uitvoeren)
        }
    }
    Update-Voortgang
}

function Get-ZijStatus($Module) {
    if ($Module.Sleutel -eq 'keuring') {
        $t = $Module.Extra['Telling']
        if (-not $t) { return 'Wordt gekeurd...' }
        $d = @(foreach ($o in @(@('gratis winst', 'winst'), @('veiliger', 'veiliger'), @('let op', 'let op'), @('aanschaf loont', 'aanschaf'))) { if ($t[$o[0]]) { "$($t[$o[0]]) $($o[1])" } })
        return $(if ($d.Count) { $d -join ' · ' } else { 'alles in orde' })
    }
    if ($script:uitvoeren -and $script:huidigeTaak -and $script:huidigeTaak.Module -eq $Module) { return 'Bezig...' }
    if ($Module.Scannen) { return 'Bezig met zoeken...' }
    if (-not $Module.Gescand) { return $(if ($Module.Sleutel -in 'versnellen', 'hardware') { 'Klik om te bekijken' } else { 'Nog niet bekeken' }) }
    if ($Module.Sleutel -eq 'hardware') {
        $n = Get-UpgradeAantal
        return $(if ($n -eq 1) { '1 advies' } elseif ($n) { "$n adviezen" } else { 'geen upgrade nodig' })
    }
    $gedaan = @($Module.Taken | Where-Object { $_.Status -eq 'Gedaan' }).Count
    $tekst = '{0} aangevinkt' -f $Module.Aantal
    if ($gedaan -gt 0) { $tekst += ", $gedaan gedaan" }
    return $tekst
}

function Set-Bezig([bool]$Aan) {
    $script:bezig = $Aan
    if ($script:form) {
        $script:form.Cursor = $(if ($Aan -and -not $script:uitvoeren) { [System.Windows.Forms.Cursors]::AppStarting } else { [System.Windows.Forms.Cursors]::Default })
    }
    Update-Tellers
}

# ------------------------------------------------------------------ hardware in vier regels
# 1 processor, 2 geheugen en videokaart, 3 schijven met stationsletter, 4 Windows en model
function Get-HardwareInfo {
    $r = @('', '', '', '')
    try {
        $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
        $cs  = Get-CimInstance Win32_ComputerSystem
        $os  = Get-CimInstance Win32_OperatingSystem
        $mods = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction SilentlyContinue)
        $ram = [double]($mods | Measure-Object Capacity -Sum).Sum
        if ($ram -le 0) { $ram = [double]$cs.TotalPhysicalMemory }
        $snelheid = ($mods | Where-Object { $_.Speed } | Select-Object -First 1).Speed
        $r[0] = '{0}  ·  {1} kernen, {2} threads' -f ([string]$cpu.Name).Trim(), $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors

        # Videokaart(en). Win32_VideoController telt tot 4 GB; het echte videogeheugen staat in het register.
        $vram = @{}
        try {
            # SilentlyContinue: de subsleutel 'Properties' is zelfs voor beheerders afgeschermd
            foreach ($k in @(Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4}$' })) {
                $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
                if (-not $p -or -not $p.DriverDesc) { continue }
                $m = [double]0
                try { $m = [double]$p.'HardwareInformation.qwMemorySize' } catch { }
                if ($m -le 0) { try { $v = $p.'HardwareInformation.MemorySize'; if ($v -is [byte[]] -and $v.Count -ge 4) { $m = [double][BitConverter]::ToUInt32($v, 0) } elseif ($v) { $m = [double]$v } } catch { } }
                if ($m -gt [double]$vram[[string]$p.DriverDesc]) { $vram[[string]$p.DriverDesc] = $m }
            }
        } catch { }
        $gpus = @()
        foreach ($v in @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)) {
            $naam = ([string]$v.Name).Trim()
            if (-not $naam -or $naam -match 'Basic|Remote|Virtual|Parsec|Mirror|Meta|DisplayLink') { continue }
            $m = [double]$vram[$naam]
            if ($m -le 0) { $m = [double]$v.AdapterRAM }
            # Onder 512 MB is het een ingebouwde videochip die het werkgeheugen deelt
            $gpus += $(if ($m -ge 1GB) { '{0} ({1:N0} GB)' -f $naam, [Math]::Round($m / 1GB) } elseif ($m -ge 512MB) { '{0} ({1:N0} MB)' -f $naam, ($m / 1MB) } else { "$naam (ingebouwd)" })
        }
        $r[1] = '{0:N0} GB geheugen{1}  ·  {2}' -f ($ram / 1GB), $(if ($snelheid) { " ($snelheid MHz)" } else { '' }), $(if ($gpus.Count) { ($gpus | Select-Object -Unique) -join ' + ' } else { 'videokaart onbekend' })

        # Schijven in de pc (geen USB-sticks), de Windows-schijf eerst
        $schijven = @()
        try {
            $sysNr = -1
            try { $sysNr = [int](Get-Partition -DriveLetter $env:SystemDrive.TrimEnd(':') -ErrorAction Stop).DiskNumber } catch { }
            $lijst = @(Get-PhysicalDisk -ErrorAction Stop | Where-Object { [string]$_.BusType -notin 'USB', 'SD', 'MMC', 'File Backed Virtual', 'Virtual' } |
                Sort-Object @{ Expression = { [int]([string]$_.DeviceId -ne [string]$sysNr) } }, @{ Expression = { [int]$_.DeviceId } })
            foreach ($pd in $lijst) {
                $soort = [string]$pd.MediaType
                if ([string]$pd.BusType -eq 'NVMe') { $soort = 'NVMe-SSD' } elseif ($soort -notin 'HDD', 'SSD') { $soort = [string]$pd.BusType }
                $letters = @(Get-Partition -DiskNumber ([int]$pd.DeviceId) -ErrorAction SilentlyContinue | Where-Object { [string]$_.DriveLetter -match '^[A-Z]$' } | ForEach-Object { "$($_.DriveLetter):" })
                # Grootte zoals op de doos (1 TB = 1000 GB), niet zoals Windows rekent (931 GB)
                $gb = [double]$pd.Size / 1e9
                $maat = $(if ($gb -ge 999) { '{0:0.#} TB' -f ([Math]::Round($gb / 1000 * 2) / 2) } else { '{0:N0} GB' -f $gb })
                $t = '{0}{1} ({2}, {3}' -f $(if ($letters.Count) { ($letters -join ' ') + ' ' } else { '' }), ([string]$pd.FriendlyName).Trim(), $soort, $maat
                if ([string]$pd.HealthStatus -and [string]$pd.HealthStatus -ne 'Healthy') { $t += ', let op: niet gezond' }
                $schijven += "$t)"
            }
        } catch { }
        if (-not $schijven.Count) {
            $di = New-Object IO.DriveInfo $env:SystemDrive
            $schijven = @('{0} {1}' -f $env:SystemDrive, (Format-Grootte $di.TotalSize))
        }
        $r[2] = $schijven -join '  ·  '

        $versie = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue).DisplayVersion
        $uptime = (Get-Date) - $os.LastBootUpTime
        $r[3] = '{0} {1} (build {2})  ·  {3} {4}  ·  aan sinds {5:N0} dag(en)' -f ([string]$os.Caption -replace '^Microsoft\s+', ''), $versie, $os.BuildNumber, ([string]$cs.Manufacturer).Trim(), ([string]$cs.Model).Trim(), [Math]::Floor($uptime.TotalDays)
    } catch {
        $r[0] = 'Hardware kon niet worden gelezen.'
    }
    return $r
}

# Worden in het venster vervangen; in de stille modus doen ze niets
function Update-Voortgang { }
function Show-Module($Module) { }

function Invoke-Veilig([scriptblock]$Blok) {
    try { & $Blok } catch {
        Write-Log "FOUT: $_"
        $script:uitvoeren = $false
        Set-Bezig $false
        Show-Melding ("Er ging iets mis:`r`n{0}`r`n`r`nLogboek: {1}" -f $_.Exception.Message, $script:logBestand) 'Error'
    }
}

# ================================================================== onderdeel 1: Software verwijderen
$script:modVerwijderen = New-Module 'verwijderen' 'Software verwijderen' 1 `
    'Vink aan welke programma''s en apps weg mogen. Gele regels: eerst even nadenken.' `
    @('Naam', 'Uitgever', 'Versie', 'MB', 'Datum', 'Let op', 'Status', 'Tijd') `
    @(300, 170, 100, 60, 82, 200, 80, 56)
$script:modVerwijderen.PictogramBron = '%SystemRoot%\System32\appwiz.cpl,0'
$script:modVerwijderen.Groepen = @(@('Programma', 'Programma''s'), @('Store-app', 'Store-apps (Microsoft Store)'))
$script:modVerwijderen.Legenda = "Vink aan wat weg mag en klik op Alleen dit onderdeel uitvoeren, of op Alles starten.`r`n`r`n" +
    "Bij een programma opent zijn eigen verwijderprogramma; volg de stappen daarin. Met 'Stil verwijderen' gebeurt het waar mogelijk zonder vragen.`r`n" +
    "Gele regels zijn runtimes, drivers, beveiliging, Windows-onderdelen of fabrikant-software: die kun je verwijderen, maar denk eerst na.`r`n" +
    "Klik op een kolomkop om te sorteren.`r`n`r`n" +
    "Verborgen: runtimes en onderdelen van Windows die andere software nodig heeft, plus wat je zelf verbergt (rechtermuisknop > Verbergen). Vink 'Verborgen tonen' aan om ze te zien."
$script:zoekTekst = ''
$script:toonVerborgen = $false
$script:toonStore = $true
$script:stilVerwijderen = $false
$script:swSorteerVeld = 'Naam'
$script:swSorteerAflopend = $false

# Verborgen: runtimes en Windows-onderdelen (die horen er te blijven) en wat de gebruiker zelf verbergt
function Test-Verborgen($t) {
    if ([string]$t.Data.LetOp -match '^(runtime|onderdeel van Windows)') { return $true }
    $lijst = @($script:instellingen['VerborgenSoftware'])
    return ($lijst -contains [string]$t.Data.Naam)
}
function Set-Verborgen([object[]]$Taken, [bool]$Aan) {
    $lijst = New-Object System.Collections.Generic.List[string]
    foreach ($n in @($script:instellingen['VerborgenSoftware'])) { if ($n -and -not $lijst.Contains([string]$n)) { $lijst.Add([string]$n) } }
    foreach ($t in $Taken) {
        $n = [string]$t.Data.Naam
        if ($Aan) { if (-not $lijst.Contains($n)) { $lijst.Add($n) }; Set-Gekozen $t $false }
        else { [void]$lijst.Remove($n) }
    }
    $script:instellingen['VerborgenSoftware'] = [object[]]$lijst.ToArray()
    Save-Instellingen
    Update-ModuleLijst $script:modVerwijderen
}

$script:modVerwijderen.Filter = {
    param($t)
    if (-not $script:toonStore -and $t.Data.Type -eq 'Store-app') { return $false }
    if (-not $script:toonVerborgen -and (Test-Verborgen $t)) { return $false }
    $z = $script:zoekTekst
    if (-not $z) { return $true }
    return (([string]$t.Data.Naam).IndexOf($z, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
            ([string]$t.Data.Uitgever).IndexOf($z, [StringComparison]::OrdinalIgnoreCase) -ge 0)
}
$script:modVerwijderen.Sorteer = {
    param($taken)
    $veld = $script:swSorteerVeld
    $taken | Sort-Object -Property @{ Expression = { $_.Data.$veld }; Descending = $script:swSorteerAflopend }, @{ Expression = { $_.Data.Naam } }
}

# Software waar je eerst over na moet denken (wordt geel gemarkeerd)
$script:letOpRegels = @(
    @('runtime: andere software heeft dit nodig', '\bVisual C\+\+|\.NET\b|\bRuntime\b|WebView2|\bVCLibs\b|UI\.Xaml|DirectX|\bJava\b'),
    @('driver of hardware', '\bdriver|stuurprogramma|chipset|firmware|Qualcomm|Snapdragon|Adreno|Realtek|\bIntel\b|\bAMD\b|Advanced Micro Devices|Radeon|Synaptics|\bELAN\b|Dolby|Bluetooth|Touchpad|Waves'),
    @('beveiliging of netwerk', 'KPN Veilig|F-Secure|NordVPN|Tailscale|Defender|BitLocker'),
    @('onderdeel van Windows', 'Microsoft Edge|Microsoft Store|App Installer|DesktopAppInstaller|Windows Terminal|PowerShell|OneDrive|Update Health|PC Health|\bWindows\b'),
    @('fabrikant-software: eerst nagaan', 'Lenovo|Vantage|ASUS|Armoury')
)

function Get-LetOp([string]$naam, [string]$uitgever) {
    $tekst = "$naam $uitgever"
    foreach ($regel in $script:letOpRegels) {
        if ($tekst -match $regel[1]) { return $regel[0] }
    }
    return ''
}

# --- Lijst met software ophalen ---
function Get-Software {
    $lijst = New-Object System.Collections.Generic.List[object]
    $gezien = @{}
    $bronnen = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
    )
    foreach ($bron in $bronnen) {
        if (-not (Test-Path -LiteralPath $bron)) { continue }
        foreach ($sleutel in Get-ChildItem -LiteralPath $bron -ErrorAction SilentlyContinue) {
            $p = Get-ItemProperty -LiteralPath $sleutel.PSPath -ErrorAction SilentlyContinue
            if (-not $p) { continue }
            if (-not $p.DisplayName) { continue }
            if (-not ($p.UninstallString -or $p.QuietUninstallString)) { continue }
            if ($p.SystemComponent -eq 1) { continue }
            if ($p.ParentKeyName) { continue }
            if ($p.ReleaseType -in @('Update', 'Hotfix', 'Security Update')) { continue }

            $naam = ([string]$p.DisplayName).Trim()
            $dubbel = "$naam|$($p.DisplayVersion)"
            if ($gezien.ContainsKey($dubbel)) { continue }
            $gezien[$dubbel] = $true

            $datum = $null
            if ([string]$p.InstallDate -match '^\d{8}$') {
                try { $datum = [datetime]::ParseExact([string]$p.InstallDate, 'yyyyMMdd', $null) } catch { }
            }
            $mb = $null
            if ($p.EstimatedSize) { try { $mb = [math]::Round([double]$p.EstimatedSize / 1024, 1) } catch { } }

            $lijst.Add([pscustomobject]@{
                Naam           = $naam
                Uitgever       = [string]$p.Publisher
                Versie         = [string]$p.DisplayVersion
                GrootteMB      = $mb
                Datum          = $datum
                Type           = 'Programma'
                LetOp          = Get-LetOp $naam ([string]$p.Publisher)
                Sleutel        = $sleutel.PSPath
                Uninstall      = [string]$p.UninstallString
                QuietUninstall = [string]$p.QuietUninstallString
                InstallMap     = [string]$p.InstallLocation
                IsMsi          = ($p.WindowsInstaller -eq 1)
                MsiCode        = $sleutel.PSChildName
                PakketNaam     = $null
                PakketVolledig = $null
            })
        }
        Update-Scherm
    }

    # Store-apps: alleen apps die in het Startmenu staan (geen onzichtbare onderdelen)
    $startNamen = @{}
    try {
        foreach ($app in Get-StartApps) {
            if ([string]$app.AppID -match '^([^!]+)!') {
                $familie = $Matches[1]
                if (-not $startNamen.ContainsKey($familie)) { $startNamen[$familie] = $app.Name }
            }
        }
    } catch { }
    foreach ($pak in Get-AppxPackage -ErrorAction SilentlyContinue) {
        if ($pak.IsFramework -or $pak.NonRemovable -or $pak.IsResourcePackage) { continue }
        if ([string]$pak.SignatureKind -ne 'Store') { continue }
        if (-not $startNamen.ContainsKey($pak.PackageFamilyName)) { continue }
        Update-Scherm
        $naam = [string]$startNamen[$pak.PackageFamilyName]
        $uitgever = ''
        try {
            $manifest = Join-Path ([string]$pak.InstallLocation) 'AppxManifest.xml'
            $xml = New-Object System.Xml.XmlDocument
            $xml.Load($manifest)
            $weergaveNaam = [string]$xml.Package.Properties.PublisherDisplayName
            if ($weergaveNaam -and $weergaveNaam -notmatch '^ms-resource:') { $uitgever = $weergaveNaam }
        } catch { }
        if (-not $uitgever) {
            $uitgever = [string]$pak.Publisher
            if ($uitgever -match 'CN=([^,]+)') { $uitgever = $Matches[1].Trim('"') }
        }
        $lijst.Add([pscustomobject]@{
            Naam           = $naam
            Uitgever       = $uitgever
            Versie         = [string]$pak.Version
            GrootteMB      = $null
            Datum          = $null
            Type           = 'Store-app'
            LetOp          = Get-LetOp "$naam $($pak.Name)" $uitgever
            Sleutel        = $null
            Uninstall      = $null
            QuietUninstall = $null
            InstallMap     = $null
            IsMsi          = $false
            MsiCode        = $null
            PakketNaam     = $pak.Name
            PakketVolledig = $pak.PackageFullName
            AppMap         = [string]$pak.InstallLocation
            PakketFamilie  = [string]$pak.PackageFamilyName
        })
    }
    return $lijst
}

# --- Verwijderen ---
function Split-Opdracht([string]$opdracht) {
    $opdracht = [Environment]::ExpandEnvironmentVariables($opdracht.Trim())
    if ($opdracht.StartsWith('"')) {
        $eind = $opdracht.IndexOf('"', 1)
        if ($eind -gt 1) { return @($opdracht.Substring(1, $eind - 1), $opdracht.Substring($eind + 1).Trim()) }
    }
    $woorden = $opdracht -split '\s+', 2
    if ($woorden[0] -notmatch '\\') {
        $rest = ''
        if ($woorden.Count -gt 1) { $rest = $woorden[1] }
        return @($woorden[0], $rest)
    }
    $m = [regex]::Match($opdracht, '^(.+?\.(exe|cmd|bat|com))(\s+(.*))?$', 'IgnoreCase')
    if ($m.Success) { return @($m.Groups[1].Value, $m.Groups[4].Value) }
    return @($opdracht, '')
}

function Wait-OpProcessen([int]$hoofdId, [datetime]$start) {
    # Wacht op het verwijderprogramma en op processen die het zelf start
    # (veel verwijderprogramma's kopieren zich naar TEMP en stoppen meteen).
    $negeer = @('msedge.exe', 'chrome.exe', 'firefox.exe', 'brave.exe', 'opera.exe', 'iexplore.exe', 'explorer.exe')
    $wachtrij = New-Object System.Collections.Generic.Queue[int]
    $wachtrij.Enqueue($hoofdId)
    $gehad = @{}
    while ($wachtrij.Count -gt 0) {
        $id = $wachtrij.Dequeue()
        if ($gehad.ContainsKey($id)) { continue }
        $gehad[$id] = $true
        while (Get-Process -Id $id -ErrorAction SilentlyContinue) { Wait-Even 0.3 }
        $kinderen = Get-CimInstance -ClassName Win32_Process -Filter "ParentProcessId = $id" -ErrorAction SilentlyContinue
        foreach ($k in $kinderen) {
            if ($negeer -contains ([string]$k.Name).ToLower()) { continue }
            if ($k.CreationDate -ge $start.AddSeconds(-2)) { $wachtrij.Enqueue([int]$k.ProcessId) }
        }
    }
}

function Start-Verwijderen($item, [bool]$stil) {
    if ($item.Type -eq 'Store-app') {
        try {
            Remove-AppxPackage -Package $item.PakketVolledig -ErrorAction Stop
            return @{ Code = 0; Opmerking = ''; Opdracht = "Remove-AppxPackage $($item.PakketVolledig)" }
        } catch {
            return @{ Code = -1; Opmerking = $_.Exception.Message; Opdracht = "Remove-AppxPackage $($item.PakketVolledig)" }
        }
    }

    $msiCode = $null
    if ($item.IsMsi -or $item.Uninstall -match 'msiexec') {
        $m = [regex]::Match([string]$item.Uninstall, '\{[0-9A-Fa-f\-]{36}\}')
        if ($m.Success) { $msiCode = $m.Value }
        elseif ([string]$item.MsiCode -match '^\{[0-9A-Fa-f\-]{36}\}$') { $msiCode = $item.MsiCode }
    }

    if ($msiCode) {
        $bestand = "$env:SystemRoot\System32\msiexec.exe"
        $argumenten = "/x $msiCode /norestart"
        if ($stil) { $argumenten += ' /qn' }
    } elseif ($stil -and $item.QuietUninstall) {
        $bestand, $argumenten = Split-Opdracht $item.QuietUninstall
    } else {
        $bestand, $argumenten = Split-Opdracht $item.Uninstall
    }
    $opdracht = "$bestand $argumenten".Trim()

    $param = @{ FilePath = $bestand; PassThru = $true; ErrorAction = 'Stop' }
    if ($argumenten) { $param.ArgumentList = $argumenten }
    if ([IO.Path]::IsPathRooted($bestand) -and (Test-Path -LiteralPath $bestand)) {
        $param.WorkingDirectory = Split-Path -Parent $bestand
    }

    $start = Get-Date
    try {
        $proc = Start-Process @param
    } catch {
        $fout = $_.Exception
        $geblokkeerd = $false
        $ex = $fout
        while ($ex) {
            if (($ex -is [System.ComponentModel.Win32Exception] -and $ex.NativeErrorCode -eq 4551) -or
                ($ex.Message -match 'toepassingsbeheer|Application Control|integrity policy')) { $geblokkeerd = $true }
            $ex = $ex.InnerException
        }
        return @{ Code = -1; Opmerking = "kon niet starten: $($fout.Message)"; Opdracht = $opdracht; Geblokkeerd = $geblokkeerd }
    }
    if (-not $proc) { return @{ Code = 0; Opmerking = ''; Opdracht = $opdracht } }
    try { $null = $proc.Handle } catch { }
    Wait-OpProcessen $proc.Id $start
    $code = $null
    try { $proc.WaitForExit(); $code = $proc.ExitCode } catch { }
    return @{ Code = $code; Opmerking = ''; Opdracht = $opdracht }
}

# --- Handmatig opruimen als Smart App Control het verwijderprogramma blokkeert ---
function Get-ProgrammaMap($item) {
    $map = [string]$item.InstallMap
    if (-not $map -and $item.Uninstall) {
        $bestand = (Split-Opdracht $item.Uninstall)[0]
        if ([IO.Path]::IsPathRooted($bestand)) { $map = Split-Path -Parent $bestand }
    }
    if (-not $map) { return $null }
    $map = [Environment]::ExpandEnvironmentVariables($map.Trim().Trim('"')).TrimEnd('\')
    if (-not (Test-Path -LiteralPath $map -PathType Container)) { return $null }
    # Alleen een eigen map direct onder Program Files of AppData\Local\Programs, nooit hoger
    $bases = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, ${env:ProgramFiles(Arm)}, (Join-Path $env:LOCALAPPDATA 'Programs')) | Where-Object { $_ }
    $ouder = (Split-Path -Parent $map).TrimEnd('\')
    foreach ($basis in $bases) {
        if ($ouder -ieq $basis.TrimEnd('\')) { return $map }
    }
    return $null
}

function Invoke-HandmatigOpruimen($item, [string]$map) {
    $gedaan = New-Object System.Collections.Generic.List[string]
    $prefix = $map + '\'

    # 1. Draaiende processen uit de map stoppen
    foreach ($pr in Get-Process -ErrorAction SilentlyContinue) {
        $pad = $null
        try { $pad = $pr.Path } catch { }
        if ($pad -and $pad.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
            try { Stop-Process -Id $pr.Id -Force -ErrorAction Stop; $gedaan.Add("Proces gestopt: $($pr.Name)") }
            catch { $gedaan.Add("Proces niet te stoppen: $($pr.Name)") }
        }
    }

    # 2. Services uit de map
    foreach ($svc in Get-CimInstance -ClassName Win32_Service -ErrorAction SilentlyContinue) {
        if ([string]$svc.PathName -and ([string]$svc.PathName).IndexOf($map, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            try { Stop-Service -Name $svc.Name -Force -ErrorAction SilentlyContinue } catch { }
            & sc.exe delete $svc.Name | Out-Null
            $gedaan.Add("Service verwijderd: $($svc.Name)")
        }
    }
    Wait-Even 1

    # 3. Geplande taken die iets uit de map starten
    foreach ($taak in Get-ScheduledTask -ErrorAction SilentlyContinue) {
        foreach ($actie in @($taak.Actions)) {
            $exe = [Environment]::ExpandEnvironmentVariables([string]$actie.Execute).Trim('"')
            if ($exe -and $exe.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
                try {
                    Unregister-ScheduledTask -TaskName $taak.TaskName -TaskPath $taak.TaskPath -Confirm:$false -ErrorAction Stop
                    $gedaan.Add("Geplande taak verwijderd: $($taak.TaskPath)$($taak.TaskName)")
                } catch { $gedaan.Add("Geplande taak niet te verwijderen: $($taak.TaskName)") }
                break
            }
        }
    }

    # 4. Automatisch opstarten (Run-sleutels)
    $runSleutels = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
    )
    foreach ($rs in $runSleutels) {
        if (-not (Test-Path -LiteralPath $rs)) { continue }
        $sleutel = Get-Item -LiteralPath $rs
        foreach ($naam in $sleutel.GetValueNames()) {
            $waarde = [string]$sleutel.GetValue($naam)
            if ($waarde -and $waarde.IndexOf($map, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                Remove-ItemProperty -LiteralPath $rs -Name $naam -ErrorAction SilentlyContinue
                $gedaan.Add("Opstartitem verwijderd: $naam")
            }
        }
    }

    # 5. Snelkoppelingen in Startmenu en op bureaublad
    $shell = New-Object -ComObject WScript.Shell
    $wortels = @(
        [Environment]::GetFolderPath('CommonStartMenu'), [Environment]::GetFolderPath('StartMenu'),
        [Environment]::GetFolderPath('CommonDesktopDirectory'), [Environment]::GetFolderPath('Desktop')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
    $beschermd = @()
    foreach ($w in $wortels) { $beschermd += $w.TrimEnd('\'); $beschermd += (Join-Path $w 'Programs'); $beschermd += (Join-Path $w 'Programs\Startup') }
    foreach ($w in $wortels) {
        foreach ($lnk in Get-ChildItem -LiteralPath $w -Filter '*.lnk' -Recurse -ErrorAction SilentlyContinue) {
            $doel = $null
            try { $doel = $shell.CreateShortcut($lnk.FullName).TargetPath } catch { }
            if ($doel -and $doel.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
                Remove-Item -LiteralPath $lnk.FullName -Force -ErrorAction SilentlyContinue
                $gedaan.Add("Snelkoppeling verwijderd: $($lnk.FullName)")
                $ouderMap = $lnk.DirectoryName.TrimEnd('\')
                if (($beschermd -notcontains $ouderMap) -and -not (Get-ChildItem -LiteralPath $ouderMap -Force -ErrorAction SilentlyContinue)) {
                    Remove-Item -LiteralPath $ouderMap -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }

    # 6. De programmamap zelf
    try {
        Remove-Item -LiteralPath $map -Recurse -Force -ErrorAction Stop
        $gedaan.Add("Map verwijderd: $map")
    } catch {
        $gedaan.Add("Map niet helemaal verwijderd: $($_.Exception.Message)")
    }

    # 7. Vermelding in de lijst met programma's (alleen als de map echt weg is)
    if (-not (Test-Path -LiteralPath $map)) {
        Remove-Item -LiteralPath $item.Sleutel -Recurse -Force -ErrorAction SilentlyContinue
        $gedaan.Add('Vermelding in de lijst met programma''s verwijderd')
    } else {
        $gedaan.Add('Vermelding blijft staan, omdat de map nog bestaat')
    }
    return $gedaan
}

function Test-NogAanwezig($item) {
    if ($item.Type -eq 'Store-app') {
        return [bool](Get-AppxPackage -Name $item.PakketNaam -ErrorAction SilentlyContinue)
    }
    return (Test-Path -LiteralPath $item.Sleutel)
}

# Actie per regel: geeft een tekst terug bij succes, gooit een fout als het niet lukte
$actVerwijderen = {
    param($d)
    $stil = [bool]$script:stilVerwijderen
    Set-Status $(if ($d.Type -eq 'Store-app') { 'Store-app verwijderen...' } elseif ($stil) { 'Stil verwijderen...' } else { 'Het verwijderprogramma is geopend: volg de stappen daarin.' })
    $r = Start-Verwijderen $d $stil
    if ($r.Opdracht) { Write-Log "Opdracht: $($r.Opdracht)" }

    if ($r.Geblokkeerd) {
        Write-Log 'Verwijderprogramma geblokkeerd door Smart App Control.'
        $map = Get-ProgrammaMap $d
        if (-not $map) {
            $r.Opmerking = 'Smart App Control blokkeert het verwijderprogramma, en de programmamap is niet veilig vast te stellen. Niets opgeruimd.'
        } else {
            $vraag = "Smart App Control blokkeert het verwijderprogramma van $($d.Naam).`n`n" +
                     "Wil je het handmatig opruimen? Dan worden verwijderd:`n" +
                     "- de map $map`n" +
                     "- processen, services, geplande taken, opstartitems en snelkoppelingen die naar die map wijzen`n" +
                     "- de vermelding in de lijst met programma's`n`n" +
                     "Instellingen in AppData blijven staan."
            if (Show-Vraag $vraag 'Warning') {
                Set-Status 'Handmatig opruimen...'
                foreach ($regel in Invoke-HandmatigOpruimen $d $map) { Write-Log $regel }
                $r.Handmatig = $true
                $r.Code = 0
            } else {
                $r.Opmerking = 'Smart App Control blokkeert het verwijderprogramma; handmatig opruimen overgeslagen'
            }
        }
    }

    $code = $r.Code
    $nog = Test-NogAanwezig $d
    if (-not $nog -and $r.Handmatig) { return 'Handmatig opgeruimd (het verwijderprogramma werd geblokkeerd).' }
    if ($nog -and $r.Handmatig) { throw 'Deels opgeruimd, zie logboek.' }
    if (-not $nog) {
        if ($code -in @(3010, 1641)) {
            $script:herstartNodig = $true; $script:herstartReden.Add('software verwijderen')
            return 'Verwijderd; herstart nodig om af te ronden.'
        }
        return 'Verwijderd.'
    }
    if ($code -in @(3010, 1641)) {
        $script:herstartNodig = $true; $script:herstartReden.Add('software verwijderen')
        return 'Herstart nodig om af te ronden.'
    }
    if ($code -eq 1602) { throw 'Geannuleerd in het verwijderprogramma.' }
    if ($code -eq 1618) { throw 'Er liep al een andere installatie; probeer het later opnieuw.' }
    if ($code -eq -1) { throw $r.Opmerking }
    throw "Nog aanwezig (afsluitcode $code): geannuleerd of mislukt."
}

# Inlezen gebeurt in een eigen werkruimte, zodat het venster meteen bruikbaar is
$script:rsSW = $null
function Start-SoftwareScan {
    $M = $script:modVerwijderen
    if ($M.Scannen) { return }
    if (-not $script:rsSW) { $script:rsSW = New-Werkruimte 'STA' }
    if ($M.Extra.Grootte) {
        # grootte-meting van de vorige lijst afbreken; de werkruimte is maar voor een ding tegelijk
        try { $M.Extra.Grootte.PS.Stop(); $M.Extra.Grootte.PS.Dispose() } catch { }
        $M.Extra.Grootte = $null
    }
    $M.Scannen = $true
    $M.Extra.Start = Get-Date
    $M.Extra.Grootte = $null
    if ($M.InfoLabel -and -not $M.Extra['Voorlopig']) { $M.InfoLabel.Text = 'Lijst met software laden...'; $M.InfoLabel.ForeColor = $script:kPetrol }
    $code = "param(`$regels)`n`$script:letOpRegels = `$regels`nfunction Update-Scherm { }`n" + (Get-FunctieCode @('Get-LetOp', 'Get-Software')) + "`nGet-Software"
    $M.Extra.Zoek = Start-InWerkruimte $script:rsSW ([scriptblock]::Create($code)) @(, $script:letOpRegels)
    Update-Tellers
}

# Bij het starten: de bewaarde lijst meteen tonen (met alles erop en eraan, dus aanvinken kan meteen)
function Restore-SoftwareCache {
    $M = $script:modVerwijderen
    $pad = Join-Path $script:werkMap 'laatste-software.xml'
    if (-not (Test-Path -LiteralPath $pad)) { return }
    try {
        $item = Get-Item -LiteralPath $pad
        if ($item.LastWriteTime -lt (Get-Date).AddDays(-14)) { return }
        Build-SoftwareTaken @(Import-Clixml -LiteralPath $pad)
        $M.Extra['Voorlopig'] = $item.LastWriteTime
        $M.Info = 'Lijst van {0:dd-MM HH:mm}; BitFit leest hem opnieuw in...' -f $item.LastWriteTime
        Update-ModuleLijst $M
        if ($M.InfoLabel) { $M.InfoLabel.Text = $M.Info; $M.InfoLabel.ForeColor = $script:kPetrol }
    } catch { Write-Log "Bewaarde softwarelijst laden: $($_.Exception.Message)" }
}

# Wordt elke seconde aangeroepen
function Test-SoftwareScan {
    $M = $script:modVerwijderen
    if ($M.Scannen -and $M.Extra.Zoek.Handle.IsCompleted) {
        $M.Scannen = $false
        $r = Receive-Werkruimte $M.Extra.Zoek
        if ($r.Fout -and $r.Uit.Count -eq 0) {
            Write-Log "Software inlezen: $($r.Fout)"
            $M.Info = "De lijst kon niet worden ingelezen: $($r.Fout)"
        } else {
            Build-SoftwareTaken $r.Uit
            # Bewaren, zodat de lijst bij de volgende start meteen klaarstaat
            try { if (-not (Test-Path -LiteralPath $script:werkMap)) { [void](New-Item -ItemType Directory -Path $script:werkMap -Force) }; @($r.Uit) | Export-Clixml -LiteralPath (Join-Path $script:werkMap 'laatste-software.xml') -Depth 4 } catch { }
        }
        $M.Extra['Voorlopig'] = $null
        $M.Gescand = $true
        Update-ModuleLijst $M
        if ($M.InfoLabel) { $M.InfoLabel.Text = $M.Info; $M.InfoLabel.ForeColor = $script:kGrijs }
        Write-Opstart 'lijst met software'
        Start-StoreGrootte
    }
    if ($M.Extra.Grootte -and $M.Extra.Grootte.Handle.IsCompleted) {
        $r = Receive-Werkruimte $M.Extra.Grootte
        $M.Extra.Grootte = $null
        $maten = @{}
        foreach ($x in $r.Uit) { if ($x -and $x.Id) { $maten[$x.Id] = $x } }
        foreach ($t in $M.Taken) {
            if ($t.Data.Type -ne 'Store-app' -or -not $maten.ContainsKey($t.Data.PakketVolledig)) { continue }
            $x = $maten[$t.Data.PakketVolledig]
            $t.Data.GrootteMB = [Math]::Round(($x.App + $x.Gegevens) / 1MB, 1)
            $t.Kolommen[2] = '{0:N1}' -f $t.Data.GrootteMB
            $t.Toelichting = $t.Toelichting -replace "`r`nGrootte: [^`r]*", ''
            $t.Toelichting = $t.Toelichting -replace "(Soort: Store-app)", ("`$1`r`nGrootte: {0:N1} MB (app {1:N1} MB + gegevens {2:N1} MB)" -f $t.Data.GrootteMB, ($x.App / 1MB), ($x.Gegevens / 1MB))
            if ($t.Item -and $t.Item.ListView) { $t.Item.SubItems[3].Text = $t.Kolommen[2] }
        }
        Write-Log 'Software verwijderen: grootte van Store-apps bepaald.'
    }
}

# Grootte van Store-apps: de app-map plus de eigen gegevens in AppData\Local\Packages
function Start-StoreGrootte {
    $M = $script:modVerwijderen
    $lijst = @(foreach ($t in $M.Taken) {
        if ($t.Data.Type -eq 'Store-app' -and $t.Data.AppMap) {
            @{ Id = $t.Data.PakketVolledig; App = $t.Data.AppMap; Gegevens = (Join-Path $env:LOCALAPPDATA "Packages\$($t.Data.PakketFamilie)") }
        }
    })
    if ($lijst.Count -eq 0) { return }
    $blok = {
        param($lijst)
        function Get-Som([string]$Pad) {
            if (-not $Pad -or -not (Test-Path -LiteralPath $Pad)) { return [double]0 }
            $s = (Get-ChildItem -LiteralPath $Pad -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
            return [double]$s
        }
        foreach ($a in $lijst) {
            [pscustomobject]@{ Id = $a.Id; App = (Get-Som $a.App); Gegevens = (Get-Som $a.Gegevens) }
        }
    }
    $M.Extra.Grootte = Start-InWerkruimte $script:rsSW $blok @(, $lijst)
}

function Build-SoftwareTaken([object[]]$Lijst) {
    $M = $script:modVerwijderen
    $oud = @{}
    foreach ($t in $M.Taken) { if ($t.Status -eq 'Mislukt') { $oud["$($t.Data.Naam)|$($t.Data.Versie)"] = $t } }
    $gekozen = @{}
    foreach ($t in $M.Taken) { if ($t.Gekozen) { $gekozen["$($t.Data.Naam)|$($t.Data.Versie)"] = $true } }
    $M.Taken.Clear()
    foreach ($s in $Lijst) {
        if (-not $s -or -not $s.Naam) { continue }
        $toel = "Uitgever: $($s.Uitgever)`r`nVersie: $($s.Versie)`r`nSoort: $($s.Type)"
        if ($s.Datum) { $toel += "`r`nGeinstalleerd: {0:dd-MM-yyyy}" -f $s.Datum }
        if ($null -ne $s.GrootteMB) { $toel += "`r`nGrootte: {0:N1} MB" -f $s.GrootteMB }
        if ($s.LetOp) { $toel += "`r`n`r`nLET OP: $($s.LetOp). Je kunt het verwijderen, maar denk eerst na." }
        if ($s.Type -eq 'Store-app') {
            $toel += "`r`n`r`nWordt direct verwijderd, inclusief de gegevens van de app. Terugzetten kan via de Microsoft Store."
        } else {
            $toel += "`r`n`r`nBij uitvoeren opent het eigen verwijderprogramma; volg de stappen daarin. Sommige vragen of je je instellingen of gegevens wilt bewaren. Met 'Stil verwijderen' krijg je die vraag niet."
        }
        $kol = @($s.Uitgever, $s.Versie,
            $(if ($null -ne $s.GrootteMB) { '{0:N1}' -f $s.GrootteMB } elseif ($s.Type -eq 'Store-app') { '...' } else { '' }),
            $(if ($s.Datum) { '{0:dd-MM-yyyy}' -f $s.Datum } else { '' }),
            $s.LetOp)
        $sleutel = "$($s.Naam)|$($s.Versie)"
        New-Taak -Module $M -Groep $s.Type -Titel $s.Naam -Toelichting $toel -Kolommen $kol -Actie $script:actVerwijderen -Data $s `
            -Achtergrond $(if ($s.LetOp) { $script:kLetOp } else { $null }) -Gekozen ([bool]$gekozen[$sleutel])
        $vorig = $oud[$sleutel]
        if ($vorig) { $nieuw = $M.Taken[$M.Taken.Count - 1]; $nieuw.Status = 'Mislukt'; $nieuw.Resultaat = $vorig.Resultaat; $nieuw.Duur = $vorig.Duur }
    }
    $nProg = @($M.Taken | Where-Object { $_.Data.Type -eq 'Programma' }).Count
    $nApp = $M.Taken.Count - $nProg
    $M.Info = '{0} programma''s en {1} Store-apps gevonden ({2:HH:mm}).' -f $nProg, $nApp, (Get-Date)
    Write-Log "Software verwijderen: $($M.Info)"
}

# Na uitvoeren: lijst opnieuw inlezen, zodat verwijderde programma's verdwijnen
$script:modVerwijderen.Na = {
    param($taken)
    Set-Status 'Lijst met software opnieuw inlezen...'
    Start-SoftwareScan
}

# ================================================================== softwarelijst bewaren en terugzetten
# winget export/import: een lijst van de programma's die winget kent, om ze na een nieuwe installatie
# van Windows in een keer terug te zetten. Daarnaast een leesbare lijst van alle programma's, ook die
# winget niet kent (die moet je dan zelf installeren).
function Save-Softwarelijst {
    $wg = Get-WingetPad
    if (-not $wg) { Show-Melding 'winget is niet gevonden op deze pc; de lijst kan niet worden gemaakt.' 'Warning'; return }
    $dlg = New-Object System.Windows.Forms.SaveFileDialog
    $dlg.Title = 'Softwarelijst bewaren'
    $dlg.Filter = 'Softwarelijst (*.json)|*.json'
    $dlg.InitialDirectory = $script:werkMap
    $dlg.FileName = 'Softwarelijst {0} {1:yyyy-MM-dd}.json' -f $env:COMPUTERNAME, (Get-Date)
    if ($dlg.ShowDialog() -ne 'OK') { return }
    $pad = $dlg.FileName
    Set-Bezig $true
    try {
        Set-Status 'Softwarelijst maken met winget...'
        $code = Invoke-OpAchtergrond -MaxMinuten 5 -Argumenten @($wg, $pad) -Blok {
            $p = Start-Process -FilePath $args[0] -ArgumentList "export -o `"$($args[1])`" --accept-source-agreements --disable-interactivity" -WindowStyle Hidden -PassThru -Wait
            $p.ExitCode
        }
        if (-not (Test-Path -LiteralPath $pad)) { throw "winget heeft geen lijst gemaakt (code $(@($code)[0]))." }
        $aantal = 0
        try { $j = Get-Content -LiteralPath $pad -Raw -Encoding UTF8 | ConvertFrom-Json; foreach ($b in @($j.Sources)) { $aantal += @($b.Packages).Count } } catch { }
        # Leesbare lijst van alles wat er staat
        $txt = [IO.Path]::ChangeExtension($pad, '.txt')
        $alles = @($script:modVerwijderen.Taken | Where-Object { $_.Data } | Sort-Object Titel)
        $regels = @("Software op $env:COMPUTERNAME, $('{0:dd-MM-yyyy HH:mm}' -f (Get-Date))", "Gemaakt met BitFit $script:versieNaam van VitAll IT.", '',
            "Met BitFit (Software verwijderen > Softwarelijst > Software terugzetten) zet je de $aantal programma's uit het .json-bestand in een keer terug.",
            'Programma''s die winget niet kent, staan hieronder wel maar moet je zelf opnieuw installeren.', '')
        foreach ($t in $alles) { $regels += ('{0}  |  {1}  |  {2}' -f $t.Titel, [string]$t.Data.Versie, [string]$t.Data.Uitgever) }
        [IO.File]::WriteAllLines($txt, $regels, (New-Object System.Text.UTF8Encoding $true))
        Write-Log "Softwarelijst bewaard: $pad ($aantal via winget, $($alles.Count) in totaal)."
        Show-Melding ("Bewaard:`r`n{0}`r`n`r`nwinget kan hiermee {1} programma's terugzetten. In de leesbare lijst ernaast (.txt) staan alle {2} programma's, ook die je zelf opnieuw moet installeren.`r`n`r`nZet beide bestanden buiten deze pc (NAS, USB-stick of OneDrive): bij een nieuwe installatie van Windows is de map Documenten anders leeg." -f $pad, $aantal, $alles.Count)
        Start-Process explorer.exe -ArgumentList ('/select,"{0}"' -f $pad)
    } catch {
        Show-Melding "De softwarelijst kon niet worden gemaakt: $($_.Exception.Message)" 'Warning'
    } finally { Set-Bezig $false }
}

function Restore-Softwarelijst {
    $wg = Get-WingetPad
    if (-not $wg) { Show-Melding 'winget is niet gevonden op deze pc; terugzetten kan niet.' 'Warning'; return }
    if ($script:bezig) { Show-Melding 'BitFit is nog bezig. Probeer het zo meteen opnieuw.'; return }
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = 'Softwarelijst kiezen'
    $dlg.Filter = 'Softwarelijst (*.json)|*.json'
    $dlg.InitialDirectory = $script:werkMap
    if ($dlg.ShowDialog() -ne 'OK') { return }
    $pad = $dlg.FileName
    $namen = @()
    try { $j = Get-Content -LiteralPath $pad -Raw -Encoding UTF8 | ConvertFrom-Json; foreach ($b in @($j.Sources)) { $namen += @($b.Packages | ForEach-Object { [string]$_.PackageIdentifier }) } } catch { }
    if (-not $namen.Count) { Show-Melding 'In dit bestand staan geen programma''s die winget kan terugzetten.' 'Warning'; return }
    if (-not (Show-Vraag ("In de lijst staan {0} programma's. winget installeert wat nog ontbreekt; wat er al staat, slaat het over.`r`n`r`nDit kan lang duren (tien minuten tot een uur). Sommige programma's kunnen een venster of vraag tonen.`r`n`r`nStarten?" -f $namen.Count))) { return }
    $uitBestand = Join-Path $env:TEMP ('bitfit-import-{0}.txt' -f ([guid]::NewGuid().ToString('N').Substring(0, 8)))
    Set-Bezig $true
    try {
        Write-Log "Software terugzetten uit $pad ($($namen.Count) programma's)."
        $p = Start-Process -FilePath $wg -ArgumentList "import -i `"$pad`" --ignore-unavailable --accept-package-agreements --accept-source-agreements --disable-interactivity" -WindowStyle Hidden -PassThru -RedirectStandardOutput $uitBestand
        [void]$p.Handle
        $volgende = Get-Date
        while (-not $p.HasExited) {
            Wait-Even 0.3
            if ((Get-Date) -ge $volgende -and (Test-Path -LiteralPath $uitBestand)) {
                $volgende = (Get-Date).AddSeconds(1)
                try { $l = @(Get-Content -LiteralPath $uitBestand -Tail 5 -Encoding UTF8 -ErrorAction Stop | ForEach-Object { Get-SchoneRegel $_ } | Where-Object { $_ }); if ($l.Count) { Set-Status "Terugzetten: $($l[-1])" } } catch { }
            }
        }
        $uit = @(Get-Content -LiteralPath $uitBestand -Encoding UTF8 -ErrorAction SilentlyContinue | ForEach-Object { Get-SchoneRegel $_ } | Where-Object { $_ })
        foreach ($r in $uit) { Write-Log "    $r" }
        Remove-Item -LiteralPath $uitBestand -Force -ErrorAction SilentlyContinue
        Show-Melding ("Klaar (winget-code {0}).`r`n`r`nIn het logboek staat per programma wat er gebeurd is. Programma's die winget niet kent, staan in de leesbare lijst (.txt) naast het .json-bestand; die installeer je zelf." -f $p.ExitCode)
    } catch {
        Show-Melding "Terugzetten lukte niet: $($_.Exception.Message)" 'Warning'
    } finally {
        Set-Bezig $false
        Start-SoftwareScan
    }
}

# ================================================================== onderdeel 3: Windows versnellen
$script:modVersnellen = New-Module 'versnellen' 'Windows versnellen' 3 `
    'Suggesties om deze pc sneller te maken. Er verandert niets tot je uitvoert; wijzigingen zijn terug te draaien.' `
    @('Wat', 'Effect', 'Risico', 'Soort', 'Status', 'Tijd') `
    @(470, 66, 66, 140, 80, 56)
$script:categorieVolgorde = @('Opstarten', 'Processen', 'Opslag', 'Services', 'Instellingen', 'Beveiliging', 'Onderhoud')
$script:categorieNaam = @{
    'Opstarten'    = 'Programma''s die automatisch starten bij aanmelden'
    'Processen'    = 'Geheugen, en programma''s die op dit moment veel vragen'
    'Opslag'       = 'Opslagruimte'
    'Services'     = 'Windows-services die automatisch starten'
    'Instellingen' = 'Instellingen'
    'Beveiliging'  = 'Beveiliging'
    'Onderhoud'    = 'Onderhoud'
}
$script:modVersnellen.Groepen = @(foreach ($c in $script:categorieVolgorde) { , @($c, $script:categorieNaam[$c]) })
$script:modVersnellen.PictogramBron = '%SystemRoot%\System32\perfmon.exe,0'
$script:modVersnellen.Legenda = "Vink aan wat BitFit mag doen.`r`n`r`n" +
    "Effect: hoeveel sneller de pc er waarschijnlijk van wordt (Hoog, Middel of Klein).`r`n" +
    "Risico: Geen of Laag = veilig. Middel = lees de uitleg. Hoog = liever laten staan.`r`n" +
    "Grijze regels zijn adviezen: die doe je zelf. Bij sommige brengt de knop rechtsonder je er direct naartoe."
$script:modVersnellen.Sorteer = {
    param($taken)
    $rang = @{ 'Hoog' = 0; 'Middel' = 1; 'Klein' = 2; 'Geen' = 3 }
    $taken | Sort-Object @{ Expression = { [int]$_.Data.Volgorde } }, @{ Expression = { -not $_.KanUitvoeren } }, @{ Expression = { $rang[$_.Data.Impact] } }, @{ Expression = { $_.Titel } }
}

# ================================================================== onderdeel 4: Hardware versnellen
# Aantal adviezen dat iets oplevert (zonder de conclusie en zonder regels die alleen 'in orde' melden)
function Get-UpgradeAantal {
    return @($script:modHardware.Taken | Where-Object { $_.Data.Impact -ne 'Geen' -and $_.Data.Volgorde -ne 1 }).Count
}
# Alleen advies. De gegevens komen uit dezelfde analyse als Windows versnellen.
$script:modHardware = New-Module 'hardware' 'Hardware versnellen' 4 `
    'Wat maakt deze pc merkbaar sneller: gratis instellingen, onderhoud of een upgrade, en wat kost dat? Alleen advies: BitFit koopt of verandert hier niets.' `
    @('Wat', 'Snelheidswinst', 'Kosten-baten', 'Kosten', 'Status', 'Tijd') `
    @(430, 100, 230, 140, 0, 0)
$script:modHardware.Groepen = @(, @('Hardware', 'Onderdelen van deze pc, van belangrijk naar minder belangrijk'))
$script:modHardware.Snelkoppeling = 'Hardware versnellen'
$script:modHardware.Legenda = "Alleen advies: dit doe je zelf (of laat je doen). BitFit koopt of verandert niets.`r`n`r`n" +
    "Snelheidswinst: hoeveel sneller de pc er merkbaar van wordt (Hoog, Middel, Klein of Geen). Klik op de kolomkop om hierop te sorteren; klik op Wat voor de gewone volgorde.`r`n" +
    "Kosten-baten: of het geld en moeite waard is. Prijzen zijn een indicatie (december 2026).`r`n" +
    "Bij sommige regels staat rechts een knop, bijvoorbeeld om de snelheid van je schijven te meten. Dubbelklikken op zo'n regel werkt ook."
# Standaard op volgorde van onderdelen; na een klik op de kolomkop Snelheidswinst op winst
$script:hwSorteer = ''
$script:modHardware.Extra['Inklappen'] = $true
$script:modHardware.Extra['InklapUit'] = { $script:hwSorteer -ne '' }
$script:modHardware.Sorteer = {
    param($taken)
    $rang = @{ 'Hoog' = 0; 'Middel' = 1; 'Klein' = 2; 'Geen' = 3 }
    if ($script:hwSorteer -eq '') {
        return ($taken | Sort-Object @{ Expression = { [int]$_.Data.Volgorde } }, @{ Expression = { $_.Titel } })
    }
    $af = ($script:hwSorteer -eq 'winst-af')
    # De conclusie blijft bovenaan
    $taken | Sort-Object @{ Expression = { if ([int]$_.Data.Volgorde -eq 1) { 0 } else { 1 } } },
        @{ Expression = { $r = $rang[[string]$_.Data.Impact]; if ($null -eq $r) { $r = 4 }; if ($af) { $r } else { -$r } } },
        @{ Expression = { [int]$_.Data.Volgorde } }
}

function Get-MapGrootte {
    param([string]$Pad, [datetime]$OuderDan = [datetime]::MaxValue)
    if (-not $Pad -or -not (Test-Path -LiteralPath $Pad)) { return [double]0 }
    $som = [double]0; $n = 0
    Get-ChildItem -LiteralPath $Pad -Recurse -File -Force -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_.LastWriteTime -lt $OuderDan) { $som += $_.Length }
        $n++
        if (($n % 500) -eq 0) { Update-Scherm }
    }
    return $som
}

function Remove-OudeInhoud {
    # Verwijdert bestanden ouder dan $Grens. Volgt nooit koppelingen (junctions/symlinks)
    # en slaat bestanden die in gebruik zijn stil over.
    param([string]$Map, [datetime]$Grens)
    Update-Scherm
    $vrij = [double]0
    foreach ($item in @(Get-ChildItem -LiteralPath $Map -Force -ErrorAction SilentlyContinue)) {
        if (([int]$item.Attributes -band 1024) -ne 0) { continue }   # ReparsePoint
        if ($item.PSIsContainer) {
            $vrij += Remove-OudeInhoud -Map $item.FullName -Grens $Grens
            $leeg = -not (Get-ChildItem -LiteralPath $item.FullName -Force -ErrorAction SilentlyContinue | Select-Object -First 1)
            if ($leeg -and $item.LastWriteTime -lt $Grens) {
                Remove-Item -LiteralPath $item.FullName -Force -ErrorAction SilentlyContinue
            }
        } elseif ($item.LastWriteTime -lt $Grens) {
            $len = $item.Length
            try { Remove-Item -LiteralPath $item.FullName -Force -ErrorAction Stop; $vrij += $len } catch { }
        }
    }
    return $vrij
}

function Invoke-ProgrammaWacht([string]$Bestand, [string]$Argumenten) {
    $p = Start-Process -FilePath $Bestand -ArgumentList $Argumenten -WindowStyle Hidden -PassThru
    [void]$p.Handle   # nodig om de afsluitcode later te kunnen lezen
    while (-not $p.HasExited) { Wait-Even 0.3 }
    return $p.ExitCode
}

function Add-Suggestie {
    param(
        [string]$Categorie,
        [string]$Titel,
        [string]$Toelichting,
        [ValidateSet('Hoog', 'Middel', 'Klein', 'Geen')][string]$Impact = 'Klein',
        [ValidateSet('Geen', 'Laag', 'Middel', 'Hoog')][string]$Risico = 'Laag',
        [scriptblock]$Actie = $null,
        $Data = $null,
        [switch]$Admin,
        [scriptblock]$Openen = $null,
        [string]$OpenenTekst = 'Openen',
        [string]$Kosten = $null,       # alleen bij hardware-advies
        [string]$Verdict = '',
        [int]$Volgorde = 50,
        [switch]$TitelRood
    )
    $isUpgrade = $PSBoundParameters.ContainsKey('Kosten')
    if ($Actie) {
        if ($Admin -and -not $script:isAdmin) { $soortTekst = 'Beheerder nodig'; $Actie = $null }
        else { $soortTekst = 'Kan BitFit doen' }
        $risicoTekst = $Risico
    } else {
        $soortTekst = 'Advies (zelf doen)'
        $risicoTekst = '-'
    }
    $kleuren = @()
    if ($TitelRood) { $kleuren += , @(0, $script:kHoog, $true) }
    if ($Impact -eq 'Hoog')   { $kleuren += , @(1, $script:kHoog, $true) }
    if ($Impact -eq 'Middel') { $kleuren += , @(1, $script:kMiddel) }
    if ($risicoTekst -eq 'Hoog')   { $kleuren += , @(2, $script:kHoog, $true) }
    if ($risicoTekst -eq 'Middel') { $kleuren += , @(2, $script:kMiddel) }
    $wat = switch ($soortTekst) {
        'Kan BitFit doen' { 'Aanvinken = BitFit voert dit uit.' }
        'Beheerder nodig' { 'Kan alleen met beheerdersrechten. Start BitFit via de snelkoppeling.' }
        default           { 'Advies: dit doe je zelf; BitFit voert het niet uit.' }
    }
    $kop = if ($risicoTekst -eq '-') { "Effect: $Impact    -    $wat" } else { "Effect: $Impact    Risico: $risicoTekst    -    $wat" }
    if ($isUpgrade) {
        $soortTekst = $(if ($Kosten) { "Advies · $Kosten" } else { 'Advies' })
        $delen = @("Snelheidswinst: $Impact")
        if ($Kosten) { $delen += "Kosten: $Kosten" }
        if ($Verdict) { $delen += "Kosten-baten: $Verdict" }
        $kop = ($delen -join '    ·    ') + '    -    Advies: dit doe je zelf.'
        if ($Impact -eq 'Geen') { $kleuren += , @(1, $script:kGrijs) }
    }
    # De gegevens van de actie en de beoordeling samen bewaren
    $d = @{ Impact = $Impact; Risico = $risicoTekst; Categorie = $Categorie; Actie = $Data; Volgorde = $Volgorde; Kosten = $Kosten; Verdict = $Verdict }
    if ($Data -is [hashtable]) { foreach ($k in $Data.Keys) { if (-not $d.ContainsKey($k)) { $d[$k] = $Data[$k] } } }
    $doel = $(if ($Categorie -eq 'Hardware') { $script:modHardware } else { $script:modVersnellen })
    $kol = $(if ($Categorie -eq 'Hardware') { @($Impact, $Verdict, $Kosten) } else { @($Impact, $risicoTekst, $soortTekst) })
    New-Taak -Module $doel -Groep $Categorie -Titel $Titel -Toelichting $Toelichting `
        -Kolommen $kol -Actie $Actie -Data $d -Openen $Openen -OpenenTekst $OpenenTekst `
        -Kleuren $kleuren -Kop $kop -Grijs $(if ($isUpgrade) { $false } else { $null })
}

function Add-Herstel([hashtable]$Info) { $script:HerstelInfo.Add([pscustomobject]$Info) }

# --- opstartprogramma's: zelfde mechanisme als Taakbeheer > Opstarten (StartupApproved)
function Test-OpstartUit([string]$ApprovedKey, [string]$Naam) {
    try {
        $v = (Get-ItemProperty -LiteralPath $ApprovedKey -Name $Naam -ErrorAction Stop).$Naam
        return ($v -is [byte[]] -and $v.Length -gt 0 -and (($v[0] -band 1) -eq 1))
    } catch { return $false }
}

function Set-OpstartStatus([string]$ApprovedKey, [string]$Naam, [bool]$Aan) {
    if (-not (Test-Path -LiteralPath $ApprovedKey)) { New-Item -Path $ApprovedKey -Force | Out-Null }
    if ($Aan) {
        $bytes = [byte[]](2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    } else {
        $bytes = [byte[]](@(3, 0, 0, 0) + [BitConverter]::GetBytes([long](Get-Date).ToFileTime()))
    }
    New-ItemProperty -LiteralPath $ApprovedKey -Name $Naam -PropertyType Binary -Value $bytes -Force | Out-Null
}

# --- services: lees de echte startmodus uit het register (ook 'vertraagd automatisch')
function Get-ServiceStartModus([string]$Naam) {
    $k = "HKLM:\SYSTEM\CurrentControlSet\Services\$Naam"
    if (-not (Test-Path -LiteralPath $k)) { return $null }
    $p = Get-ItemProperty -LiteralPath $k
    switch ([int]$p.Start) {
        2 {
            if ($p.PSObject.Properties['DelayedAutostart'] -and [int]$p.DelayedAutostart -eq 1) { return 'delayed-auto' }
            return 'auto'
        }
        3 { return 'demand' }
        4 { return 'disabled' }
        default { return 'overig' }
    }
}

# ================================================================== acties
# Elke actie krijgt zijn gegevens via $d en geeft een korte tekst terug.

$actOpstartUit = {
    param($d)
    Set-OpstartStatus -ApprovedKey $d.Approved -Naam $d.Naam -Aan $false
    Add-Herstel @{ Type = 'Opstart'; Naam = $d.Naam; Approved = $d.Approved; Omschrijving = "Opstarten weer aan: $($d.Naam)" }
    'Start vanaf de volgende aanmelding niet meer automatisch (draait nu nog wel).'
}

$actStoreOpstartUit = {
    param($d)
    Set-ItemProperty -LiteralPath $d.Sleutel -Name State -Value 1 -Type DWord -ErrorAction Stop
    Add-Herstel @{ Type = 'StoreOpstart'; Sleutel = $d.Sleutel; Naam = $d.Naam; Omschrijving = "Opstarten weer aan: $($d.Naam) (Store-app)" }
    'Start vanaf de volgende aanmelding niet meer automatisch (draait nu nog wel).'
}

$actFirewallAan = {
    param($d)
    foreach ($p in $d.Profielen) { Set-NetFirewallProfile -Name $p -Enabled True -ErrorAction Stop }
    Add-Herstel @{ Type = 'Firewall'; Profielen = @($d.Profielen); Omschrijving = "Windows Firewall weer uit voor: $($d.Profielen -join ', ')" }
    "Firewall aan voor: $($d.Profielen -join ', ')."
}

$actProcesSluiten = {
    param($d)
    $doel = @(Get-Process -Name $d.Naam -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $d.Sessie })
    if ($doel.Count -eq 0) { return 'Was al afgesloten.' }
    $metVenster = @($doel | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero })
    if ($metVenster.Count -gt 0) {
        foreach ($p in $metVenster) { [void]$p.CloseMainWindow() }
        Wait-Even 8
        $over = @(Get-Process -Name $d.Naam -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $d.Sessie })
        if ($over.Count -gt 0) {
            return "Netjes afsluiten gevraagd; nog $($over.Count) proces(sen) actief (misschien een vraag om op te slaan, of het draait door in het systeemvak). Niet geforceerd."
        }
        return 'Netjes afgesloten.'
    }
    $doel | Stop-Process -Force -ErrorAction Stop
    'Gestopt (had geen venster).'
}

$actServiceHandmatig = {
    param($d)
    $oud = Get-ServiceStartModus $d.Naam
    & sc.exe config $d.Naam start= demand | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "sc.exe gaf foutcode $LASTEXITCODE" }
    Add-Herstel @{ Type = 'Service'; Naam = $d.Naam; Start = $oud; Omschrijving = "Service $($d.Naam) terug naar '$oud'" }
    Stop-Service -Name $d.Naam -Force -ErrorAction SilentlyContinue
    "Staat nu op 'handmatig' (was '$oud') en is gestopt."
}

$actOpruimen = {
    param($d)
    $vrij = Remove-OudeInhoud -Map $d.Pad -Grens ((Get-Date).AddDays(-1))
    "Verwijderd: $(Format-Grootte $vrij) (bestanden in gebruik overgeslagen)."
}

$actPrullenbak = {
    param($d)
    if (Get-Command Clear-RecycleBin -ErrorAction SilentlyContinue) {
        Clear-RecycleBin -Force -ErrorAction SilentlyContinue
    } else {
        foreach ($p in $d.Paden) {
            Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue |
                Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    "Prullenbak geleegd (was ca. $(Format-Grootte $d.Grootte))."
}

$actUpdateCache = {
    param($d)
    $draaide = @(Get-Service -Name wuauserv, bits -ErrorAction SilentlyContinue | Where-Object Status -eq 'Running' | ForEach-Object Name)
    Stop-Service -Name wuauserv, bits -Force -ErrorAction Stop
    try {
        $voor = Get-MapGrootte $d.Pad
        Get-ChildItem -LiteralPath $d.Pad -Force -ErrorAction SilentlyContinue |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        $na = Get-MapGrootte $d.Pad
    } finally {
        foreach ($s in $draaide) { Start-Service -Name $s -ErrorAction SilentlyContinue }
    }
    "Verwijderd: $(Format-Grootte ($voor - $na)). Windows downloadt wat het nog nodig heeft opnieuw."
}

$actDoCache = {
    param($d)
    Invoke-OpAchtergrond -Blok { Delete-DeliveryOptimizationCache -Force -ErrorAction Stop } -MaxMinuten 15 | Out-Null
    'Cache voor Leveringsoptimalisatie geleegd.'
}

$actDism = {
    param($d)
    $code = Invoke-ProgrammaWacht -Bestand "$env:windir\System32\dism.exe" -Argumenten '/Online /Cleanup-Image /StartComponentCleanup'
    if ($code -ne 0) { throw "DISM gaf foutcode $code" }
    # De bewaarde meting klopt nu niet meer; de volgende keer opnieuw meten
    $script:instellingen['OnderdelenDatum'] = $null; Save-Instellingen
    'Oude versies van Windows-onderdelen opgeruimd.'
}

# --- Hoeveel ruimte levert 'oude versies van Windows-onderdelen opruimen' op?
# DISM /AnalyzeComponentStore duurt een tot twee minuten; daarom op de achtergrond, eens per week, en bewaard.
$script:blokOnderdelen = {
    $uit = (& "$env:windir\System32\dism.exe" /Online /Cleanup-Image /AnalyzeComponentStore /English 2>&1 | Out-String)
    $naarBytes = { param($regel) if ($regel -match ':\s*([\d.,]+)\s*(GB|MB|KB|bytes)') { $g = [double]($Matches[1] -replace ',', ''); switch ($Matches[2]) { 'GB' { $g * 1GB } 'MB' { $g * 1MB } 'KB' { $g * 1KB } default { $g } } } else { $null } }
    $terug = 0.0; $gevonden = $false; $pak = $null; $aanb = ''; $totaal = $null
    foreach ($regel in ($uit -split "`r?`n")) {
        if ($regel -match '^\s*Backups and Disabled Features' -or $regel -match '^\s*Cache and Temporary Data') { $b = & $naarBytes $regel; if ($null -ne $b) { $terug += $b; $gevonden = $true } }
        elseif ($regel -match '^\s*Actual Size of Component Store') { $totaal = & $naarBytes $regel }
        elseif ($regel -match '^\s*Number of Reclaimable Packages\s*:\s*(\d+)') { $pak = [int]$Matches[1] }
        elseif ($regel -match '^\s*Component Store Cleanup Recommended\s*:\s*(\w+)') { $aanb = $Matches[1] }
    }
    if (-not $gevonden) { return $null }
    [pscustomobject]@{ Terug = $terug; Totaal = $totaal; Pakketten = $pak; Aanbevolen = ($aanb -eq 'Yes'); Datum = (Get-Date).ToString('s') }
}

function Get-OnderdelenMeting {
    try {
        $c = $script:instellingen['OnderdelenCache']; $d = [string]$script:instellingen['OnderdelenDatum']
        if ($c -and $d -and [datetime]::Parse($d, [Globalization.CultureInfo]::InvariantCulture) -gt (Get-Date).AddDays(-7)) { return $c }
    } catch { }
    return $null
}

# Na het opstarten (als de software is ingelezen) starten, alleen als de bewaarde meting ouder is dan een week
function Start-OnderdelenMeting {
    if (-not $script:isAdmin -or $script:onderdelenTaak -or (Get-OnderdelenMeting)) { return }
    try {
        $script:onderdelenRs = New-Werkruimte
        $script:onderdelenTaak = Start-InWerkruimte $script:onderdelenRs $script:blokOnderdelen
        Write-Log 'Oude Windows-onderdelen: meten op de achtergrond gestart.'
    } catch { $script:onderdelenTaak = $null }
}

# Elke seconde (klok): klaar? Dan bewaren en de regel in Windows versnellen bijwerken
function Test-OnderdelenMeting {
    $t = $script:onderdelenTaak
    if (-not $t -or -not $t.Handle.IsCompleted) { return }
    $script:onderdelenTaak = $null
    $r = Receive-Werkruimte $t
    try { $script:onderdelenRs.Dispose() } catch { }
    $m = $(if ($r.Uit.Count) { $r.Uit[0] } else { $null })
    if (-not $m) { Write-Log "Oude Windows-onderdelen: meten gaf geen uitslag. $($r.Fout)"; return }
    $script:instellingen['OnderdelenCache'] = $m; $script:instellingen['OnderdelenDatum'] = $m.Datum; Save-Instellingen
    Write-Log ("Oude Windows-onderdelen: ca. {0} op te ruimen ({1} pakketten, opruimen aanbevolen: {2})" -f (Format-Grootte ([double]$m.Terug)), $m.Pakketten, $m.Aanbevolen)
    $tk = @($script:modVersnellen.Taken | Where-Object { [string]$_.Titel -like 'Oude versies van Windows-onderdelen*' } | Select-Object -First 1)
    if ($tk.Count -and -not $script:uitvoeren -and $tk[0].Status -ne 'Gedaan') {
        $tk[0].Titel = 'Oude versies van Windows-onderdelen opruimen (ca. {0})' -f (Format-Grootte ([double]$m.Terug))
        $tk[0].Toelichting = (Get-OnderdelenTekst $m) + $script:onderdelenExtra
        Update-ModuleLijst $script:modVersnellen
    }
}

function Get-OnderdelenTekst($m) {
    if (-not $m) { return 'Ruimt met DISM vervangen versies van Windows-onderdelen op. Duurt 5 tot 30 minuten. Hoeveel ruimte het oplevert, meet BitFit op de achtergrond (een tot twee minuten); daarna staat het in de titel. Daarna kun je reeds geinstalleerde updates niet meer verwijderen.' }
    'Ruimt met DISM vervangen versies van Windows-onderdelen op (de map WinSxS{0}). Gemeten op {1:dd-MM-yyyy}: ongeveer {2} terug te winnen{3}. Duurt 5 tot 30 minuten. Daarna kun je reeds geinstalleerde updates niet meer verwijderen.' -f $(if ($m.Totaal) { ", nu $(Format-Grootte ([double]$m.Totaal))" } else { '' }), [datetime]::Parse([string]$m.Datum, [Globalization.CultureInfo]::InvariantCulture), (Format-Grootte ([double]$m.Terug)), $(if ($null -ne $m.Pakketten) { "; $($m.Pakketten) oude pakketten" } else { '' })
}

$actSlaapstandUit = {
    param($d)
    & powercfg.exe /hibernate off
    if ($LASTEXITCODE -ne 0) { throw "powercfg gaf foutcode $LASTEXITCODE" }
    Add-Herstel @{ Type = 'Slaapstand'; Omschrijving = 'Sluimerstand (hiberfil.sys) en Snel opstarten weer aan' }
    'Sluimerstand uit; hiberfil.sys is verwijderd.'
}

$actOptimaliseer = {
    param($d)
    Invoke-OpAchtergrond -MaxMinuten 240 -Blok {
        param($letter, $soort)
        if ($soort -eq 'HDD') { Optimize-Volume -DriveLetter $letter -Defrag -ErrorAction Stop }
        else                  { Optimize-Volume -DriveLetter $letter -ReTrim -ErrorAction Stop }
    } -Argumenten @($d.Letter, $d.Soort) | Out-Null
    if ($d.Soort -eq 'HDD') { 'Gedefragmenteerd.' } else { 'TRIM uitgevoerd.' }
}

$actEnergie = {
    param($d)
    & powercfg.exe /setactive $d.Nieuw
    if ($LASTEXITCODE -ne 0) { throw "powercfg gaf foutcode $LASTEXITCODE" }
    Add-Herstel @{ Type = 'Energie'; Guid = $d.Oud; Omschrijving = "Energieschema terug naar $($d.OudNaam)" }
    "Energieschema nu: $($d.NieuwNaam)."
}

$actTransparantie = {
    param($d)
    Set-ItemProperty -LiteralPath $d.Key -Name EnableTransparency -Value 0 -Type DWord -ErrorAction Stop
    Add-Herstel @{ Type = 'Transparantie'; Key = $d.Key; Waarde = 1; Omschrijving = 'Transparantie-effecten weer aan' }
    'Transparantie uit.'
}

$actVisueleEffecten = {
    param($d)
    Start-Process -FilePath "$env:windir\System32\SystemPropertiesPerformance.exe"
    "Venster geopend: kies 'Aanpassen voor beste prestaties' en vink eventueel 'Randen van schermlettertypen vloeiend maken' weer aan."
}

$actDefenderScan = {
    param($d)
    $n = Invoke-OpAchtergrond -MaxMinuten 90 -Blok {
        Start-MpScan -ScanType QuickScan -ErrorAction Stop
        @(Get-MpThreatDetection -ErrorAction SilentlyContinue | Where-Object { $_.InitialDetectionTime -gt (Get-Date).AddHours(-1) }).Count
    }
    if ([int]$n -gt 0) { return "Scan klaar: $n melding(en). Bekijk Windows-beveiliging > Virus- en bedreigingsbeveiliging." }
    'Scan klaar, niets gevonden.'
}

# Geheugencompressie: Windows perst weinig gebruikte delen van het geheugen samen in plaats van ze naar
# de schijf te schrijven. Staat standaard aan; 'optimalisatie'-programma's zetten het soms uit.
$actGeheugenCompressie = {
    param($d)
    if ($d.SysMainUit) {
        # Zonder de service SysMain werkt geheugencompressie niet
        & sc.exe config SysMain start= auto | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "sc.exe gaf foutcode $LASTEXITCODE" }
        Add-Herstel @{ Type = 'Service'; Naam = 'SysMain'; Start = 'disabled'; Omschrijving = "Service SysMain terug naar 'uitgeschakeld'" }
        Start-Service -Name SysMain -ErrorAction SilentlyContinue
    }
    Enable-MMAgent -MemoryCompression -ErrorAction Stop
    Add-Herstel @{ Type = 'Geheugencompressie'; Omschrijving = 'Geheugencompressie weer uit' }
    $script:herstartNodig = $true; $script:herstartReden.Add('geheugencompressie')
    'Aangezet; Windows gebruikt het na een herstart.'
}

# Wisselbestand door Windows laten beheren (de standaard). De oude instelling wordt bewaard voor terugdraaien.
$actWisselbestand = {
    param($d)
    $oud = @(Get-CimInstance Win32_PageFileSetting -ErrorAction SilentlyContinue | ForEach-Object { @{ Naam = [string]$_.Name; Begin = [int]$_.InitialSize; Max = [int]$_.MaximumSize } })
    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
    Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $true } -ErrorAction Stop
    Add-Herstel @{ Type = 'Wisselbestand'; Oud = $oud; Omschrijving = 'Wisselbestand terug naar de eigen instelling' }
    $script:herstartNodig = $true; $script:herstartReden.Add('wisselbestand')
    'Windows beheert het wisselbestand nu zelf; dat werkt na een herstart.'
}

$actHerstart = {
    param($d)
    $script:herstartNodig = $true
    $script:herstartReden.Add('Windows versnellen')
    'Herstart wordt na afloop aangeboden.'
}

# --- soort schijf achter een stationsletter
function Get-SchijfSoort([string]$Letter) {
    try {
        $part = Get-Partition -DriveLetter $Letter -ErrorAction Stop
        $pd = Get-PhysicalDisk -ErrorAction Stop | Where-Object { [string]$_.DeviceId -eq [string]$part.DiskNumber } | Select-Object -First 1
        if (-not $pd) { return 'onbekend' }
        if ([string]$pd.BusType -eq 'NVMe') { return 'NVMe-SSD' }
        if ([string]$pd.MediaType -eq 'SSD') { return 'SSD' }
        if ([string]$pd.MediaType -eq 'HDD') { return 'HDD' }
        if ([string]$pd.BusType -eq 'USB') { return 'USB-schijf' }
        return 'onbekend'
    } catch { return 'onbekend' }
}

# --- opslag meten met WinSAT (zit in Windows)
$script:openOpslagMeten = {
    param($d)
    $winsat = Join-Path $env:windir 'System32\winsat.exe'
    if (-not (Test-Path -LiteralPath $winsat)) { Show-Melding 'Het Windows-hulpmiddel WinSAT ontbreekt op deze pc; meten kan hier niet.' 'Warning'; return }
    if ($script:bezig) { Show-Melding 'BitFit is nog bezig. Probeer het zo meteen opnieuw.'; return }
    $schijven = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady })
    if (-not (Show-Vraag ("BitFit meet nu de lees- en schrijfsnelheid van {0}.`r`n`r`nDat duurt ongeveer een halve minuut per schijf. Sluit zware programma's voor een eerlijke meting. Er worden geen bestanden van jou gewijzigd.`r`n`r`nStarten?" -f (($schijven | ForEach-Object Name) -join ', ')))) { return }
    $M = $script:modHardware
    $script:scanModule = $M
    Set-Bezig $true
    $regels = @(); $metingen = @()
    try {
        foreach ($s in $schijven) {
            $letter = $s.Name.Substring(0, 1)
            $soort = Get-SchijfSoort $letter
            $uit = @(); $lees = $null; $waarden = @{}
            foreach ($test in @(@('lezen', '-seq -read'), @('schrijven', '-seq -write'), @('willekeurig lezen', '-ran -read'))) {
                Set-Status ("Opslag meten: {0} {1}..." -f $s.Name, $test[0])
                $bestand = Join-Path $env:TEMP ('bitfit-winsat-{0}.txt' -f ([guid]::NewGuid().ToString('N').Substring(0, 6)))
                $waarde = '?'
                try {
                    $p = Start-Process -FilePath $winsat -ArgumentList "disk $($test[1]) -drive $letter" -WindowStyle Hidden -PassThru -RedirectStandardOutput $bestand -ErrorAction Stop
                    [void]$p.Handle
                    $eind = (Get-Date).AddMinutes(3)
                    while (-not $p.HasExited) {
                        if ((Get-Date) -gt $eind) { try { $p.Kill() } catch { }; break }
                        Wait-Even 0.3
                    }
                    $tekst = [string](Get-Content -LiteralPath $bestand -Raw -ErrorAction SilentlyContinue)
                    $m = [regex]::Matches($tekst, '(\d+(?:[.,]\d+)?)\s*MB/s')
                    if ($m.Count) {
                        $getal = [double]($m[$m.Count - 1].Groups[1].Value -replace ',', '.')
                        $waarde = '{0:N0}' -f $getal
                        $waarden[$test[1]] = $getal
                        if ($test[1] -eq '-seq -read') { $lees = $getal }
                    } else {
                        $kort = ($tekst -replace '\s+', ' ').Trim()
                        Write-Log ("WinSAT {0}: {1} gaf geen uitslag (afsluitcode {2}): {3}" -f $letter, $test[1], $(try { $p.ExitCode } catch { '?' }), $kort.Substring(0, [Math]::Min(400, $kort.Length)))
                    }
                } catch { Write-Log "WinSAT ${letter}: $($test[1]) starten mislukt: $($_.Exception.Message)" } finally { Remove-Item -LiteralPath $bestand -Force -ErrorAction SilentlyContinue }
                $uit += "$($test[0]) $waarde MB/s"
            }
            # Duidelijk trager dan normaal voor dit soort schijf? Dan rood.
            $ondergrens = switch ($soort) { 'NVMe-SSD' { 800 } 'SSD' { 250 } 'HDD' { 60 } default { 0 } }
            $traag = ($null -ne $lees -and $ondergrens -gt 0 -and $lees -lt $ondergrens)
            $regel = ('{0} {1}, {2}: {3}' -f $s.Name.TrimEnd('\'), $soort, (Format-Grootte $s.TotalSize), ($uit -join ', '))
            if ($traag) { $regels += ('{0} {1}   << TRAAG voor een {2} (normaal minstens {3} MB/s lezen)' -f [char]0x26A0, $regel, $soort, $ondergrens) }
            else { $regels += "- $regel" }
            $metingen += , @{ Letter = [string]$letter; Soort = [string]$soort; Grootte = [double]$s.TotalSize; Lezen = $waarden['-seq -read']; Schrijven = $waarden['-seq -write']; Willekeurig = $waarden['-ran -read']; Ondergrens = [int]$ondergrens; Traag = [bool]$traag }
        }
    } finally {
        $script:scanModule = $null
        Set-Bezig $false
    }
    Write-Log ("Opslag gemeten: " + ($regels -join ' | '))
    # Niets gemeten? Dan de vorige meting laten staan en zeggen waarom
    if (-not @($metingen | Where-Object { $null -ne $_.Lezen -or $null -ne $_.Schrijven }).Count) {
        if ($M.InfoLabel) { $M.InfoLabel.Text = $M.Info; $M.InfoLabel.ForeColor = $script:kGrijs }
        $accu = $false
        try { $accu = @(Get-CimInstance Win32_Battery -ErrorAction Stop | Where-Object { [int]$_.BatteryStatus -eq 1 }).Count -gt 0 } catch { }
        Show-Melding ("WinSAT gaf geen meetuitslag, dus er is niets bewaard.`r`n`r`n{0}Wat WinSAT wel zei, staat in het logboek (Meer > Logboek openen, regels die beginnen met WinSAT)." -f $(if ($accu) { "Deze laptop draait op de accu. WinSAT meet vaak niet op de accu: sluit de lader aan en probeer het opnieuw.`r`n`r`n" } else { '' })) 'Warning'
        return
    }
    # Vastleggen, zodat de uitslag blijft staan (ook na herstarten van BitFit)
    # [object[]] van gewone hashtables: zo schrijft Windows PowerShell 5.1 een nette lijst in het JSON-bestand
    $script:instellingen['Schijfmeting'] = @{ Datum = (Get-Date).ToString('s'); Schijven = [object[]]$metingen }
    Save-Instellingen
    $terug = Get-SchijfMeting
    Write-Log $(if ($terug) { "Schijfmeting bewaard: $(@($terug.Schijven).Count) schijf/schijven." } else { 'Schijfmeting bewaard, maar niet terug te lezen.' })
    if ($M.InfoLabel) { $M.InfoLabel.Text = $M.Info; $M.InfoLabel.ForeColor = $script:kGrijs }
    # De regel Meer opslag en de conclusie opnieuw opbouwen met de nieuwe meting
    try {
        if (-not $script:hwOpslag) { throw 'de hardware-analyse is nog niet gedaan' }
        $script:hwAdvies = @(@($script:hwAdvies | Where-Object { $_.Naam -notin 'SSD', 'Trage schijf vervangen' }) + @(Add-OpslagRegels $script:hwOpslag))
        Set-HwConclusie
        Update-ModuleLijst $M
        $t = @($M.Taken | Where-Object { $_.Data.Volgorde -eq 50 } | Select-Object -First 1)
        if ($t.Count -and $t[0].Item -and $t[0].Item.ListView) {
            $t[0].Item.ListView.SelectedItems.Clear()
            $t[0].Item.Selected = $true
            $t[0].Item.EnsureVisible()
            Show-Details $M $t[0]
        }
        if ($M.InfoLabel) { $M.InfoLabel.Text = $M.Info }
    } catch {
        Write-Log "Na het meten de lijst bijwerken: $($_.Exception.Message) $($_.ScriptStackTrace)"
        Show-Melding ("Gemeten:`r`n`r`n{0}`r`n`r`nDe uitslag is bewaard en staat bij Meer opslag zodra je Hardware versnellen opnieuw bekijkt." -f ($regels -join "`r`n"))
    }
}

# Bewaarde schijfmeting (uit instellingen.json), of $null
function Get-SchijfMeting {
    try {
        $m = $script:instellingen['Schijfmeting']
        if ($m -and $m.Datum -and $m.Schijven) {
            $lijst = $m.Schijven
            # Oudere opslag door Windows PowerShell 5.1: { "value": [...], "Count": n }
            if ($lijst -isnot [array] -and $lijst.PSObject.Properties['value']) { $lijst = $lijst.value }
            $lijst = @($lijst | Where-Object { $_ -and $_.Letter })
            $datum = $m.Datum
            if ($datum -isnot [datetime]) { $datum = [datetime]::Parse([string]$datum, [Globalization.CultureInfo]::InvariantCulture) }
            if ($lijst.Count) { return [pscustomobject]@{ Datum = $datum; Schijven = $lijst } }
        }
    } catch { try { Write-Log "Schijfmeting lezen mislukt: $($_.Exception.Message)" } catch { } }
    return $null
}
function Format-MBs($Waarde) { $(if ($null -ne $Waarde -and "$Waarde" -ne '') { '{0:N0} MB/s' -f [double]$Waarde } else { '?' }) }


# --- 'Openen'-knoppen bij adviezen
$openAccurapport = {
    param($d)
    $pad = Join-Path $script:werkMap 'accurapport.html'
    $code = Invoke-ProgrammaWacht -Bestand "$env:windir\System32\powercfg.exe" -Argumenten "/batteryreport /output `"$pad`" /duration 14"
    if (Test-Path -LiteralPath $pad) { Start-Process $pad } else { Show-Melding "Windows kon het accurapport niet maken (code $code)." 'Warning' }
}
$openInstelling = { param($d) Start-Process $d.Uri }
$openVerkenner  = { param($d) if ($d.Selecteer) { Start-Process explorer.exe -ArgumentList ('/select,"{0}"' -f $d.Selecteer) } else { Start-Process explorer.exe -ArgumentList ('"{0}"' -f $d.Map) } }
$openTaakbeheer = { param($d) Start-Process taskmgr.exe }

# --- hulp voor het hardware-advies
function Get-KortMerk([string]$Merk) {
    switch -Regex ($Merk) {
        'ASUS'                 { return 'ASUS' }
        'Micro-Star|^MSI'      { return 'MSI' }
        'Hewlett|^HP'          { return 'HP' }
        'LENOVO'               { return 'Lenovo' }
        'Dell'                 { return 'Dell' }
        'Acer'                 { return 'Acer' }
        'Gigabyte'             { return 'Gigabyte' }
        'ASRock'               { return 'ASRock' }
        'Microsoft'            { return 'Microsoft Surface' }
        'Samsung'              { return 'Samsung' }
        default                { return ($Merk -replace '\s*(Inc\.?|Co\.?,?\s*Ltd\.?|Corporation|Corp\.?|International|COMPUTER)\b', '').Trim(' ,.') }
    }
}
function Get-YoutubeLink([string]$Zoek) { 'https://www.youtube.com/results?search_query=' + [uri]::EscapeDataString($Zoek) }

# Geheugen precies beschrijven: type, vorm, snelheid, sloten, maximum en wat je moet kopen
function Get-GeheugenAdvies($Modules, [bool]$Laptop, [double]$RamGB) {
    $typeNaam = @{ 20 = 'DDR'; 21 = 'DDR2'; 24 = 'DDR3'; 26 = 'DDR4'; 27 = 'LPDDR'; 28 = 'LPDDR2'; 29 = 'LPDDR3'; 30 = 'LPDDR4'; 34 = 'DDR5'; 35 = 'LPDDR5' }
    $mods = @($Modules)
    $codes = @($mods | ForEach-Object { $(if ([int]$_.SMBIOSMemoryType) { [int]$_.SMBIOSMemoryType } else { [int]$_.MemoryType }) } | Where-Object { $typeNaam.ContainsKey($_) } | Select-Object -Unique)
    $type = $(if ($codes.Count) { $typeNaam[[int]$codes[0]] } else { '' })
    $mhz = [int](@($mods | ForEach-Object { [int]$_.Speed }) | Measure-Object -Maximum).Maximum
    $volt = [int](@($mods | ForEach-Object { [int]$_.ConfiguredVoltage }) | Measure-Object -Maximum).Maximum
    if ($type -eq 'DDR3' -and $volt -gt 0 -and $volt -le 1350) { $type = 'DDR3L' }
    # Typenummer van een losse geheugenchip (vastgesoldeerd) tegenover dat van een losse reep (SO-DIMM)
    $chipPn = '^(K4[A-Z0-9]|MT4[01]|MT5[0-9]|MT6[0-9]|H5[ACT]|H9[A-Z]|H58|NT5|NT6|CXDB|K3[A-Z])'
    $reepPn = '^(M47[0-9]|M4[0-9]{2}|HMA|HMAA|HMCG|HMT|CT\d+G\d+SF|KVR\d+S|KF\d+S|KCP\d+S|MTA\d+ATF|CB\d+GS|RMSA|ACR\d+|TEAM|TED\d|F4-\d+C\d+S|F5-\d+S|AD4S|SPECTEK|SP\d+GBSF)'
    $isVast = {
        param($m)
        $pn = ([string]$m.PartNumber).Trim()
        ($type -like 'LPDDR*') -or ("$($m.DeviceLocator) $($m.BankLabel)" -match 'On ?board|Soldered|Onboard|BGA') -or
        ($Laptop -and [int]$m.FormFactor -notin 8, 12, 0) -or ($pn -match $chipPn)
    }
    $vast = @($mods | Where-Object { & $isVast $_ })
    $los  = @($mods | Where-Object { -not (& $isVast $_) })
    $vorm = $(if (@($los | Where-Object { [int]$_.FormFactor -eq 8 }).Count) { 'DIMM' } elseif ($los.Count -eq 0 -and $vast.Count) { '' } elseif ($los.Count -or $Laptop) { 'SO-DIMM' } else { 'DIMM' })
    # Vast geheugen met een leeg slot ernaast: in dat slot past een SO-DIMM van het gewone type (LPDDR bestaat niet los)
    $vormKoop = $(if ($vorm) { $vorm } else { 'SO-DIMM' })
    $sloten = 0; $maxGB = 0
    try {
        foreach ($a in @(Get-CimInstance Win32_PhysicalMemoryArray -ErrorAction Stop | Where-Object { [int]$_.Use -in 0, 3 })) {
            $sloten += [int]$a.MemoryDevices
            $kb = [double]$(if ($a.MaxCapacityEx) { $a.MaxCapacityEx } else { $a.MaxCapacity }); $maxGB += [Math]::Round($kb / 1MB)
        }
    } catch { }
    if ($sloten -lt $mods.Count) { $sloten = $mods.Count }
    $vrij = $(if ($type -like 'LPDDR*') { 0 } else { [Math]::Max(0, $sloten - $mods.Count) })
    $pc = $(switch -Regex ($type) { '^DDR3' { 'PC3' } '^DDR4' { 'PC4' } '^DDR5' { 'PC5' } default { '' } })
    $snel = '{0}{1}' -f $(if ($mhz) { ", $mhz MHz" } else { '' }), $(if ($pc -and $mhz) { " ($pc-$([Math]::Floor($mhz * 8 / 100) * 100))" } else { '' })
    $naam = ('{0} {1}{2}' -f $type, $vorm, $snel).Trim() -replace '\s+,', ','
    $naamKoop = ('{0} {1}{2}' -f ($type -replace '^LP', ''), $vormKoop, $snel).Trim()
    $groottes = @($mods | ForEach-Object { "$([Math]::Round([double]$_.Capacity / 1GB)) GB" })
    $nu = "Nu: " + ($groottes -join ' + ') + " $naam" + $(if ($vast.Count -eq $mods.Count -and $mods.Count) { ', vastgesoldeerd op het moederbord' } elseif ($vast.Count) { " ($($vast.Count) vastgesoldeerd)" } else { '' }) + '.'
    $past = $(if ($los.Count -eq 0 -and $vrij -eq 0) { 'Er zijn geen geheugensloten.' } else { "Sloten: $sloten, waarvan $vrij vrij." + $(if ($maxGB -gt 0) { " Er past maximaal $maxGB GB in, volgens de BIOS (de fabrikant noemt soms minder)." } else { '' }) })
    $r = [ordered]@{ Type = $type; Naam = $naam; Sloten = $sloten; Vrij = $vrij; MaxGB = $maxGB; Kan = $true; Koop = ''; Totaal = 0; Tekst = "$nu`r`n$past" }
    # Laptop: alleen 'uit te breiden' zeggen als een typenummer echt bij een losse reep hoort.
    # Veel dunne laptops melden vastgesoldeerd geheugen als SO-DIMM; dan weet BitFit het niet zeker.
    if ($Laptop -and $los.Count -and -not @($los | Where-Object { ([string]$_.PartNumber).Trim() -match $reepPn }).Count) {
        $r.Kan = $null
        $pnLijst = @($los | ForEach-Object { ([string]$_.PartNumber).Trim() } | Where-Object { $_ } | Select-Object -Unique)
        $r.Tekst = "$nu`r`nOf het geheugen van deze laptop uit te breiden is, kan BitFit niet met zekerheid zien: veel dunne laptops hebben het geheugen vastgesoldeerd, ook als Windows het als losse reep meldt. Typenummer van het geheugen: $(if ($pnLijst.Count) { $pnLijst -join ', ' } else { 'onbekend' }). Controleer het bij de fabrikant of met de geheugenadviseur van Crucial."
        return [pscustomobject]$r
    }
    if (-not $type) {
        $r.Kan = $null
        $r.Tekst += "`r`nHet geheugentype kon BitFit niet lezen. Zoek het typenummer op bij de fabrikant of in de geheugenadviseur van Crucial."
        return [pscustomobject]$r
    }
    $doel = $(if ($RamGB -lt 15) { 16 } elseif ($RamGB -lt 31) { 32 } else { 0 })
    if ($maxGB -gt 0 -and $doel -gt $maxGB) { $doel = $maxGB }
    $vastGB = [double](@($vast | ForEach-Object { [double]$_.Capacity / 1GB }) | Measure-Object -Sum).Sum
    $standaard = @(4, 8, 16, 32, 48, 64)
    if ($los.Count -eq 0 -and $vrij -eq 0) {
        $r.Kan = $false
        $r.Tekst += "`r`nUitbreiden kan niet: al het geheugen zit vast op het moederbord en er is geen vrij slot."
        return [pscustomobject]$r
    }
    if ($doel -le [Math]::Round($RamGB)) { $r.Tekst += "`r`n$([Math]::Round($RamGB)) GB is genoeg; meer is niet nodig."; return [pscustomobject]$r }
    $nodig = $doel - $RamGB
    if ($vrij -gt 0) {
        $s = $(if ($los.Count) { [Math]::Round([double]$los[0].Capacity / 1GB) } else { 0 })
        if ($s -gt 0 -and $s * $vrij -ge $nodig) { $n = [Math]::Min($vrij, [Math]::Ceiling($nodig / $s)); $m = $s }
        else { $m = @($standaard | Where-Object { $_ * $vrij -ge $nodig } | Select-Object -First 1)[0]; if (-not $m) { $m = 64 }; $n = [Math]::Min($vrij, [Math]::Ceiling($nodig / $m)) }
        $r.Totaal = [Math]::Round($RamGB + $n * $m)
        $r.Koop = "$n x $m GB $naamKoop erbij in het vrije slot" + $(if ($n -gt 1) { 'en' } else { '' })
    } else {
        $per = @($standaard | Where-Object { $_ * $los.Count + $vastGB -ge $doel } | Select-Object -First 1)[0]; if (-not $per) { $per = 64 }
        $r.Totaal = [Math]::Round($vastGB + $per * $los.Count)
        $r.Koop = "$($los.Count) x $per GB $naamKoop, in plaats van wat er nu in $(if ($los.Count -gt 1) { 'de sloten' } else { 'het slot' }) zit"
    }
    $r.Tekst += "`r`nKoop: $($r.Koop). Daarna heb je $($r.Totaal) GB." + $(if ($vast.Count -and $los.Count -eq 0) { ' Een even groot module als het vaste geheugen houdt de snelheid het best (dual channel).' } elseif ($r.Koop -match 'erbij') { ' Neem dezelfde snelheid als wat erin zit; twee gelijke modules werken het snelst (dual channel).' } else { '' })
    return [pscustomobject]$r
}

# BIOS/firmware: biedt Windows Update een nieuwere aan? Fabrikanten (ASUS, Lenovo, HP, Dell, Surface)
# leveren BIOS-updates meestal ook via Windows Update. Hergebruikt de zoekactie van Software bijwerken.
$script:blokZoekFirmware = {
    $ErrorActionPreference = 'Stop'
    $z = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()
    $z.Online = $true
    $res = $z.Search("IsInstalled=0 and IsHidden=0 and Type='Driver'")
    @($res.Updates | Where-Object { [string]$_.DriverClass -eq 'Firmware' -or [string]$_.Title -match 'Firmware|BIOS|UEFI' } | ForEach-Object { [string]$_.Title })
}
function Get-FirmwareUpdates {
    $bw = $script:modBijwerken
    if ($bw -and $bw.Gescand -and -not $bw.Extra['Voorlopig'] -and -not $bw.Scannen) {
        return [pscustomobject]@{ Ok = $true; Titels = @($bw.Taken | Where-Object { $_.Data -and $_.Data.Soort -eq 'firmware' } | ForEach-Object { [string]$_.Data.Titel }) }
    }
    # Zoekt Software bijwerken nu al bij Windows Update, dan niet nog een keer: dat wachtte in 0.80 tot 40
    # seconden op dezelfde Windows-service. Een BIOS-update verschijnt dan bij Software bijwerken.
    if ($bw -and $bw.Scannen) { return [pscustomobject]@{ Ok = $null; Bezig = $true; Titels = @() } }
    try { return [pscustomobject]@{ Ok = $true; Titels = @(Invoke-OpAchtergrond -MaxMinuten 3 -Blok $script:blokZoekFirmware | Where-Object { $_ }) } }
    catch { Write-Log "BIOS zoeken via Windows Update: $($_.Exception.Message)"; return [pscustomobject]@{ Ok = $false; Titels = @() } }
}


# --- Opslag: één regel 'Meer opslag' met de Windows-schijf, de gemeten snelheid van alle schijven en het advies.
# Staat los van de analyse, zodat BitFit hem na het meten meteen kan vernieuwen.
function Add-OpslagRegels($C) {
    $H = $script:modHardware
    foreach ($oud in @($H.Taken | Where-Object { $_.Data.Volgorde -in 50, 52 })) { [void]$H.Taken.Remove($oud) }
    $uit = @()
    $rang = @{ 'Hoog' = 3; 'Middel' = 2; 'Klein' = 1; 'Geen' = 0 }
    $sysDisk = $C.SysDisk; $soort = $C.Soort; $sysVrijPct = $C.SysVrijPct; $prijsNoot = $C.PrijsNoot
    $bus = $(if ($sysDisk) { [string]$sysDisk.BusType } else { '' })
    $schijfNaam = $(if ($sysDisk) { ([string]$sysDisk.FriendlyName).Trim() } else { 'onbekend' })
    $sysLetter = $env:SystemDrive.TrimEnd(':')
    $meting = Get-SchijfMeting
    $sysM = $null
    if ($meting) { foreach ($d in $meting.Schijven) { if ([string]$d.Letter -eq $sysLetter) { $sysM = $d } } }

    # Windows-schijf
    if ($soort -eq 'HDD') {
        $sImpact = 'Hoog'; $sVerdict = 'Zeer goed'
        $sTekst = "Windows staat op een draaiende harde schijf ($schijfNaam). Een SSD is meestal de grootste snelheidswinst die er is: opstarten en programma's openen gaan vele malen sneller."
    } elseif ($soort -eq 'SSD' -and $bus -eq 'NVMe') {
        if ($sysVrijPct -lt 15) {
            $sImpact = 'Klein'; $sVerdict = 'Alleen voor ruimte'
            $sTekst = "Windows staat op een snelle NVMe-SSD ($schijfNaam). Een snellere SSD merk je in dagelijks gebruik nauwelijks. Een grotere SSD helpt wel tegen de volle schijf (nu $([Math]::Round($sysVrijPct))% vrij); eerst opruimen is goedkoper."
        } else {
            $sImpact = 'Geen'; $sVerdict = 'Niet zinvol'
            $sTekst = "Windows staat op een snelle NVMe-SSD ($schijfNaam) met genoeg vrije ruimte. Een snellere SSD merk je in dagelijks gebruik nauwelijks."
        }
    } elseif ($soort -eq 'SSD') {
        $sImpact = 'Klein'; $sVerdict = 'Matig'
        $sTekst = "Windows staat op een SATA-SSD ($schijfNaam). Een NVMe-SSD is op papier sneller, maar bij opstarten en programma's openen is het verschil klein. Alleen zinvol als de pc een NVMe-slot heeft."
    } else {
        $sImpact = 'Klein'; $sVerdict = 'Eerst nagaan'
        $sTekst = 'BitFit kan het schijftype niet vaststellen. Kijk zelf in Taakbeheer > Prestaties > Schijf 0. Staat daar HDD, dan is een SSD de grootste verbetering.'
    }

    # Gemeten snelheid van alle schijven
    $uitleg = "Ter vergelijking (aaneengesloten lezen): harde schijf 100-200 MB/s, SATA-SSD tot ongeveer 550 MB/s, NVMe-SSD 1.500 tot 7.000 MB/s. BitFit meet met WinSAT, een hulpmiddel dat in Windows zit; ongeveer een halve minuut per schijf."
    $rood = $false
    if (-not $meting) {
        $titelExtra = ' (snelheid nog niet gemeten)'
        $snelTekst = "Schijfsnelheid: nog niet gemeten. Klik op Schijven meten of dubbelklik op deze regel. De uitslag blijft bewaard.`r`n$uitleg"
    } else {
        $regels = @(); $kort = @(); $andereTraag = @(); $andereHdd = @()
        foreach ($d in @($meting.Schijven | Sort-Object { [string]$_.Letter -ne $sysLetter }, { [string]$_.Letter })) {
            $l = [string]$d.Letter
            $kort += "${l}: $(Format-MBs $d.Lezen)"
            $r = "${l}: $($d.Soort), $(Format-Grootte ([double]$d.Grootte)): lezen $(Format-MBs $d.Lezen), schrijven $(Format-MBs $d.Schrijven), willekeurig lezen $(Format-MBs $d.Willekeurig)" + $(if ($l -eq $sysLetter) { '  (Windows)' } else { '' })
            if ($d.Traag) { $regels += ('{0} {1}   << TRAAG voor een {2} (normaal minstens {3} MB/s lezen)' -f [char]0x26A0, $r, $d.Soort, $d.Ondergrens); $rood = $true } else { $regels += "- $r" }
            if ($l -ne $sysLetter -and $d.Traag) { $andereTraag += "${l}:" }
            elseif ($l -ne $sysLetter -and [string]$d.Soort -eq 'HDD') { $andereHdd += "${l}:" }
        }
        $titelExtra = ' (' + ($kort -join ' · ') + ')'
        $adv = @()
        if ($sysM -and $sysM.Traag -and $soort -ne 'HDD') {
            $sImpact = 'Middel'; $sVerdict = 'Windows-schijf vervangen'
            $adv += "De Windows-schijf ($sysLetter`:) is traag voor een $($sysM.Soort). Vaak komt dat door een bijna volle of versleten SSD. Ruim eerst op en kijk naar de schijfgezondheid; blijft hij traag, vervang hem dan door een nieuwe NVMe-SSD en zet Windows erover."
        } elseif ($sysM -and [string]$sysM.Soort -eq 'HDD') {
            $adv += "De Windows-schijf ($sysLetter`:) is een harde schijf: dat is de traagste schakel van deze pc."
        }
        if ($andereTraag.Count) {
            if ($rang[$sImpact] -lt 1) { $sImpact = 'Klein'; $sVerdict = 'Trage schijf vervangen' }
            $adv += "$($andereTraag -join ' en ') is trager dan normaal voor dit soort schijf. Staan daar programma's of spellen op, dan merk je dat: vervang hem door een SSD. Staan er alleen foto's, video's of back-ups op, dan is vervangen niet nodig. Zet eerst een back-up op de NAS: een schijf die trager wordt, kan ook aan het slijten zijn."
            $uit += @{ Naam = 'Trage schijf vervangen'; Impact = 'Klein'; Verdict = 'Trage schijf vervangen' }
        } elseif ($andereHdd.Count) {
            $adv += "$($andereHdd -join ' en ') is een harde schijf met een normale snelheid. Prima voor foto's, video's en back-ups; programma's en spellen zet je beter op de SSD ($sysLetter`:)."
        }
        if (-not $adv.Count) { $adv += 'Alle schijven zijn zo snel als je van dit soort schijf mag verwachten.' }
        $snelTekst = ("Schijfsnelheid, gemeten op {0:dd-MM-yyyy HH:mm}:`r`n{1}`r`n`r`n{2}`r`n`r`n{3}" -f $meting.Datum, ($regels -join "`r`n"), ($adv -join "`r`n"), $uitleg)
    }
    $video = $(if ($sImpact -ne 'Geen') { "`r`n`r`nUitlegvideo (klik): $(Get-YoutubeLink $C.Video)" } else { '' })
    Add-Suggestie -Categorie 'Hardware' -Titel ("Meer opslag: nieuwe of grotere SSD{0}" -f $titelExtra) -Impact $sImpact -Kosten 'ca. € 65-200 (1 TB)' -Verdict $sVerdict -Volgorde 50 -TitelRood:$rood `
        -Toelichting ("{0}`r`n`r`n{1}`r`n`r`nWat je merkt: opstarten, programma's openen en bestanden zoeken. Op een pc die al een snelle SSD heeft, verandert er weinig.`r`n`r`nKosten: een 1 TB NVMe-SSD kost ongeveer € 65 tot € 200, plus eventueel montage en het overzetten van Windows. {2}{3}" -f $sTekst, $snelTekst, $prijsNoot, $video) `
        -Openen $script:openOpslagMeten -OpenenTekst $(if ($meting) { 'Opnieuw meten' } else { 'Schijven meten' })
    $uit += @{ Naam = 'SSD'; Impact = $sImpact; Verdict = $sVerdict }
    return $uit
}

# Conclusie bovenaan de groep Hardware, uit $script:hwAdvies
function Set-HwConclusie {
    $H = $script:modHardware
    foreach ($oud in @($H.Taken | Where-Object { $_.Data.Volgorde -eq 1 })) { [void]$H.Taken.Remove($oud) }
    $advies = @($script:hwAdvies)
    $merkModel = $script:hwMerkModel
    $rangImpact = @{ 'Hoog' = 3; 'Middel' = 2; 'Klein' = 1; 'Geen' = 0 }
    $volg = @($advies | Sort-Object @{ Expression = { $rangImpact[$_.Impact] }; Descending = $true }, @{ Expression = { if ($_.Leeg) { 0 } else { 1 } } })
    $regels = @(); $n = 0
    foreach ($a in $volg) { $n++; $regels += ('{0}. {1}: snelheidswinst {2}, kosten-baten {3}' -f $n, $a.Naam, $a.Impact.ToLower(), $a.Verdict.ToLower()) }
    $beste = $volg[0]
    if ($rangImpact[$beste.Impact] -ge 2 -and $beste.Naam -eq 'Meer geheugen' -and $beste.Koop) {
        $zin = "De beste investering voor de snelheid is meer geheugen: $($beste.Koop)."
    } elseif ($rangImpact[$beste.Impact] -ge 2 -and $beste.Naam -eq 'Meer geheugen') {
        $zin = 'Voor de snelheid levert meer geheugen het meeste op, maar alleen als het uit te breiden is. Kan dat niet, dan maakt geen enkele upgrade deze pc merkbaar sneller.'
    } elseif ($rangImpact[$beste.Impact] -ge 2) {
        $zin = "De beste investering voor de snelheid is: $($beste.Naam.ToLower())."
    } else {
        $zin = 'Geen enkele upgrade maakt deze pc merkbaar sneller. Opruimen en minder opstartprogramma''s (de groepen hieronder) leveren meer op dan nieuwe onderdelen.'
    }
    $gratis = @($volg | Where-Object { $_.Gratis -and $rangImpact[$_.Impact] -ge 1 })
    if ($gratis.Count) { $zin = "Eerst gratis: $((@($gratis | ForEach-Object { $_.Naam.ToLower() })) -join '; '). Daarna: " + $zin.Substring(0, 1).ToLower() + $zin.Substring(1) }
    if (@($advies | Where-Object { $_.Leeg }).Count) { $zin += ' De accu is defect: vervangen loont, vooral voor betrouwbaarheid (niet uitvallen zonder stekker, firmware-updates), nauwelijks voor snelheid.' }
    Add-Suggestie -Categorie 'Hardware' -Titel 'Conclusie: welke upgrade loont?' -Impact $beste.Impact -Kosten '' -Verdict '' -Volgorde 1 `
        -Toelichting ("{0}`r`n`r`n{1}`r`n`r`nSnelheidswinst: Hoog = duidelijk sneller in dagelijks gebruik, Middel = merkbaar bij zwaarder gebruik, Klein = nauwelijks, Geen = niet.`r`nKlik op een regel voor de uitleg en de kosten." -f $zin, ($regels -join "`r`n"))
    $nUp = Get-UpgradeAantal
    $script:modHardware.Info = '{0}   |   {1}' -f $(if ($merkModel) { $merkModel } else { $env:COMPUTERNAME }), $(if ($nUp -eq 1) { '1 advies' } elseif ($nUp) { "$nUp upgrade-adviezen" } else { 'geen upgrade nodig' })
}

# --- Verborgen remmen die niets kosten om op te lossen

# Geheugen: draait het op de snelheid die op de repen staat (XMP/EXPO aan)? En in dual channel?
function Get-GeheugenRemmen($Modules, [bool]$Laptop, [string]$Type) {
    $mods = @($Modules)
    $r = [ordered]@{ Snel = $null; Kanaal = $null }
    if (-not $mods.Count -or $Type -like 'LPDDR*') { return [pscustomobject]$r }
    # Snelheid: wat de reep aankan (SPD of typenummer) tegenover wat het nu draait
    $nom = 0; $bron = 'de geheugenrepen'
    foreach ($m in $mods) {
        if ([int]$m.Speed -gt $nom) { $nom = [int]$m.Speed }
        $pn = ([string]$m.PartNumber).Trim()
        $uitPn = 0
        if ($pn -match '(\d{4})C\d{2}') { $uitPn = [int]$Matches[1] }                                  # G.Skill, Corsair: ...3600C18
        elseif ($pn -match '^KF\d?(\d{2})C\d{2}') { $uitPn = [int]$Matches[1] * 100 }                  # Kingston Fury: KF436C18 = 3600
        elseif ($pn -match '^BL\w*?\d+G(\d{2})C\d{2}') { $uitPn = [int]$Matches[1] * 100 }              # Crucial Ballistix: BL16G36C16 = 3600
        if ($uitPn -ge 1600 -and $uitPn -le 10000 -and $uitPn -gt $nom) { $nom = $uitPn; $bron = "het typenummer ($pn)" }
    }
    $spd = [int](@($mods | ForEach-Object { [int]$_.Speed }) | Measure-Object -Maximum).Maximum
    $nu = [int](@($mods | ForEach-Object { [int]$_.ConfiguredClockSpeed }) | Measure-Object -Minimum).Minimum
    if ($nu -gt 0 -and $nom -gt 0) {
        # Sommige pc's geven de klok in MHz (de helft van MT/s); herkenbaar doordat het precies de helft van de reep is
        if ($nu * 2 -ge $spd * 0.95 -and $nu * 2 -le $spd * 1.05) { $nu = $nu * 2 }
        $r.Snel = [pscustomobject]@{ Nu = $nu; Nominaal = $nom; Bron = $bron; Traag = ($nu -lt $nom * 0.92) }
    }
    # Kanalen: uit de namen van de sloten (Channel A / B)
    $kan = @($mods | ForEach-Object {
        $t = "$($_.BankLabel) $($_.DeviceLocator)"
        if ($t -match 'CHANNEL\s*([A-H])\b' -or $t -match 'Channel([A-H])' -or $t -match '\bCH(?:ANNEL)?[ _-]?([A-H])\b') { $Matches[1].ToUpper() } else { '?' }
    })
    if ($mods.Count -eq 1) {
        $r.Kanaal = [pscustomobject]@{ Stand = 'enkel'; Uitleg = 'Er zit maar één geheugenreep in, dus werkt het geheugen in single channel.' }
    } elseif ($kan -notcontains '?' -and @($kan | Select-Object -Unique).Count -eq 1) {
        $r.Kanaal = [pscustomobject]@{ Stand = 'verkeerd'; Uitleg = "Alle geheugenrepen zitten in kanaal $($kan[0]); dan werkt het geheugen in single channel." }
    } elseif ($kan -notcontains '?') {
        $r.Kanaal = [pscustomobject]@{ Stand = 'dual'; Uitleg = "De repen zitten verdeeld over de kanalen ($((@($kan | Select-Object -Unique)) -join ' en ')): dual channel." }
    } else {
        $r.Kanaal = [pscustomobject]@{ Stand = 'onbekend'; Uitleg = "Er zitten $($mods.Count) repen in. Uit de namen van de sloten kan BitFit niet opmaken of ze in dual channel werken." }
    }
    return [pscustomobject]$r
}

# Processor: hoe vaak meldde Windows dat de firmware de processor afremde (hitte, stroom, zwakke lader)?
function Get-Afremmen {
    try {
        $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Processor-Power'; Id = 37; StartTime = (Get-Date).AddDays(-30) } -MaxEvents 2000 -ErrorAction Stop)
    } catch {
        if ($_.FullyQualifiedErrorId -match 'NoMatchingEventsFound') { return [pscustomobject]@{ Ok = $true; Aantal = 0; Dagen = 0; Laatst = $null } }
        return [pscustomobject]@{ Ok = $false; Aantal = 0; Dagen = 0; Laatst = $null }
    }
    $dagen = @($ev | ForEach-Object { $_.TimeCreated.Date } | Select-Object -Unique).Count
    [pscustomobject]@{ Ok = $true; Aantal = $ev.Count; Dagen = $dagen; Laatst = $(if ($ev.Count) { $ev[0].TimeCreated } else { $null }) }
}

# Overklokken van de processor: kan het, en wat levert het ongeveer op?
function Get-OverklokCpu([string]$Naam, [bool]$Laptop, [string]$Bord) {
    $n = $Naam.Trim()
    $r = [ordered]@{ Kort = 'niet mogelijk'; Winst = $false; Tekst = '' }
    if ($Laptop -or $n -match '\d{4,5}(U|H|HS|HX|P|Y|M)\b|Mobile') {
        $r.Tekst = 'Bij een laptop-processor kan dat niet: de fabrikant legt snelheid, stroom en koeling vast. Meer snelheid haal je hier uit koeling (stof weg, goede ondergrond) en de energiestand van Windows.'
    } elseif ($n -match '5[0-9]00X3D') {
        $r.Tekst = "AMD heeft overklokken bij deze processor uitgezet, ook de automatische variant (PBO). Dat komt door de extra cache (3D V-Cache) die niet tegen hogere spanning kan. Er is dus niets te winnen; deze processor is al een van de snelste voor spellen op dit platform. Snelheid haal je hier uit het geheugen (XMP/EXPO aan) en goede koeling."
    } elseif ($n -match 'Ryzen.*X3D') {
        $r.Kort = 'ca. 2-3% (PBO)'; $r.Winst = $true
        $r.Tekst = "Kan met PBO (Precision Boost Overdrive) en Curve Optimizer in de BIOS of in AMD Ryzen Master. Bij X3D-processors levert dat in spellen weinig op: ongeveer 2 à 3%. De processor wordt er warmer van; zorg voor goede koeling. Overklokken valt buiten de garantie van AMD."
    } elseif ($n -match 'Ryzen') {
        $r.Kort = 'ca. 2-10% (PBO)'; $r.Winst = $true
        $r.Tekst = "Kan met PBO (Precision Boost Overdrive), in de BIOS of met AMD Ryzen Master. Bij zwaar rekenwerk dat alle kernen gebruikt (video, 3D) levert het tot ongeveer 10% op; bij gewoon werk en de meeste spellen maar een paar procent. De processor wordt warmer en verbruikt meer stroom; goede koeling is nodig. Overklokken valt buiten de garantie van AMD."
    } elseif ($n -match 'Intel.*\d{4,5}K[FS]?\b') {
        if ($Bord -match '\bZ\d{2,3}') {
            $r.Kort = 'ca. 5-10% (indicatie)'; $r.Winst = $true
            $r.Tekst = "Deze Intel-processor (K) en het moederbord ($Bord) laten overklokken toe, in de BIOS of met Intel Extreme Tuning Utility. Reken op ongeveer 5 à 10%, afhankelijk van de koeling; dit getal is een indicatie, BitFit heeft het niet gemeten. De processor wordt warmer en verbruikt meer stroom. Overklokken valt buiten de garantie van Intel."
        } else {
            $r.Tekst = "De processor (K) kan het, maar overklokken vraagt een moederbord met een Z-chipset. $(if ($Bord) { "Dit moederbord ($Bord) heeft dat niet." } else { 'Dat kon BitFit niet vaststellen.' })"
        }
    } elseif ($n -match 'Intel') {
        $r.Tekst = 'Deze Intel-processor is vergrendeld: overklokken kan alleen bij K-modellen. Snelheid haal je hier uit het geheugen, koeling en de energiestand van Windows.'
    } else {
        $r.Kort = 'onbekend'
        $r.Tekst = 'Voor deze processor weet BitFit niet of overklokken kan. Kijk op de website van de fabrikant.'
    }
    return [pscustomobject]$r
}

# Videokaart: driver (versie en leeftijd) en wat overklokken ongeveer oplevert
function Get-GpuInfo([bool]$Laptop) {
    $kaarten = @(Get-CimInstance Win32_VideoController -ErrorAction Stop | Where-Object { [string]$_.Name -notmatch 'Basic|Remote|Virtual|Parsec|Mirror|Meta|DisplayLink' })
    if (-not $kaarten.Count) { return $null }
    $los = @($kaarten | Where-Object { [string]$_.Name -match 'NVIDIA|GeForce|Quadro|Radeon RX|Radeon Pro|Arc A|Arc B' })
    $k = $(if ($los.Count) { $los[0] } else { $kaarten[0] })
    $naam = ([string]$k.Name).Trim()
    $merk = $(if ($naam -match 'NVIDIA|GeForce|Quadro') { 'NVIDIA' } elseif ($naam -match 'Radeon|AMD') { 'AMD' } elseif ($naam -match 'Intel|Arc') { 'Intel' } else { '' })
    $datum = $null; try { $datum = [datetime]$k.DriverDate } catch { }
    $maanden = $(if ($datum) { [int][Math]::Floor(((Get-Date) - $datum).TotalDays / 30.4) } else { -1 })
    $versie = [string]$k.DriverVersion
    # NVIDIA: 32.0.15.6094 is driver 560.94
    if ($merk -eq 'NVIDIA' -and $versie -match '(\d+)\.(\d+)$') { $cijfers = ($Matches[1] + $Matches[2]); if ($cijfers.Length -ge 5) { $c = $cijfers.Substring($cijfers.Length - 5); $versie = "$($c.Substring(0,3)).$($c.Substring(3)) ($versie)" } }
    $oud = ($maanden -ge 6)
    $r = [ordered]@{ Kort = ''; Tekst = ''; DriverOud = $oud; DriverMaanden = $maanden; Winst = $false; Url = ''; UrlTekst = '' }
    $drv = $(if ($maanden -ge 0) { "driver $(if ($maanden -lt 1) { 'van deze maand' } elseif ($maanden -eq 1) { '1 maand oud' } else { "$maanden maanden oud" })" } else { 'driverdatum onbekend' })
    $tekst = @("Videokaart: $naam$(if ($los.Count -and $kaarten.Count -gt 1) { " (plus ingebouwde graphics)" })." , ("Driver: versie {0}{1}." -f $versie, $(if ($datum) { (", van {0:dd-MM-yyyy}" -f $datum) } else { '' })))
    if ($oud) {
        $tekst += $(switch ($merk) {
            'NVIDIA' { 'De driver is ouder dan een half jaar. Nieuwe drivers maken spellen vaak sneller en lossen fouten op. Werk bij met de NVIDIA-app (of via nvidia.com); Windows Update levert meestal een oudere versie.' }
            'AMD'    { 'De driver is ouder dan een half jaar. Nieuwe drivers maken spellen vaak sneller en lossen fouten op. Werk bij met AMD Software: Adrenalin Edition (of via amd.com).' }
            default  { 'De driver is ouder dan een half jaar. Kijk bij de fabrikant van de pc of videokaart, of in Windows Update > Optionele updates, of er een nieuwere is.' }
        })
        $r.Url = $(switch ($merk) { 'NVIDIA' { 'https://www.nvidia.com/nl-nl/drivers/' } 'AMD' { 'https://www.amd.com/nl/support/download/drivers.html' } 'Intel' { 'https://www.intel.com/content/www/us/en/download-center/home.html' } default { 'ms-settings:windowsupdate-optionalupdates' } })
        $r.UrlTekst = 'Nieuwe driver zoeken'
    } else { $tekst += 'De driver is recent genoeg.' }
    if (-not $los.Count) {
        $oc = 'niet zinvol'
        $tekst += 'Overklokken: bij ingebouwde graphics niet zinvol. Wat wel helpt: geheugen in dual channel en op volle snelheid, want de videochip gebruikt het werkgeheugen.'
    } elseif ($Laptop) {
        $oc = 'afgeraden'
        $tekst += 'Overklokken: bij een laptop afgeraden; de koeling is daar niet op berekend en de winst is klein.'
    } else {
        $oc = 'ca. 5-10% in spellen'; $r.Winst = $true
        $tekst += ("Overklokken: levert bij een losse videokaart in spellen meestal 5 à 10% meer beelden per seconde op. {0} Het kost meer stroom en warmte, en elke kaart haalt een ander resultaat. BitFit installeert daar niets voor (het vraagt extra software) en verandert niets." -f $(switch ($merk) { 'NVIDIA' { 'Het eenvoudigst met de automatische afstelling in de NVIDIA-app (Prestaties); handmatig kan met MSI Afterburner.' } 'AMD' { 'Het eenvoudigst met de afstelling in AMD Software: Adrenalin Edition (Prestaties > Afstemmen).' } default { '' } }))
    }
    $r.Kort = "$drv · overklokken: $oc"
    $r.Tekst = $tekst -join "`r`n`r`n"
    return [pscustomobject]$r
}

# ================================================================== analyse
function Invoke-Analyse {
    $script:modVersnellen.Taken.Clear()
    $script:modHardware.Taken.Clear()
    Write-Log ("=== Analyse {0:dd-MM-yyyy HH:mm} op {1} (beheerder: {2})" -f (Get-Date), $env:COMPUTERNAME, $script:isAdmin)

    # ---------------------------------------------------------- systeem
    Set-Status 'Systeem bekijken...' 5
    $os  = Get-CimInstance Win32_OperatingSystem
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $cs  = Get-CimInstance Win32_ComputerSystem
    $modules = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction SilentlyContinue)
    $ramBytes = [double]($modules | Measure-Object -Property Capacity -Sum).Sum
    if ($ramBytes -le 0) { $ramBytes = [double]$cs.TotalPhysicalMemory }
    $ramGB = [Math]::Round($ramBytes / 1GB, 1)
    $ramGebruiktPct = [Math]::Round(100 - ($os.FreePhysicalMemory / $os.TotalVisibleMemorySize * 100))
    $uptime = (Get-Date) - $os.LastBootUpTime
    $build  = [int]$os.BuildNumber
    $kernen = [Environment]::ProcessorCount
    Write-Log ("Windows build {0}; {1}; {2} GB, {3}% in gebruik" -f $build, $cpu.Name.Trim(), $ramGB, $ramGebruiktPct)

    $consoleUser = $cs.UserName
    $ikZelf = '{0}\{1}' -f $env:USERDOMAIN, $env:USERNAME
    if ($consoleUser -and $consoleUser -ne $ikZelf) {
        Add-Suggestie -Categorie 'Onderhoud' -Titel "Let op: het script draait als $ikZelf" -Impact 'Klein' `
            -Toelichting "Aangemeld is $consoleUser. Opstartprogramma's, tijdelijke bestanden en prullenbak van $consoleUser worden dan niet bekeken. Meld je aan als een gebruiker met beheerdersrechten en start het daar."
    }

    # ---------------------------------------------------------- herstart
    $hsWU = Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    $hsCBS = Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
    $herstartOpen = ($hsWU -or $hsCBS)
    Write-Log ("Herstart: opgestart {0:dd-MM HH:mm} ({1:N1} uur geleden); Windows Update wacht: {2}; onderdelenopslag wacht: {3}" -f $os.LastBootUpTime, $uptime.TotalHours, $hsWU, $hsCBS)
    if ($herstartOpen -or $uptime.TotalDays -ge 3) {
        $reden = @()
        if ($herstartOpen) { $reden += 'Windows Update wacht op een herstart' }
        if ($uptime.TotalDays -ge 3) { $reden += ('de pc is al {0:N0} dagen niet opnieuw opgestart' -f $uptime.TotalDays) }
        Add-Suggestie -Categorie 'Onderhoud' -Titel 'Opnieuw opstarten' -Impact $(if ($herstartOpen) { 'Middel' } else { 'Klein' }) -Risico 'Laag' `
            -Toelichting (($reden -join ' en ') + ". 'Afsluiten' is met Snel opstarten geen echte herstart; 'Opnieuw opstarten' wel. Het script vraagt na afloop nog of het nu mag.") `
            -Actie $actHerstart
    }

    # ---------------------------------------------------------- opstartprogramma's
    Set-Status 'Opstartprogramma''s bekijken...' 12
    $approvedBasis = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
    $opstartBronnen = @(
        @{ Soort = 'Reg'; Bron = 'Register, alleen jij';                 Pad = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run';             Approved = "HKCU:\$approvedBasis\Run";           Admin = $false },
        @{ Soort = 'Reg'; Bron = 'Register, alle gebruikers';            Pad = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run';             Approved = "HKLM:\$approvedBasis\Run";           Admin = $true  },
        @{ Soort = 'Reg'; Bron = 'Register, alle gebruikers (32-bit)';   Pad = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Approved = "HKLM:\$approvedBasis\Run32";         Admin = $true  },
        @{ Soort = 'Map'; Bron = 'Map Opstarten, alleen jij';            Pad = [Environment]::GetFolderPath('Startup');                           Approved = "HKCU:\$approvedBasis\StartupFolder"; Admin = $false },
        @{ Soort = 'Map'; Bron = 'Map Opstarten, alle gebruikers';       Pad = [Environment]::GetFolderPath('CommonStartup');                     Approved = "HKLM:\$approvedBasis\StartupFolder"; Admin = $true  }
    )
    $wsh = $null
    try { $wsh = New-Object -ComObject WScript.Shell } catch { }

    $opstartItems = foreach ($b in $opstartBronnen) {
        if (-not $b.Pad -or -not (Test-Path -LiteralPath $b.Pad)) { continue }
        if ($b.Soort -eq 'Reg') {
            $key = Get-Item -LiteralPath $b.Pad
            foreach ($naam in $key.GetValueNames()) {
                if (-not $naam) { continue }
                [pscustomobject]@{ Naam = $naam; Opdracht = [string]$key.GetValue($naam); Bron = $b.Bron; Approved = $b.Approved; Admin = $b.Admin }
            }
        } else {
            foreach ($f in @(Get-ChildItem -LiteralPath $b.Pad -File -Force -ErrorAction SilentlyContinue)) {
                if ($f.Name -eq 'desktop.ini') { continue }
                $doelPad = $f.FullName
                if ($wsh -and $f.Extension -eq '.lnk') {
                    try { $t = $wsh.CreateShortcut($f.FullName).TargetPath; if ($t) { $doelPad = $t } } catch { }
                }
                [pscustomobject]@{ Naam = $f.Name; Opdracht = $doelPad; Bron = $b.Bron; Approved = $b.Approved; Admin = $b.Admin }
            }
        }
    }
    $actiefOpstart = @(@($opstartItems) | Where-Object { $_ -and -not (Test-OpstartUit $_.Approved $_.Naam) })
    Write-Log ("Opstartprogramma's actief: {0}" -f $actiefOpstart.Count)

    $patroonBeschermd = 'SecurityHealth|Windows Defender|MsMpEng|Realtek|RtkAud|Synaptics|ETDCtrl|\bElan|igfx|IntelGraphics|NVIDIA|nvcpl|Radeon|AMD Software|Nahimic|Dolby|Waves|MaxxAudio|Bluetooth|Avast|\bAVG\b|ESET|egui|Kaspersky|Norton|McAfee|Sophos|Bitdefender|Malwarebytes|Trend ?Micro|F-Secure|KPN ?Veilig|ASUS ?Optimization|AsusOptimization'
    $patroonSync      = 'OneDrive|Dropbox|Google ?Drive|iCloud|Bitwarden|KeePass|1Password|Tailscale|NordVPN'
    $opstartImpact    = if ($actiefOpstart.Count -ge 8) { 'Middel' } else { 'Klein' }

    foreach ($o in $actiefOpstart) {
        $tekst = "$($o.Naam) $($o.Opdracht)"
        if ($tekst -match $patroonBeschermd) {
            $risico = 'Hoog'; $impact = 'Klein'
            $extra = 'Dit lijkt beveiliging of een stuurprogramma (geluid, touchpad, beeld, toetsen). Liever laten staan.'
        } elseif ($tekst -match $patroonSync) {
            $risico = 'Middel'; $impact = $opstartImpact
            $extra = 'Synchronisatie, kluis of VPN start dan niet vanzelf; je moet het programma zelf openen.'
        } else {
            $risico = 'Laag'; $impact = $opstartImpact
            $extra = 'Het programma blijft gewoon werken als je het zelf opent; het start alleen niet meer vanzelf.'
        }
        Add-Suggestie -Categorie 'Opstarten' -Titel $o.Naam -Impact $impact -Risico $risico `
            -Toelichting ("{0}`r`n`r`nWaar: {1}`r`nOpdracht: {2}`r`n`r`nTerug te zetten met 'Wijzigingen terugdraaien' of in Taakbeheer > Opstarten." -f $extra, $o.Bron, $o.Opdracht) `
            -Actie $actOpstartUit -Data @{ Naam = $o.Naam; Approved = $o.Approved } -Admin:([bool]$o.Admin)
    }
    # Store-apps die automatisch starten. Windows bewaart dat per app als 'State':
    # 2 = aan, 1 = uitgezet door de gebruiker, 4 = aan door beleid (niet te wijzigen)
    $storeNamen = @{}
    foreach ($st in $script:modVerwijderen.Taken) {
        if ($st.Data.Type -eq 'Store-app' -and $st.Data.PakketFamilie) { $storeNamen[[string]$st.Data.PakketFamilie] = [string]$st.Data.Naam }
    }
    $appBasis = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
    $nStore = 0
    if (Test-Path -LiteralPath $appBasis) {
        foreach ($fam in @(Get-ChildItem -LiteralPath $appBasis -ErrorAction SilentlyContinue)) {
            foreach ($opstartTaak in @(Get-ChildItem -LiteralPath $fam.PSPath -ErrorAction SilentlyContinue)) {
                $staat = (Get-ItemProperty -LiteralPath $opstartTaak.PSPath -Name State -ErrorAction SilentlyContinue).State
                if ($staat -notin 2, 4) { continue }
                $nStore++
                $appNaam = $(if ($storeNamen.ContainsKey($fam.PSChildName)) { $storeNamen[$fam.PSChildName] } else { ($fam.PSChildName -split '_')[0] })
                $tekst = "$appNaam $($fam.PSChildName)"
                if ($staat -eq 4) {
                    Add-Suggestie -Categorie 'Opstarten' -Titel "$appNaam (Store-app, vastgezet)" -Impact 'Klein' `
                        -Toelichting "Deze Store-app start automatisch omdat een beleid (bijvoorbeeld van werk of school) dat zo instelt. BitFit en jij kunnen dat niet uitzetten.`r`n`r`nApp: $($fam.PSChildName)"
                    continue
                }
                if ($tekst -match $patroonBeschermd) {
                    $risico = 'Hoog'; $extra = 'Dit lijkt beveiliging of een stuurprogramma. Liever laten staan.'
                } elseif ($tekst -match $patroonSync) {
                    $risico = 'Middel'; $extra = 'Synchronisatie, kluis of VPN start dan niet vanzelf; je moet de app zelf openen.'
                } else {
                    $risico = 'Laag'; $extra = 'De app blijft gewoon werken als je hem zelf opent; hij start alleen niet meer vanzelf.'
                }
                Add-Suggestie -Categorie 'Opstarten' -Titel "$appNaam (Store-app)" -Impact $opstartImpact -Risico $risico `
                    -Toelichting ("{0}`r`n`r`nApp: {1}`r`nOpstarttaak: {2}`r`n`r`nDit is dezelfde schakelaar als in Instellingen > Apps > Opstarten. Terug te zetten met 'Wijzigingen terugdraaien' of daar." -f $extra, $fam.PSChildName, $opstartTaak.PSChildName) `
                    -Actie $actStoreOpstartUit -Data @{ Sleutel = $opstartTaak.PSPath; Naam = $appNaam }
            }
        }
    }
    Write-Log ("Store-apps die automatisch starten: {0}" -f $nStore)

    # ---------------------------------------------------------- processen
    Set-Status 'Meten welke programma''s nu veel vragen (5 seconden)...' 20
    $cpuVoor = @{}
    foreach ($p in Get-Process) { if ($null -ne $p.CPU) { $cpuVoor[$p.Id] = $p.CPU } }
    Wait-Even 5
    Update-Scherm
    $sessie = (Get-Process -Id $PID).SessionId
    $uitsluiten = @('Idle', 'System', 'Registry', 'smss', 'csrss', 'wininit', 'winlogon', 'services', 'lsass', 'LsaIso', 'svchost',
        'dwm', 'explorer', 'fontdrvhost', 'sihost', 'ctfmon', 'Memory Compression', 'MsMpEng', 'NisSrv', 'SecurityHealthService',
        'SecurityHealthSystray', 'SearchHost', 'SearchApp', 'SearchIndexer', 'StartMenuExperienceHost', 'ShellExperienceHost',
        'RuntimeBroker', 'TextInputHost', 'audiodg', 'spoolsv', 'powershell', 'pwsh', 'powershell_ise', 'conhost', 'WindowsTerminal',
        'OpenConsole', 'WmiPrvSE', 'dllhost', 'taskhostw', 'ApplicationFrameHost', 'SystemSettings', 'smartscreen', 'LockApp',
        'Widgets', 'WidgetService', 'backgroundTaskHost', 'CompPkgSrv', 'MoUsoCoreWorker', 'TiWorker', 'TrustedInstaller',
        'msedgewebview2', 'dasHost', 'unsecapp', 'PhoneExperienceHost', 'CrossDeviceService')

    $rijen = foreach ($p in Get-Process) {
        $pct = 0
        if ($null -ne $p.CPU -and $cpuVoor.ContainsKey($p.Id)) { $pct = ($p.CPU - $cpuVoor[$p.Id]) / 5 / $kernen * 100 }
        [pscustomobject]@{ Naam = $p.ProcessName; Id = $p.Id; Sessie = $p.SessionId; Mem = [double]$p.WorkingSet64; Cpu = $pct; Venster = $p.MainWindowHandle }
    }
    $groepen = @($rijen | Where-Object { $_.Sessie -eq $sessie -and $_.Id -ne $PID -and $uitsluiten -notcontains $_.Naam } |
        Group-Object Naam | ForEach-Object {
            [pscustomobject]@{
                Naam         = $_.Name
                Aantal       = $_.Count
                Mem          = [double]($_.Group | Measure-Object Mem -Sum).Sum
                Cpu          = [double]($_.Group | Measure-Object Cpu -Sum).Sum
                HeeftVenster = [bool]($_.Group | Where-Object { $_.Venster -ne [IntPtr]::Zero })
            }
        })
    foreach ($g in ($groepen | Sort-Object Mem -Descending | Select-Object -First 8)) {
        Write-Log ("  {0,-28} {1,9}  {2,5:N1}% CPU" -f $g.Naam, (Format-Grootte $g.Mem), $g.Cpu)
    }
    # Is het geheugen krap, dan ook programma's vanaf 300 MB noemen
    $memGrens = $(if ($ramGebruiktPct -ge 80) { 300MB } else { 500MB })
    foreach ($g in ($groepen | Where-Object { $_.Mem -ge $memGrens -or $_.Cpu -ge 15 } | Sort-Object Mem -Descending | Select-Object -First 10)) {
        $waarom = @()
        if ($g.Mem -ge $memGrens) { $waarom += "gebruikt nu $(Format-Grootte $g.Mem) geheugen" }
        if ($g.Cpu -ge 15)    { $waarom += ('gebruikt nu {0:N0}% van de processor' -f $g.Cpu) }
        if ($g.HeeftVenster) {
            $risico = 'Laag'; $hoe = 'Het script vraagt het programma netjes te sluiten; heb je iets niet opgeslagen, dan krijg je de vraag om op te slaan.'
        } else {
            $risico = 'Middel'; $hoe = 'Het heeft geen venster en wordt daarom geforceerd gestopt.'
        }
        $impact = if ($g.Cpu -ge 30 -or ($g.Mem -ge 1GB -and $ramGebruiktPct -ge 80)) { 'Middel' } else { 'Klein' }
        Add-Suggestie -Categorie 'Processen' -Titel "$($g.Naam) nu afsluiten" -Impact $impact -Risico $risico `
            -Toelichting ("Dit programma {0}.`r`n`r`n{1}`r`n`r`nDit helpt alleen tot het programma weer start. Start het automatisch, zet het dan ook uit bij Opstarten." -f ($waarom -join ' en '), $hoe) `
            -Actie $actProcesSluiten -Data @{ Naam = $g.Naam; Sessie = $sessie }
    }

    # ---------------------------------------------------------- geheugen: hoe staat het er nu voor
    try {
        $commitLimiet = [double]$os.TotalVirtualMemorySize * 1KB
        $commitPct = $(if ($commitLimiet -gt 0) { [Math]::Round(100 - [double]$os.FreeVirtualMemory * 1KB / $commitLimiet * 100) } else { 0 })
        $inGebruik = $ramBytes * $ramGebruiktPct / 100
        $grootste = @($groepen | Sort-Object Mem -Descending | Select-Object -First 5 | ForEach-Object { '{0} ({1})' -f $_.Naam, (Format-Grootte $_.Mem) })
        $krap = ($ramGebruiktPct -ge 85 -or $commitPct -ge 90)
        Write-Log ("Geheugen nu: {0}% in gebruik; toegewezen {1}% van de limiet ({2})" -f $ramGebruiktPct, $commitPct, (Format-Grootte $commitLimiet))
        $toel = "Nu in gebruik: {0} van {1} ({2}%). Toegewezen (wat programma's hebben gereserveerd, geheugen plus wisselbestand): {3}% van de limiet van {4}.`r`n`r`nDe grootste verbruikers nu: {5}.`r`n`r`n" -f (Format-Grootte $inGebruik), (Format-Grootte $ramBytes), $ramGebruiktPct, $commitPct, (Format-Grootte $commitLimiet), $(if ($grootste.Count) { $grootste -join ', ' } else { 'onbekend' })
        if ($krap) { $toel += "Dat is krap: Windows moet nu geheugen naar de schijf schrijven, en dat maakt de pc traag. Sluit wat je niet gebruikt (hieronder staan de programma's die nu veel vragen).`r`n`r`n" }
        $toel += "Waarom BitFit geen knop 'geheugen opschonen' heeft: zulke programma's halen alleen het geheugen leeg dat Windows als snelle voorraad gebruikt. Daarna moet alles weer van de schijf komen, dus de pc wordt er eerst trager van. Vrij geheugen is in Windows onbenut geheugen.`r`n`r`nWat wel helpt:`r`n- programma's sluiten die veel vragen (hieronder);`r`n- minder programma's laten meestarten (groep Opstarten);`r`n- in de browser slaaptabbladen aan laten (Edge: Instellingen > Systeem en prestaties; Chrome: Instellingen > Prestaties > Geheugenbesparing);`r`n- zit het bij normaal werk vaak boven de 80%: meer geheugen (zie Hardware versnellen)."
        Add-Suggestie -Categorie 'Processen' -Titel ("Geheugen nu: {0}% in gebruik ({1} van {2})" -f $ramGebruiktPct, (Format-Grootte $inGebruik), (Format-Grootte $ramBytes)) `
            -Impact $(if ($krap) { 'Middel' } else { 'Geen' }) -TitelRood:$krap -Volgorde 1 -Toelichting $toel `
            -Openen $openTaakbeheer -OpenenTekst 'Taakbeheer openen'
    } catch { Write-Log "Geheugen nu: $($_.Exception.Message)" }

    # Geheugencompressie (standaard aan; alleen melden als het uit staat)
    try {
        $mma = Get-MMAgent -ErrorAction Stop
        $sysMainUit = ((Get-ServiceStartModus 'SysMain') -eq 'disabled')
        if ($sysMainUit -or -not $mma.MemoryCompression) {
            Write-Log ("Geheugencompressie: {0}; SysMain uitgeschakeld: {1}" -f $mma.MemoryCompression, $sysMainUit)
            Add-Suggestie -Categorie 'Instellingen' -Titel 'Geheugencompressie weer aanzetten' -Impact $(if ($ramGB -le 8) { 'Middel' } else { 'Klein' }) -Risico 'Laag' -Admin `
                -Toelichting ("Windows perst weinig gebruikt geheugen samen in plaats van het naar de schijf te schrijven. Dat is veel sneller, vooral met {0} geheugen. Het staat standaard aan, maar hier staat het uit{1}. Optimalisatieprogramma's zetten dit soms uit.`r`n`r`nWerkt na een herstart. Terug te zetten met de knop Wijzigingen terugdraaien." -f (Format-Grootte $ramBytes), $(if ($sysMainUit) { ' (de service SysMain, die daarvoor nodig is, is uitgeschakeld; BitFit zet die weer op automatisch)' } else { '' })) `
                -Actie $actGeheugenCompressie -Data @{ SysMainUit = $sysMainUit }
        }
    } catch { Write-Log "Geheugencompressie nakijken: $($_.Exception.Message)" }

    # Wisselbestand: geen of een heel klein wisselbestand geeft 'onvoldoende geheugen' en vastlopers
    try {
        if (-not $cs.AutomaticManagedPagefile) {
            $pfs = @(Get-CimInstance Win32_PageFileSetting -ErrorAction SilentlyContinue)
            $zelfBeheerd = @($pfs | Where-Object { [int]$_.MaximumSize -eq 0 }).Count
            $maxMB = [double]($pfs | Measure-Object MaximumSize -Sum).Sum
            Write-Log ("Wisselbestand: zelf ingesteld; {0} bestand(en), samen max {1} MB" -f $pfs.Count, $maxMB)
            $probleem = $null
            if ($pfs.Count -eq 0) { $probleem = 'Er is geen wisselbestand.' }
            elseif (-not $zelfBeheerd -and $maxMB -lt 4096) { $probleem = "Het wisselbestand mag hoogstens $maxMB MB worden." }
            if ($probleem) {
                Add-Suggestie -Categorie 'Instellingen' -Titel 'Wisselbestand door Windows laten beheren' -Impact $(if ($ramGB -le 8 -or $commitPct -ge 80) { 'Middel' } else { 'Klein' }) -Risico 'Laag' -Admin `
                    -Toelichting ("{0} Als het geheugen vol raakt, kan Windows dan nergens heen: programma's lopen vast of sluiten met 'onvoldoende geheugen', ook als er nog schijfruimte genoeg is. Een wisselbestand uitzetten maakt een pc niet sneller.`r`n`r`nBitFit zet het terug op de standaard: Windows bepaalt zelf de grootte. Werkt na een herstart. Terug te zetten met de knop Wijzigingen terugdraaien." -f $probleem) `
                    -Actie $actWisselbestand
            }
        }
    } catch { Write-Log "Wisselbestand nakijken: $($_.Exception.Message)" }

    # ---------------------------------------------------------- schijven
    Set-Status 'Schijven bekijken...' 30
    $sysLetter = $env:SystemDrive.TrimEnd(':')
    $sysDisk = $null
    try {
        $part = Get-Partition -DriveLetter $sysLetter -ErrorAction Stop
        $sysDisk = Get-PhysicalDisk -ErrorAction Stop | Where-Object { [string]$_.DeviceId -eq [string]$part.DiskNumber } | Select-Object -First 1
    } catch { }
    $soort = 'Onbekend'
    if ($sysDisk) {
        $soort = [string]$sysDisk.MediaType
        if ($soort -notin 'HDD', 'SSD' -and [string]$sysDisk.BusType -eq 'NVMe') { $soort = 'SSD' }
        Write-Log ("Systeemschijf: {0} ({1}, {2}), {3}" -f $sysDisk.FriendlyName, $soort, $sysDisk.BusType, $sysDisk.HealthStatus)
    }

    $schijven = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady -and $_.TotalSize -gt 0 })
    $sysVrijPct = 100; $script:sysVrijTekst = ''
    foreach ($s in $schijven) {
        $pct = $s.AvailableFreeSpace / $s.TotalSize * 100
        Write-Log ("  {0}  {1} vrij van {2}" -f $s.Name, (Format-Grootte $s.AvailableFreeSpace), (Format-Grootte $s.TotalSize))
        if ($s.Name -eq ($env:SystemDrive + '\')) {
            $sysVrijPct = $pct
            $script:sysVrijTekst = '{0} {1} vrij van {2}' -f $env:SystemDrive, (Format-Grootte $s.AvailableFreeSpace), (Format-Grootte $s.TotalSize)
            if ($pct -lt 15) {
                Add-Suggestie -Categorie 'Opslag' -Titel "Schijf $env:SystemDrive is bijna vol (nog $([Math]::Round($pct))% vrij)" -Impact 'Hoog' `
                    -Toelichting 'Onder ongeveer 15% vrije ruimte wordt Windows merkbaar trager. Vink de opruimregels in deze groep aan en verplaats grote bestanden.' `
                    -Openen $openInstelling -Data @{ Uri = 'ms-settings:storagesense' } -OpenenTekst 'Opslaginstellingen'
            }
        } elseif ($pct -lt 10) {
            Add-Suggestie -Categorie 'Opslag' -Titel "Schijf $($s.Name) is bijna vol" -Impact 'Klein' -Toelichting 'Ruim op of verplaats bestanden.'
        }
    }

    # Alleen een harde schijf (HDD) defragmenteren. Een SSD heeft dat niet nodig, en de TRIM
    # die een SSD wel nodig heeft, doet Windows zelf al op de achtergrond.
    if ($soort -eq 'HDD') {
        Add-Suggestie -Categorie 'Opslag' -Titel 'Harde schijf defragmenteren' -Impact 'Klein' -Risico 'Geen' `
            -Toelichting 'Defragmenteert schijf C:. Dat kan lang duren. Windows doet dit normaal ook wekelijks zelf.' `
            -Actie $actOptimaliseer -Data @{ Letter = $sysLetter; Soort = $soort } -Admin
    }

    # ---------------------------------------------------------- opruimen
    Set-Status 'Op te ruimen bestanden meten...' 40
    $vw = Get-VersnelVoorwerk
    $grens = (Get-Date).AddDays(-1)
    $nietNodig = "`r`n`r`nLet op: opruimen maakt de pc alleen sneller als de schijf bijna vol is. Dat is hier niet zo."
    $opruimImpact = {
        param([double]$Bytes)
        if ($sysVrijPct -lt 15) { if ($Bytes -ge 1GB) { 'Hoog' } else { 'Middel' } } else { 'Klein' }
    }
    $extraTekst = if ($sysVrijPct -ge 15) { $nietNodig } else { '' }

    $tempGebruiker = [IO.Path]::GetTempPath()
    $g = [double]$vw.TempGebruiker
    Write-Log ("Tijdelijke bestanden gebruiker: {0}" -f (Format-Grootte $g))
    if ($g -ge 100MB) {
        Add-Suggestie -Categorie 'Opslag' -Titel "Tijdelijke bestanden van jou opruimen (ca. $(Format-Grootte $g))" -Impact (& $opruimImpact $g) -Risico 'Laag' `
            -Toelichting "Alleen bestanden ouder dan 24 uur in $tempGebruiker. Bestanden die in gebruik zijn, worden overgeslagen.$extraTekst" `
            -Actie $actOpruimen -Data @{ Pad = $tempGebruiker }
    }

    if ($script:isAdmin) {
        $tempWindows = Join-Path $env:windir 'Temp'
        $g = [double]$vw.TempWindows
        Write-Log ("Tijdelijke bestanden Windows: {0}" -f (Format-Grootte $g))
        if ($g -ge 100MB) {
            Add-Suggestie -Categorie 'Opslag' -Titel "Tijdelijke bestanden van Windows opruimen (ca. $(Format-Grootte $g))" -Impact (& $opruimImpact $g) -Risico 'Laag' `
                -Toelichting "Alleen bestanden ouder dan 24 uur in $tempWindows.$extraTekst" `
                -Actie $actOpruimen -Data @{ Pad = $tempWindows } -Admin
        }
    }
    Update-Scherm

    $prullenPaden = @($vw.PrullenPaden)
    $g = [double]$vw.Prullenbak
    Write-Log ("Prullenbak: {0}" -f (Format-Grootte $g))
    if ($g -ge 200MB) {
        Add-Suggestie -Categorie 'Opslag' -Titel "Prullenbak legen (ca. $(Format-Grootte $g))" -Impact (& $opruimImpact $g) -Risico 'Middel' `
            -Toelichting "Wat in de prullenbak zit, is daarna echt weg. Kijk er eerst even in.$extraTekst" `
            -Actie $actPrullenbak -Data @{ Paden = $prullenPaden; Grootte = $g }
    }

    if ($script:isAdmin) {
        Set-Status 'Update-bestanden meten...' 50
        $wuPad = Join-Path $env:windir 'SoftwareDistribution\Download'
        $g = [double]$vw.WuDownload
        Write-Log ("Downloads Windows Update: {0}" -f (Format-Grootte $g))
        if ($g -ge 500MB) {
            Add-Suggestie -Categorie 'Opslag' -Titel "Downloadmap van Windows Update legen (ca. $(Format-Grootte $g))" -Impact (& $opruimImpact $g) -Risico 'Laag' `
                -Toelichting "Niet doen terwijl Windows Update bezig is. Windows downloadt wat het nog nodig heeft opnieuw.$extraTekst" `
                -Actie $actUpdateCache -Data @{ Pad = $wuPad } -Admin
        }

        if (Get-Command Delete-DeliveryOptimizationCache -ErrorAction SilentlyContinue) {
            $doPad = Join-Path $env:windir 'ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache'
            $g = [double]$vw.DoCache
            Write-Log ("Leveringsoptimalisatie: {0}" -f (Format-Grootte $g))
            if ($g -ge 200MB) {
                Add-Suggestie -Categorie 'Opslag' -Titel "Opgeslagen update-stukjes wissen (ca. $(Format-Grootte $g))" -Impact (& $opruimImpact $g) -Risico 'Geen' `
                    -Toelichting "Cache van Leveringsoptimalisatie: delen van updates die Windows bewaart om met andere pc's te delen.$extraTekst" `
                    -Actie $actDoCache -Admin
            }
        }

        $od = Get-OnderdelenMeting
        $script:onderdelenExtra = $extraTekst
        if (-not $od) { Start-OnderdelenMeting }
        if (-not $od -or [double]$od.Terug -ge 100MB) {
            Add-Suggestie -Categorie 'Opslag' -Titel $(if ($od) { 'Oude versies van Windows-onderdelen opruimen (ca. {0})' -f (Format-Grootte ([double]$od.Terug)) } else { 'Oude versies van Windows-onderdelen opruimen (grootte wordt gemeten)' }) `
                -Impact $(if ($od) { & $opruimImpact ([double]$od.Terug) } elseif ($sysVrijPct -lt 15) { 'Middel' } else { 'Klein' }) -Risico 'Laag' `
                -Toelichting ((Get-OnderdelenTekst $od) + $extraTekst) -Actie $actDism -Admin
        }

        # Vorige Windows-installatie (na een grote Windows-update; Windows wist hem zelf na 10 dagen)
        $oudWin = Join-Path $env:SystemDrive 'Windows.old'
        if (Test-Path -LiteralPath $oudWin) {
            $gOud = Get-MapGrootte $oudWin
            if ($gOud -ge 500MB) {
                Add-Suggestie -Categorie 'Opslag' -Titel "Vorige Windows-installatie verwijderen (Windows.old, ca. $(Format-Grootte $gOud))" -Impact (& $opruimImpact $gOud) `
                    -Toelichting ("Na een grote Windows-update bewaart Windows de vorige versie in de map Windows.old ({0}), zodat je terug kunt. Windows wist die map zelf na ongeveer 10 dagen. Werkt alles goed, dan kun je hem eerder verwijderen: in Instellingen > Systeem > Opslag > Tijdelijke bestanden, vink 'Vorige Windows-installatie(s)' aan en klik op Bestanden verwijderen. Daarna kun je niet meer terug naar de vorige Windows-versie.{1}" -f (Format-Grootte $gOud), $extraTekst) `
                    -Openen $openInstelling -Data @{ Uri = 'ms-settings:storagepolicies' } -OpenenTekst 'Opslag openen'
            }
        }
    }

    $hiber = Get-Item -LiteralPath "$env:SystemDrive\hiberfil.sys" -Force -ErrorAction SilentlyContinue
    if ($hiber -and $sysVrijPct -lt 15 -and $hiber.Length -ge 2GB) {
        Add-Suggestie -Categorie 'Opslag' -Titel "Sluimerstand uitzetten (maakt $(Format-Grootte $hiber.Length) vrij)" -Impact 'Middel' -Risico 'Middel' `
            -Toelichting 'Daarmee verdwijnen ook Sluimerstand en Snel opstarten; een koude start kan iets langer duren. De gewone slaapstand blijft werken. Terug te zetten met de knop Wijzigingen terugdraaien.' `
            -Actie $actSlaapstandUit -Admin
    }

    Set-Status 'Grote bestanden zoeken...' 60
    $downloads = $vw.DownloadsPad
    $groot = @($vw.Groot)
    if ($groot.Count -gt 0) {
        $som = [double]($groot | Measure-Object Length -Sum).Sum
        $regels = ($groot | ForEach-Object { '{0,9}   {1}' -f (Format-Grootte $_.Length), $_.FullName }) -join "`r`n"
        foreach ($f in $groot) { Write-Log ("Groot bestand: {0} {1}" -f (Format-Grootte $f.Length), $f.FullName) }
        Add-Suggestie -Categorie 'Opslag' -Titel "Grote bestanden nalopen ($($groot.Count) stuks, samen $(Format-Grootte $som))" -Impact (& $opruimImpact $som) `
            -Toelichting "BitFit verwijdert nooit je eigen bestanden. Verplaats ze (bijv. naar de NAS) of verwijder ze zelf:`r`n`r`n$regels" `
            -Openen $openVerkenner -Data @{ Selecteer = $groot[0].FullName } -OpenenTekst 'Grootste tonen'
    }
    $dlGrootte = [double]$vw.Downloads
    if ($dlGrootte -ge 5GB) {
        Add-Suggestie -Categorie 'Opslag' -Titel "Map Downloads is $(Format-Grootte $dlGrootte)" -Impact (& $opruimImpact $dlGrootte) `
            -Toelichting 'Oude installatiebestanden en downloads kunnen vaak weg. Sorteer in Verkenner op grootte. BitFit verwijdert hier niets.' `
            -Openen $openVerkenner -Data @{ Map = $downloads } -OpenenTekst 'Downloads openen'
    }

    # ---------------------------------------------------------- wisselbestand
    Set-Status 'Wisselbestand bekijken...' 72
    try {
        $pfs = @(Get-CimInstance Win32_PageFileUsage -ErrorAction Stop)
        $autoPf = [bool]$cs.AutomaticManagedPagefile
        $soorten = @{}
        foreach ($s in $schijven) { $l = $s.Name.Substring(0, 1); $soorten[$l] = Get-SchijfSoort $l }
        $heeftSsd = @($soorten.Values | Where-Object { $_ -like '*SSD' }).Count -gt 0
        $pfTekst = @($pfs | ForEach-Object { '{0} ({1}, {2:N1} GB, hoogste gebruik {3:N1} GB)' -f $_.Name, $soorten[([string]$_.Name).Substring(0, 1)], ($_.AllocatedBaseSize / 1024), ($_.PeakUsage / 1024) }) -join "`r`n"
        Write-Log ("Wisselbestand: automatisch={0}; {1}" -f $autoPf, ($pfTekst -replace "`r`n", '; '))
        $openPf = { param($d) Start-Process -FilePath "$env:windir\System32\SystemPropertiesPerformance.exe" }
        $hoe = "Zo pas je het aan: Prestatieopties > tabblad Geavanceerd > Virtueel geheugen > Wijzigen. Daarna is een herstart nodig."
        $opHdd = @($pfs | Where-Object { $soorten[([string]$_.Name).Substring(0, 1)] -eq 'HDD' })
        if ($pfs.Count -eq 0) {
            Add-Suggestie -Categorie 'Opslag' -Titel 'Er is geen wisselbestand' -Impact 'Middel' `
                -Toelichting "Windows gebruikt het wisselbestand als het geheugen vol raakt. Zonder wisselbestand kunnen programma's dan vastlopen of foutmeldingen geven. Zet 'Wisselbestandsgrootte automatisch beheren voor alle stations' aan.`r`n`r`n$hoe" `
                -Openen $openPf -OpenenTekst 'Prestatieopties openen'
        } elseif ($opHdd.Count -and $heeftSsd) {
            Add-Suggestie -Categorie 'Opslag' -Titel "Wisselbestand staat op een harde schijf ($(($opHdd | ForEach-Object { ([string]$_.Name).Substring(0, 2) }) -join ', '))" -Impact 'Middel' `
                -Toelichting "Het wisselbestand staat op een draaiende harde schijf, terwijl deze pc ook een SSD heeft. Als het geheugen vol raakt, wordt alles daardoor extra traag. Zet het wisselbestand op de SSD (meestal C:) en op de harde schijf op 'Geen wisselbestand'.`r`n`r`nNu:`r`n$pfTekst`r`n`r`n$hoe" `
                -Openen $openPf -OpenenTekst 'Prestatieopties openen'
        } elseif (-not $autoPf -and @($pfs | Where-Object { $_.AllocatedBaseSize -gt 0 -and $_.PeakUsage -ge 0.8 * $_.AllocatedBaseSize }).Count) {
            Add-Suggestie -Categorie 'Opslag' -Titel 'Wisselbestand is handmatig ingesteld en raakt vol' -Impact 'Middel' `
                -Toelichting "Het wisselbestand heeft een vaste grootte en is al bijna helemaal gebruikt geweest. Dan kunnen programma's vastlopen. Laat Windows de grootte automatisch beheren.`r`n`r`nNu:`r`n$pfTekst`r`n`r`n$hoe" `
                -Openen $openPf -OpenenTekst 'Prestatieopties openen'
        } elseif (-not $autoPf) {
            Add-Suggestie -Categorie 'Opslag' -Titel 'Wisselbestand is handmatig ingesteld' -Impact 'Klein' `
                -Toelichting "Prima als je dat bewust zo hebt gedaan. Anders is 'automatisch beheren' de veiligste keuze: Windows maakt het dan groter als dat nodig is.`r`n`r`nNu:`r`n$pfTekst`r`n`r`n$hoe" `
                -Openen $openPf -OpenenTekst 'Prestatieopties openen'
        } else {
            Add-Suggestie -Categorie 'Opslag' -Titel 'Wisselbestand: in orde' -Impact 'Geen' `
                -Toelichting "Windows beheert het wisselbestand automatisch, en het staat op de snelste schijf. Verplaatsen levert niets op.`r`n`r`nNu:`r`n$pfTekst" `
                -Openen $openPf -OpenenTekst 'Prestatieopties openen'
        }
    } catch {
        Write-Log "Wisselbestand: $($_.Exception.Message)"
    }

    # ---------------------------------------------------------- services
    Set-Status 'Services bekijken...' 75
    $serviceKandidaten = @(
        @{ Naam = 'DiagTrack';  Omschr = 'Telemetrie: stuurt gebruiksgegevens naar Microsoft'; Risico = 'Laag' },
        @{ Naam = 'MapsBroker'; Omschr = 'Downloadbeheer voor offline kaarten';                 Risico = 'Laag' },
        @{ Naam = 'Fax';        Omschr = 'Faxservice';                                          Risico = 'Laag' },
        @{ Naam = 'RetailDemo'; Omschr = 'Demonstratiemodus voor winkels';                      Risico = 'Geen' }
    )
    if ($soort -eq 'HDD') {
        $serviceKandidaten += @{ Naam = 'WSearch'; Omschr = 'Zoekindexering. Zoeken in Start, Verkenner en Outlook wordt daarna trager'; Risico = 'Middel' }
    }
    foreach ($k in $serviceKandidaten) {
        $modus = Get-ServiceStartModus $k.Naam
        if ($modus -in 'auto', 'delayed-auto') {
            Add-Suggestie -Categorie 'Services' -Titel "$($k.Omschr) ($($k.Naam))" -Impact 'Klein' -Risico $k.Risico `
                -Toelichting "Start nu automatisch. Het script zet hem op 'handmatig': dan start hij alleen nog als Windows hem nodig heeft. De winst is klein. Terug te zetten met de knop Wijzigingen terugdraaien." `
                -Actie $actServiceHandmatig -Data @{ Naam = $k.Naam } -Admin
        }
    }

    # ---------------------------------------------------------- energie en weergave
    Set-Status 'Instellingen bekijken...' 82
    $GUID_ZUINIG = 'a1841308-3541-4fab-bc81-f71556f20b4a'
    $GUID_BAL    = '381b4222-f694-41f0-9685-ff5bb260df2e'
    $GUID_HOOG   = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
    $actiefTekst = (& powercfg.exe /getactivescheme) -join ' '
    $actiefGuid  = if ($actiefTekst -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') { $Matches[1].ToLower() } else { $null }
    $actiefNaam  = if ($actiefTekst -match '\(([^)]+)\)\s*$') { $Matches[1] } else { $actiefGuid }
    $schemas     = (& powercfg.exe /list) -join "`n"
    # Laptop? (PCSystemType 2 = mobiel, of een laptopbehuizing). Alleen dan telt een accu:
    # een desktop met een UPS aan de USB meldt ook een 'batterij'.
    $isLaptopPc = $false
    try { $isLaptopPc = ([int]$cs.PCSystemType -eq 2) } catch { }
    if (-not $isLaptopPc) {
        try { $isLaptopPc = (@(@((Get-CimInstance Win32_SystemEnclosure -ErrorAction Stop).ChassisTypes) | Where-Object { [int]$_ -in 8, 9, 10, 11, 12, 14, 18, 21, 30, 31, 32 }).Count -gt 0) } catch { }
    }
    $accu = $(if ($isLaptopPc) { Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1 } else { $null })
    Write-Log "Energieschema: $actiefNaam"

    if ($actiefGuid -eq $GUID_ZUINIG) {
        Add-Suggestie -Categorie 'Instellingen' -Titel 'Energieschema van Energiebesparing naar Gebalanceerd' -Impact 'Middel' -Risico 'Laag' `
            -Toelichting 'Energiebesparing remt de processor af. Gebalanceerd geeft vol vermogen wanneer het nodig is.' `
            -Actie $actEnergie -Data @{ Nieuw = $GUID_BAL; NieuwNaam = 'Gebalanceerd'; Oud = $actiefGuid; OudNaam = $actiefNaam }
    } elseif (-not $isLaptopPc -and $actiefGuid -eq $GUID_BAL -and $schemas -match $GUID_HOOG) {
        Add-Suggestie -Categorie 'Instellingen' -Titel 'Energieschema Hoge prestaties' -Impact 'Klein' -Risico 'Laag' `
            -Toelichting 'Iets snellere reactie, iets hoger stroomverbruik. Alleen zinvol op een pc zonder accu.' `
            -Actie $actEnergie -Data @{ Nieuw = $GUID_HOOG; NieuwNaam = 'Hoge prestaties'; Oud = $actiefGuid; OudNaam = $actiefNaam }
    }
    if ($accu -and $build -ge 22000) {
        Add-Suggestie -Categorie 'Instellingen' -Titel 'Energiestand op "Beste prestaties" zetten' -Impact 'Klein' `
            -Toelichting 'Instellingen > Systeem > Energie en batterij > Energiestand. Kies voor netstroom "Beste prestaties". Het script kan dit niet betrouwbaar zelf instellen.' `
            -Openen $openInstelling -Data @{ Uri = 'ms-settings:powersleep' } -OpenenTekst 'Instellingen openen'
    }

    $zwak = ($ramGB -le 8) -or ($kernen -le 4)
    $persKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    $transp = (Get-ItemProperty -LiteralPath $persKey -Name EnableTransparency -ErrorAction SilentlyContinue).EnableTransparency
    if ($zwak -and $transp -eq 1) {
        Add-Suggestie -Categorie 'Instellingen' -Titel 'Doorzichtige effecten uitzetten' -Impact 'Klein' -Risico 'Geen' `
            -Toelichting 'Bespaart wat grafisch werk op een lichtere pc. Terug te zetten met de knop Wijzigingen terugdraaien.' `
            -Actie $actTransparantie -Data @{ Key = $persKey }
    }
    if ($zwak) {
        Add-Suggestie -Categorie 'Instellingen' -Titel 'Animaties en visuele effecten beperken' -Impact 'Klein' -Risico 'Geen' `
            -Toelichting 'Opent het venster Prestatieopties, waar je zelf kiest. Minder animaties maakt vensters vlotter op een lichtere pc.' `
            -Actie $actVisueleEffecten
    }

    # ---------------------------------------------------------- hardware: upgrade-advies met kosten en baten
    Set-Status 'Hardware bekijken...' 88
    $merkModel = ('{0} {1}' -f ([string]$cs.Manufacturer).Trim(), ([string]$cs.Model).Trim()).Trim()
    $advies = @()   # voor de conclusie: @{ Naam; Impact; Verdict; Score }
    $rangImpact = @{ 'Hoog' = 3; 'Middel' = 2; 'Klein' = 1; 'Geen' = 0 }
    $prijsNoot = 'Prijzen zijn een indicatie (december 2026) en schommelen sterk; kijk de actuele prijs na, bijvoorbeeld in de Tweakers Pricewatch.'

    # --- Moederbord en BIOS
    try {
        $bord = Get-CimInstance Win32_BaseBoard -ErrorAction Stop | Select-Object -First 1
        $bios = Get-CimInstance Win32_BIOS -ErrorAction SilentlyContinue | Select-Object -First 1
        $bordNaam = ('{0} {1}' -f ([string]$bord.Manufacturer).Trim(), ([string]$bord.Product).Trim()).Trim()
        $biosDatum = $(if ($bios -and $bios.ReleaseDate) { [datetime]$bios.ReleaseDate } else { $null })
        $biosTekst = $(if ($bios) { "BIOS-versie $(([string]$bios.SMBIOSBIOSVersion).Trim())" + $(if ($biosDatum) { " van {0:dd-MM-yyyy}" -f $biosDatum } else { '' }) + '.' } else { 'De BIOS-versie kon BitFit niet lezen.' })
        $biosOud = ($biosDatum -and $biosDatum -lt (Get-Date).AddYears(-3))
        $maxGB = $null
        try { $arr = Get-CimInstance Win32_PhysicalMemoryArray -ErrorAction Stop | Select-Object -First 1; $kb = [double]$(if ($arr.MaxCapacityEx) { $arr.MaxCapacityEx } else { $arr.MaxCapacity }); if ($kb -gt 0) { $maxGB = [Math]::Round($kb / 1MB) } } catch { }
        $bordUitleg = $(if ($isLaptopPc) {
            "In een laptop is het moederbord niet te vervangen; het bepaalt welk geheugen, welke SSD en welke aansluitingen er kunnen."
        } else {
            "Het moederbord bepaalt wat je kunt uitbreiden: hoeveel geheugen, welke SSD-aansluitingen (NVMe en welke generatie) en welke processors passen. Alleen het moederbord vervangen loont bijna nooit: meestal moeten processor en geheugen dan ook nieuw, en dan is een nieuwe pc vaak voordeliger."
        })
        $maxTekst = $(if ($maxGB) { " Volgens Windows kan het moederbord maximaal $maxGB GB geheugen aan (die waarde is niet altijd juist; kijk ook bij de fabrikant)." } else { '' })
        Set-Status 'Zoeken naar een nieuwere BIOS...' 89
        $fw = Get-FirmwareUpdates
        $kortMerk = Get-KortMerk ([string]$cs.Manufacturer)
        $site = $(switch ($kortMerk) { 'ASUS' { 'asus.com' } 'MSI' { 'msi.com' } 'HP' { 'support.hp.com' } 'Lenovo' { 'pcsupport.lenovo.com' } 'Dell' { 'dell.com' } 'Acer' { 'acer.com' } 'Gigabyte' { 'gigabyte.com' } 'ASRock' { 'asrock.com' } 'Microsoft Surface' { 'microsoft.com' } default { '' } })
        $model = $(if ($isLaptopPc) { ([string]$cs.Model).Trim() -replace '_.*$', '' } else { ([string]$bord.Product).Trim() })
        $biosZoek = 'https://www.google.com/search?q=' + [uri]::EscapeDataString(("$kortMerk $model BIOS download" + $(if ($site) { " site:$site" } else { '' })))
        if (@($fw.Titels).Count) {
            $fwTekst = "Windows Update heeft een nieuwere BIOS/firmware voor deze pc:`r`n  " + (@($fw.Titels) -join "`r`n  ") + "`r`nInstalleer die zelf via Windows Update > Geavanceerde opties > Optionele updates, met de lader aangesloten. BitFit installeert geen BIOS: valt de stroom uit tijdens een BIOS-update, dan start de pc soms niet meer op."
            $fwVerdict = 'BIOS bijwerken'; $fwOpen = @{ Uri = 'ms-settings:windowsupdate-optionalupdates' }; $fwKnop = 'Optionele updates'
        } elseif ($fw.Bezig) {
            $fwTekst = "Software bijwerken vraagt Windows Update nu wat er is. Biedt Windows een nieuwere BIOS aan, dan staat die daar (bij 'Niet automatisch: zelf doen')." + $(if ($biosOud) { ' Deze BIOS is ouder dan drie jaar; kijk ook op de website van de fabrikant.' } else { '' })
            $fwVerdict = $(if ($isLaptopPc) { 'Niet te vervangen' } else { 'Niet zinvol' }); $fwOpen = @{ Uri = $biosZoek }; $fwKnop = 'BIOS opzoeken'
        } elseif ($fw.Ok) {
            $fwTekst = "Windows Update biedt geen nieuwere BIOS aan. $kortMerk zet BIOS-updates meestal ook in Windows Update, maar niet altijd" + $(if ($biosOud) { '; omdat deze BIOS ouder is dan drie jaar, is het de moeite waard om op de website van de fabrikant te kijken.' } else { '. Wil je het zeker weten, kijk dan op de website van de fabrikant.' })
            $fwVerdict = $(if ($isLaptopPc) { 'Niet te vervangen' } else { 'Niet zinvol' }); $fwOpen = @{ Uri = $biosZoek }; $fwKnop = 'BIOS opzoeken'
        } else {
            $fwTekst = 'Windows Update kon BitFit nu niet vragen of er een nieuwere BIOS is. Kijk op de website van de fabrikant.'
            $fwVerdict = $(if ($isLaptopPc) { 'Niet te vervangen' } else { 'Niet zinvol' }); $fwOpen = @{ Uri = $biosZoek }; $fwKnop = 'BIOS opzoeken'
        }
        Write-Log ("BIOS: {0}; nieuwere via Windows Update: {1}" -f $biosTekst, $(if (@($fw.Titels).Count) { @($fw.Titels) -join '; ' } elseif ($fw.Bezig) { 'zie Software bijwerken' } elseif ($fw.Ok) { 'geen' } else { 'zoeken mislukt' }))
        # Een moederbord of BIOS maakt de pc niet sneller: snelheidswinst altijd 'Geen'
        Add-Suggestie -Categorie 'Hardware' -Titel ("Moederbord: {0}" -f $(if ($bordNaam) { $bordNaam } else { $merkModel })) -Impact 'Geen' -Kosten '' `
            -Verdict $fwVerdict -Volgorde 10 -TitelRood:(@($fw.Titels).Count -gt 0) `
            -Toelichting ("{0}`r`n`r`n{1}`r`n{2}" -f $bordUitleg, $biosTekst, $fwTekst) `
            -Openen $openInstelling -Data $fwOpen -OpenenTekst $fwKnop
    } catch { }

    # --- 1. Geheugen
    $sloten = [int](Get-CimInstance Win32_PhysicalMemoryArray -ErrorAction SilentlyContinue | Measure-Object -Property MemoryDevices -Sum).Sum
    $commitGB = $null
    try {
        $pm = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory -ErrorAction Stop
        $commitGB = [Math]::Round([double]$pm.CommittedBytes / 1GB, 1)
    } catch { }
    $ga = Get-GeheugenAdvies $modules $isLaptopPc $ramGB
    Write-Log ("Geheugen: {0}" -f ($ga.Tekst -replace "`r`n", ' '))
    $kanGeheugen = $ga.Tekst + $(if ($ga.Kan -ne $false) { "`r`nControleer het voor je koopt bij de fabrikant ($(Get-KortMerk ([string]$cs.Manufacturer)) $((([string]$cs.Model).Trim()) -replace '_.*$', '')) of met de geheugenadviseur van Crucial." } else { '' })
    $druk = $(if ($commitGB) { "Vastgelegd geheugen (wat programma's nu samen nodig hebben): $commitGB GB van $ramGB GB." } else { '' })
    if ($ramGB -lt 7.5) {
        $gImpact = 'Hoog'; $gVerdict = 'Goed, als uitbreiden kan'
        $gWaarom = "Minder dan 8 GB is krap voor Windows 11 met een browser."
    } elseif ($ramGB -lt 16 -and ($ramGebruiktPct -ge 80 -or ($commitGB -and $commitGB -ge $ramGB))) {
        $gImpact = 'Middel'; $gVerdict = 'Redelijk, als uitbreiden kan'
        $gWaarom = "Tijdens de meting was $ramGebruiktPct% van het geheugen in gebruik. Windows schrijft dan gegevens naar de schijf en alles wordt trager."
    } elseif ($ramGB -lt 16) {
        $gImpact = 'Klein'; $gVerdict = 'Matig'
        $gWaarom = "Tijdens de meting was $ramGebruiktPct% in gebruik. Komt dat bij normaal werk vaak boven de 80% (Taakbeheer > Prestaties > Geheugen), dan helpt meer geheugen wel."
    } else {
        $gImpact = 'Geen'; $gVerdict = 'Niet zinvol'
        $gWaarom = "$ramGB GB is ruim voldoende voor normaal gebruik."
    }
    $gKosten = 'prijs wisselt sterk'
    if ($ga.Kan -eq $false) {
        # Vastgesoldeerd: geen upgrade mogelijk, dus ook geen snelheidswinst te halen
        $gImpact = 'Geen'; $gVerdict = 'Niet uit te breiden'; $gKosten = ''
        $gWaarom = "$gWaarom Uitbreiden kan bij deze pc niet."
    } elseif ($ga.Kan -and $ga.Totaal) {
        $gVerdict = $gVerdict -replace ', als uitbreiden kan', ''
    }
    $gVideo = $(if ($isLaptopPc) { "$(Get-KortMerk ([string]$cs.Manufacturer)) $((([string]$cs.Model).Trim()) -replace '_.*$', '') RAM upgrade" } else { "how to install $($ga.Type) RAM desktop" })
    if ($ga.Kan -eq $null -and $isLaptopPc) { $gImpact = 'Geen'; $gVerdict = 'Eerst nagaan'; $gKosten = '' }
    $gTitel = $(if ($ga.Totaal) { "Meer geheugen (nu {0} GB, kan naar {1} GB)" -f $ramGB, $ga.Totaal } else { "Meer geheugen (nu {0} GB)" -f $ramGB })
    $gKosten2 = $(if ($gKosten) { "`r`n`r`nKosten: geheugen (DDR4 en DDR5) is sinds 2025 fors duurder geworden. Reken voor 8 tot 16 GB op enkele tientallen tot ruim honderd euro, plus eventueel montage. $prijsNoot" } else { '' })
    $gToel = "{0} {1}`r`n`r`nWat je merkt: meer tabbladen en programma's tegelijk open zonder dat de pc gaat haperen. Een enkel programma wordt er niet sneller van.`r`n`r`n{2}{3}" -f $gWaarom, $druk, $kanGeheugen, $gKosten2
    if ($ga.Kan -ne $false -and $gImpact -ne 'Geen') {
        Add-Suggestie -Categorie 'Hardware' -Titel $gTitel -Impact $gImpact -Kosten $gKosten -Verdict $gVerdict -Volgorde 40 `
            -Toelichting ($gToel + "`r`n`r`nDe knop Uitlegvideo zoekt op YouTube hoe je het geheugen bij deze pc vervangt.") `
            -Openen $openInstelling -Data @{ Uri = (Get-YoutubeLink $gVideo) } -OpenenTekst 'Uitlegvideo (YouTube)'
    } else {
        Add-Suggestie -Categorie 'Hardware' -Titel $gTitel -Impact $gImpact -Kosten $gKosten -Verdict $gVerdict -Volgorde 40 `
            -Toelichting $gToel -Openen $openTaakbeheer -OpenenTekst 'Taakbeheer openen'
    }
    $advies += @{ Naam = 'Meer geheugen'; Impact = $gImpact; Verdict = $gVerdict; Koop = $(if ($ga.Totaal) { "$($ga.Koop) (dan $($ga.Totaal) GB)" } else { '' }) }

    # --- 2. SSD en schijfsnelheid (als functie: na het meten worden deze regels opnieuw opgebouwd)
    $script:hwOpslag = @{
        SysDisk = $sysDisk; Soort = $soort; SysVrijPct = $sysVrijPct; Laptop = $isLaptopPc; PrijsNoot = $prijsNoot
        Video = $(if ($isLaptopPc) { "$(Get-KortMerk ([string]$cs.Manufacturer)) $((([string]$cs.Model).Trim()) -replace '_.*$', '') SSD upgrade" } else { 'how to install NVMe SSD desktop and clone Windows' })
    }
    $advies += @(Add-OpslagRegels $script:hwOpslag)

    # --- Schijfgezondheid (SMART-gegevens die de schijf zelf bijhoudt)
    Set-Status 'Schijfgezondheid lezen...' 90
    $schijfRegels = @(); $slecht = @(); $letop = @()
    try {
        foreach ($pd in @(Get-PhysicalDisk -ErrorAction Stop)) {
            $rc = $null
            try { $rc = $pd | Get-StorageReliabilityCounter -ErrorAction Stop } catch { }
            $naamPd = ([string]$pd.FriendlyName).Trim()
            $letters = @()
            try { $letters = @(Get-Partition -DiskNumber ([int]$pd.DeviceId) -ErrorAction Stop | Where-Object { $_.DriveLetter -and [string]$_.DriveLetter -match '[A-Z]' } | ForEach-Object { "$($_.DriveLetter):" } | Sort-Object) } catch { }
            $soortPd = $(if ([string]$pd.BusType -eq 'NVMe') { 'NVMe-SSD' } elseif ([string]$pd.MediaType -eq 'SSD') { 'SSD' } elseif ([string]$pd.MediaType -eq 'HDD') { 'HDD' } elseif ([string]$pd.BusType -eq 'USB') { 'USB' } else { '' })
            $waar = $(if ($letters.Count) { $letters -join ' ' } else { 'geen letter' })
            $label = "$waar $naamPd" + $(if ($soortPd) { " ($soortPd)" } else { '' })
            $delen = @("status $($pd.HealthStatus)")
            $slijt = $null; $fouten = $null
            if ($rc) {
                if ($null -ne $rc.Wear -and $soortPd -ne 'HDD') { $slijt = [int]$rc.Wear; $delen += "slijtage $slijt%" }
                if ($rc.Temperature) { $delen += "temperatuur $($rc.Temperature) °C" }
                if ($rc.PowerOnHours) { $delen += "$($rc.PowerOnHours) uur aan geweest" }
                $fouten = [int64]$rc.ReadErrorsUncorrected + [int64]$rc.WriteErrorsUncorrected
                $delen += "$fouten onherstelbare lees-/schrijffouten"
            } else {
                $delen += 'details niet beschikbaar'
            }
            $kort = $(if ($letters.Count) { "$($letters -join ' ') $naamPd" } else { $naamPd })
            if ([string]$pd.HealthStatus -ne 'Healthy' -or $fouten -gt 0 -or $slijt -ge 90) {
                $slecht += $kort
                $schijfRegels += ("{0} {1}: {2}   << PROBLEEM" -f [char]0x26A0, $label, ($delen -join ', '))
            } else {
                if ($slijt -ge 70) { $letop += $kort }
                $schijfRegels += "- ${label}: $($delen -join ', ')"
            }
        }
    } catch {
        $schijfRegels += "- Kon de schijfgegevens niet lezen: $($_.Exception.Message)"
    }
    if ($slecht.Count) {
        $hImpact = 'Hoog'; $hVerdict = 'Back-up maken en vervangen'; $hKosten = 'ca. € 65-200 (1 TB)'
        $hTitel = "    ↳ Schijf met problemen: $($slecht -join ', ')"
        $hTekst = ("{0} {1} meldt problemen of is bijna versleten (rood hieronder). Zet wat erop staat meteen veilig, bijvoorbeeld op de NAS, en vervang de schijf. Een falende schijf maakt alles traag en je kunt gegevens kwijtraken.`r`n`r`nOnherstelbare lees-/schrijffouten betekenen dat de schijf stukken niet meer kon lezen of schrijven. Dat wordt meestal erger, niet beter." -f [char]0x26A0, ($slecht -join ' en '))
        $advies += @{ Naam = 'Schijf vervangen'; Impact = 'Hoog'; Verdict = $hVerdict }
    } elseif ($letop.Count) {
        $hImpact = 'Klein'; $hVerdict = 'In de gaten houden'; $hKosten = ''
        $hTitel = "    ↳ Schijfgezondheid: flink gebruikt ($($letop -join ', '))"
        $hTekst = 'De schijf is voor meer dan 70% versleten volgens zijn eigen tellers. Nu nog geen probleem; houd een recente back-up bij.'
    } else {
        $hImpact = 'Geen'; $hVerdict = 'In orde'; $hKosten = ''
        $hTitel = '    ↳ Schijfgezondheid: in orde'
        $hTekst = 'De schijf meldt geen problemen. Vervangen levert geen snelheid op.'
    }
    Add-Suggestie -Categorie 'Hardware' -Titel $hTitel -Impact $hImpact -Kosten $hKosten -Verdict $hVerdict -Volgorde 51 -TitelRood:($slecht.Count -gt 0) `
        -Toelichting ("{0}`r`n`r`nWat de schijf zelf bijhoudt (SMART):`r`n{1}`r`n`r`nSlijtage is bij een SSD het deel van de verwachte levensduur dat op is; niet elke schijf geeft dit door. De gemeten snelheid staat bij Meer opslag." -f $hTekst, ($schijfRegels -join "`r`n"))

    # --- Per onderdeel één subregel: processor (afremmen, overklokken), geheugen (snelheid, kanalen), videokaart (driver, overklokken)
    $rang = @{ 'Hoog' = 3; 'Middel' = 2; 'Klein' = 1; 'Geen' = 0 }
    # Processor
    try {
        $af = Get-Afremmen
        $oc = Get-OverklokCpu ([string]$cpu.Name) $isLaptopPc $(if ($bord) { [string]$bord.Product } else { '' })
        $delen = @(); $tekst = @(); $imp = 'Geen'; $rood = $false
        if ($af.Ok -and $af.Dagen -ge 3) {
            $imp = $(if ($af.Dagen -ge 7) { 'Middel' } else { 'Klein' }); $rood = $true
            $delen += "afgeremd op $($af.Dagen) dagen"
            $tekst += ("Afremmen: Windows meldde de afgelopen 30 dagen {0} keer, op {1} verschillende dagen, dat de firmware de processor langzamer liet lopen (laatste keer {2:dd-MM-yyyy HH:mm}). Dat gebeurt als de processor te warm wordt of te weinig stroom krijgt; je merkt het doordat de pc na een paar minuten zwaar werk ineens trager wordt.`r`nOorzaken, van gratis naar duurder:`r`n- {3}`r`n- Ventilatoren en roosters vol stof: schoonblazen met perslucht (pc uit).`r`n- De pc staat op een zachte ondergrond of tegen een muur.`r`n- Een BIOS-update (zie de regel Moederbord).`r`n- Oude koelpasta: laten vervangen bij een pc ouder dan vijf jaar." -f $af.Aantal, $af.Dagen, $af.Laatst, $(if ($isLaptopPc) { 'Een lader met te weinig vermogen (gebruik de originele lader), of werken op de accu met de energiestand op zuinig.' } else { 'De energiestand van Windows op zuinig (zie Windows versnellen).' }))
            $advies += @{ Naam = 'Afremmen verhelpen (stof, lader, ventilatie)'; Impact = $imp; Verdict = 'Gratis of goedkoop'; Gratis = $true }
        } elseif ($af.Ok) {
            $delen += 'niet afgeremd'
            $tekst += "Afremmen: de afgelopen 30 dagen $($af.Aantal) keer, op $($af.Dagen) dag(en). Windows houdt bij wanneer de firmware de processor afremt door hitte of een zwakke lader; een enkele keer is normaal (bijvoorbeeld op de accu)."
        }
        $delen += "overklokken: $($oc.Kort)"
        $tekst += "Overklokken: $($oc.Tekst)"
        Add-Suggestie -Categorie 'Hardware' -Titel ("    ↳ Processor: {0}" -f ($delen -join ' · ')) -Impact $imp -Kosten $(if ($rood) { 'gratis of goedkoop' } else { '' }) `
            -Verdict $(if ($rood) { 'Oorzaak wegnemen' } elseif ($oc.Winst) { 'Kan, met risico' } else { 'In orde' }) -Volgorde 21 -TitelRood:$rood `
            -Toelichting ($tekst -join "`r`n`r`n")
        Write-Log ("Processor: afremmen {0} keer op {1} dag(en); overklokken: {2}" -f $af.Aantal, $af.Dagen, $oc.Kort)
    } catch { Write-Log "Processor-subregel: $($_.Exception.Message)" }

    # Geheugen
    try {
        $rem = Get-GeheugenRemmen $modules $isLaptopPc $ga.Type
        $delen = @(); $tekst = @(); $imp = 'Geen'; $rood = $false; $video = ''; $nietIdeaal = $false
        if ($rem.Snel) {
            $sn = $rem.Snel
            if ($sn.Traag -and -not $isLaptopPc) {
                $imp = 'Middel'; $rood = $true
                $delen += "$($sn.Nu) van $($sn.Nominaal) MHz"
                $tekst += ("Snelheid: volgens {0} kan het geheugen {1} MHz aan, maar het draait op {2} MHz. Bij losse pc's staat de snelle stand (XMP bij Intel, EXPO of DOCP bij AMD) vaak uit; het geheugen loopt dan op een veilige, langzame standaard. Aanzetten is gratis en maakt spellen, foto's en de ingebouwde videochip merkbaar sneller.`r`nZo doe je het: herstart, druk tijdens het opstarten op Delete of F2 voor de BIOS, zoek XMP, EXPO, DOCP of 'Memory profile', kies Profiel 1, sla op (meestal F10). Start de pc daarna niet goed op, dan zet de BIOS het vanzelf terug." -f $sn.Bron, $sn.Nominaal, $sn.Nu)
                $video = "enable XMP EXPO BIOS $(([string]$bord.Manufacturer).Trim())"
                $advies += @{ Naam = 'Geheugen op volle snelheid (XMP/EXPO, gratis)'; Impact = 'Middel'; Verdict = 'Gratis'; Gratis = $true }
            } else {
                $delen += "$($sn.Nu) MHz"
                $tekst += $(if ($sn.Traag) { "Snelheid: $($sn.Nu) MHz; volgens $($sn.Bron) kan het $($sn.Nominaal) MHz. Bij laptops bepaalt de fabrikant de snelheid; dat is niet aan te passen." } else { "Snelheid: het geheugen draait op de snelheid die op de repen staat ($($sn.Nu) MHz)." })
            }
        }
        if ($rem.Kanaal) {
            $k = $rem.Kanaal
            if (($k.Stand -eq 'enkel' -or $k.Stand -eq 'verkeerd') -and -not ($isLaptopPc -and $ga.Kan -ne $true)) {
                $losseGpu = @(@($vw.Apparaten.Gpu) | Where-Object { [string]$_ -match 'NVIDIA|GeForce|Radeon RX|Radeon Pro|Arc A|Arc B' }).Count
                $kImp = $(if (-not $losseGpu) { 'Middel' } else { 'Klein' })
                if ($rang[$kImp] -gt $rang[$imp]) { $imp = $kImp }
                $rood = $true
                $delen += 'single channel'
                $oplos = $(if ($k.Stand -eq 'verkeerd') { 'Oplossing (gratis): zet de repen in de sloten die de handleiding van het moederbord voor twee repen aangeeft (meestal A2 en B2, het tweede en vierde slot vanaf de processor).' }
                    elseif ($ga.Vrij -eq 0) { 'Er is geen vrij slot. Vervang je het geheugen, kies dan twee repen in plaats van één.' }
                    else { "Oplossing: zet een tweede, gelijke reep in het vrije slot ($($ga.Naam)). Dat geeft meer geheugen én dual channel." })
                $tekst += "Kanalen: $($k.Uitleg) Het geheugen is dan half zo snel bereikbaar als met twee repen in dual channel; vooral merkbaar met een ingebouwde videochip en bij zware programma's.`r`n$oplos"
                $advies += @{ Naam = $(if ($k.Stand -eq 'verkeerd') { 'Geheugen in dual channel zetten (gratis)' } else { 'Tweede geheugenreep voor dual channel' }); Impact = $kImp; Verdict = $(if ($k.Stand -eq 'verkeerd') { 'Gratis' } else { 'Goed' }); Gratis = ($k.Stand -eq 'verkeerd') }
            } else {
                $delen += $(switch ($k.Stand) { 'dual' { 'dual channel' } 'onbekend' { 'kanalen onbekend' } default { 'single channel' } })
                if ($k.Stand -ne 'dual') { $nietIdeaal = $true }
                $tekst += "Kanalen: $($k.Uitleg)" + $(if ($k.Stand -ne 'dual' -and $isLaptopPc) { ' Bij deze laptop is dat niet te veranderen.' } else { '' })
            }
        }
        if ($ga.Type -like 'LPDDR*') { $delen += 'vastgesoldeerd'; $tekst += "Het geheugen ($($ga.Type)) zit vastgesoldeerd en werkt altijd op de snelheid en in de kanalen die de fabrikant heeft gekozen." }
        if ($delen.Count) {
            $titel = '    ↳ Geheugen: ' + ($delen -join ' · ') + $(if (-not $rood -and -not $nietIdeaal) { ' (in orde)' } else { '' })
            if ($video) {
                Add-Suggestie -Categorie 'Hardware' -Titel $titel -Impact $imp -Kosten 'gratis' -Verdict 'XMP/EXPO aanzetten' -Volgorde 41 -TitelRood `
                    -Toelichting (($tekst -join "`r`n`r`n") + "`r`n`r`nBitFit verandert zelf niets aan de BIOS.") -Openen $openInstelling -Data @{ Uri = (Get-YoutubeLink $video) } -OpenenTekst 'Uitlegvideo (YouTube)'
            } else {
                Add-Suggestie -Categorie 'Hardware' -Titel $titel -Impact $imp -Kosten '' -Verdict $(if ($rood) { 'Aanpassen' } elseif ($nietIdeaal) { 'Niet te veranderen' } else { 'In orde' }) -Volgorde 41 -TitelRood:$rood -Toelichting ($tekst -join "`r`n`r`n")
            }
        }
        Write-Log ("Geheugen-subregel: {0}" -f ($delen -join ', '))
    } catch { Write-Log "Geheugen-subregel: $($_.Exception.Message)" }

    # Videokaart
    try {
        $gi = Get-GpuInfo $isLaptopPc
        if ($gi) {
            $imp = 'Geen'; $rood = $false
            if ($gi.DriverOud) { $imp = 'Klein'; $rood = $gi.DriverMaanden -ge 12 }
            Add-Suggestie -Categorie 'Hardware' -Titel ("    ↳ Videokaart: {0}" -f $gi.Kort) -Impact $imp -Kosten $(if ($gi.DriverOud) { 'gratis' } else { '' }) `
                -Verdict $(if ($gi.DriverOud) { 'Driver bijwerken' } elseif ($gi.Winst) { 'Kan, met risico' } else { 'In orde' }) -Volgorde 31 -TitelRood:$rood -Toelichting $gi.Tekst `
                -Openen $(if ($gi.Url) { $openInstelling } else { $null }) -Data $(if ($gi.Url) { @{ Uri = $gi.Url } } else { $null }) -OpenenTekst $gi.UrlTekst
            if ($gi.DriverOud) { $advies += @{ Naam = 'Videodriver bijwerken (gratis)'; Impact = 'Klein'; Verdict = 'Gratis'; Gratis = $true } }
            Write-Log ("Videokaart-subregel: {0}" -f $gi.Kort)
        }
    } catch { Write-Log "Videokaart-subregel: $($_.Exception.Message)" }

    # --- 3. Accu (alleen bij een laptop)
    if ($accu) {
        $ontwerp = $null; $vol = $null; $cycli = $null
        $rap = $vw.Accu
        if ($rap -and $rap.Ontwerp -gt 0 -and $rap.Vol -gt 0) {
            # Uit het accurapport van Windows
            $ontwerp = [double]$rap.Ontwerp; $vol = [double]$rap.Vol
            if ($rap.Cycli -gt 0) { $cycli = [int]$rap.Cycli }
        } else {
            try {
                $ontwerp = [double](@(Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData -ErrorAction Stop)[0].DesignedCapacity)
                $vol = [double](@(Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity -ErrorAction Stop)[0].FullChargedCapacity)
            } catch { }
            try { $cycli = [int](@(Get-CimInstance -Namespace root\wmi -ClassName BatteryCycleCount -ErrorAction Stop)[0].CycleCount) } catch { }
        }
        $pctOver = $(if ($ontwerp -gt 0 -and $null -ne $vol) { [Math]::Round($vol / $ontwerp * 100) } else { $null })
        $leeg = ($accu.EstimatedChargeRemaining -le 5 -and $accu.BatteryStatus -eq 2)
        $staat = $(if ($null -ne $pctOver) { "De accu kan nog $pctOver% van de oorspronkelijke lading vasthouden." } else { 'Hoeveel de accu nog kan vasthouden, kon BitFit niet lezen.' })
        if ($leeg) { $staat = 'Wat Windows over de capaciteit meldt, is bij een accu die niet laadt niet betrouwbaar.' }
        if ($cycli -gt 0) { $staat += " Laadcycli tot nu toe: $cycli." }
        # Extra gegevens uit het accurapport
        $rapTekst = ''
        if ($rap) {
            $regels = @()
            if ($rap.Id) { $regels += "Typenummer: $($rap.Id)" + $(if ($rap.Fabrikant) { " ($($rap.Fabrikant))" } else { '' }) + $(if ($rap.Chemie) { ", $($rap.Chemie)" } else { '' }) }
            if ($rap.Ontwerp -gt 0 -and $rap.Vol -gt 0) { $regels += ("Capaciteit: nu {0:N0} mWh van oorspronkelijk {1:N0} mWh ({2}%)" -f $rap.Vol, $rap.Ontwerp, [Math]::Round($rap.Vol / $rap.Ontwerp * 100)) }
            if ($rap.Oud -and $null -ne $pctOver) {
                $verschil = $rap.Oud.Pct - $pctOver
                $regels += $(if ($verschil -ge 3) { "Verloop: op $($rap.Oud.Datum) nog $($rap.Oud.Pct)%, nu $pctOver% (in die tijd $verschil procentpunt gezakt)" } else { "Verloop: op $($rap.Oud.Datum) $($rap.Oud.Pct)%, nu $pctOver%: nauwelijks veranderd" })
            }
            if ($rap.Aantal -gt 1) { $regels += "Deze laptop heeft $($rap.Aantal) accu's; BitFit toont de eerste." }
            try { if ($rap.Datum) { $regels += ("Rapport van {0:dd-MM-yyyy}; BitFit maakt het eens per week opnieuw." -f [datetime]::Parse([string]$rap.Datum, [Globalization.CultureInfo]::InvariantCulture)) } } catch { }
            if ($regels.Count) { $rapTekst = "`r`n`r`nUit het accurapport van Windows:`r`n- " + ($regels -join "`r`n- ") }
        }
        if ($leeg) {
            $aImpact = 'Klein'; $aVerdict = 'Goed'
            $aTekst = "De accu staat op $($accu.EstimatedChargeRemaining)% terwijl de laptop aan de lader hangt: hij laadt niet en lijkt defect. $staat`r`n`r`nSnelheid: sommige laptops remmen de processor af als de accu niet kan bijspringen bij piekbelasting. Of dat bij deze laptop gebeurt, kan BitFit niet meten; reken op weinig tot matig verschil.`r`n`r`nDe grootste winst zit ergens anders: zonder werkende accu gaat de laptop direct uit als de stekker eruit gaat, ook midden in een update. Firmware- en BIOS-updates hebben bovendien een werkende accu nodig."
        } elseif ($null -ne $pctOver -and $pctOver -lt 60) {
            $aImpact = 'Klein'; $aVerdict = 'Goed als je vaak zonder stekker werkt'
            $aTekst = "$staat Hij gaat dus merkbaar korter mee. Voor de snelheid maakt een nieuwe accu meestal weinig uit; voor de gebruiksduur zonder stekker veel."
        } else {
            $aImpact = 'Geen'; $aVerdict = 'Niet nodig'
            $aTekst = "$staat Een nieuwe accu maakt de laptop niet sneller."
        }
        $aTitel = $(if ($null -ne $pctOver -and -not $leeg) { "Nieuwe accu (nog $pctOver% capaciteit)" } elseif ($leeg) { 'Nieuwe accu (laadt niet)' } else { 'Nieuwe accu' })
        Add-Suggestie -Categorie 'Hardware' -Titel $aTitel -Impact $aImpact -Kosten 'ca. € 35-150' -Verdict $aVerdict -Volgorde 60 `
            -Toelichting ("{0}{2}`r`n`r`nMet de knop Accurapport openen zie je het volledige rapport van Windows (capaciteit, laadcycli, gebruik van de laatste twee weken).`r`n`r`nKosten: een losse vervangaccu kost ongeveer € 35 tot € 100. Met montage via de fabrikant of een reparateur kom je eerder uit op € 100 tot € 150. Koop een accu met precies hetzelfde typenummer{3}. {1}" -f $aTekst, $prijsNoot, $rapTekst, $(if ($rap -and $rap.Id) { " ($($rap.Id))" } else { ' (staat op de accu zelf)' })) `
            -Openen $openAccurapport -OpenenTekst 'Accurapport openen'
        $advies += @{ Naam = 'Nieuwe accu'; Impact = $aImpact; Verdict = $aVerdict; Accu = $true; Leeg = $leeg }
    }

    # --- 4. Processor
    if ($kernen -le 2) {
        Add-Suggestie -Categorie 'Hardware' -Titel 'De processor is de beperkende factor' -Impact 'Middel' -Kosten 'andere pc' -Verdict 'Alleen bij vervanging' -Volgorde 20 `
            -Toelichting "$($cpu.Name.Trim()) met $kernen logische kernen. In een laptop is de processor niet te vervangen; dan is een andere pc de enige echte oplossing."
    } else {
        Add-Suggestie -Categorie 'Hardware' -Titel ("Processor: {0}" -f ([string]$cpu.Name).Trim()) -Impact 'Geen' -Kosten '' -Verdict $(if ($isLaptopPc) { 'Niet te vervangen' } else { 'Niet zinvol' }) -Volgorde 20 `
            -Toelichting ("{0} met {1} logische kernen. Daarmee is de processor voor normaal gebruik niet wat de pc traag maakt.`r`n`r`n{2}" -f ([string]$cpu.Name).Trim(), $kernen, $(if ($isLaptopPc) { 'In een laptop is de processor niet te vervangen.' } else { 'In een desktop kan een andere processor alleen als hij in hetzelfde moederbord past (zelfde voet en BIOS-ondersteuning). Dat loont zelden: geheugen of een SSD geeft voor minder geld meer winst.' }))
    }

    # --- Wifi
    $isLaptop = $isLaptopPc
    $app = $vw.Apparaten
    if (-not $app) { $app = [pscustomobject]@{ Wlan = ''; WlanNu = ''; Eth = @(); Usb = @(); Bt = @(); Gpu = @() } }
    try {
        $drv = [string]$app.Wlan
        $int = [string]$app.WlanNu
        $soortWifi = @{ 'be' = 7; 'ax' = 6; 'ac' = 5; 'n' = 4; 'g' = 3; 'a' = 2; 'b' = 1 }
        $kan = @([regex]::Matches($drv, '802\.11(be|ax|ac|n|g|a|b)\b') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        if ($kan.Count) {
            $beste = ($kan | Sort-Object { $soortWifi[$_] } -Descending)[0]
            $nuM = [regex]::Match($int, '802\.11(be|ax|ac|n|g|a|b)\b')
            $wifiNaam = @{ 'be' = 'wifi 7'; 'ax' = 'wifi 6/6E'; 'ac' = 'wifi 5'; 'n' = 'wifi 4'; 'g' = 'oude wifi (g)'; 'a' = 'oude wifi (a)'; 'b' = 'oude wifi (b)' }
            $nuTekst = $(if ($nuM.Success) { "Nu verbonden via $($wifiNaam[$nuM.Groups[1].Value])." } else { 'Nu niet via wifi verbonden.' })
            if ($soortWifi[$beste] -ge 6) {
                Add-Suggestie -Categorie 'Hardware' -Titel "    ↳ Wifi: $($wifiNaam[$beste]) (in orde)" -Impact 'Geen' -Kosten '' -Verdict 'Niet nodig' -Volgorde 71 `
                    -Toelichting "De wifi-kaart ondersteunt $($wifiNaam[$beste]). $nuTekst Een nieuwere kaart levert alleen iets op met een router die wifi 7 heeft, en dan vooral dicht bij die router."
            } else {
                $wImpact = $(if ($soortWifi[$beste] -le 4) { 'Middel' } else { 'Klein' })
                Add-Suggestie -Categorie 'Hardware' -Titel "    ↳ Wifi: alleen $($wifiNaam[$beste])" -Impact $wImpact -Kosten 'ca. € 40-60' -Verdict 'Alleen als je router wifi 6 heeft' -Volgorde 71 `
                    -Toelichting ("De wifi-kaart kan maximaal {0}. {1}`r`n`r`nEen wifi 6-adapter maakt internet en kopiëren naar de NAS sneller, maar alleen als je router ook wifi 6 heeft. Snel en eenvoudig: een USB-adapter in een USB 3-poort (ongeveer € 40 tot € 60). In een desktop kan ook een insteekkaart{2}.`r`n`r`nWil je het snelst: gebruik een netwerkkabel." -f $wifiNaam[$beste], $nuTekst, $(if ($isLaptop) { '; in een laptop zit de wifi-kaart soms vastgesoldeerd' } else { '' }))
                if ($wImpact -eq 'Middel') { $advies += @{ Naam = 'Snellere wifi'; Impact = $wImpact; Verdict = 'Alleen als je router wifi 6 heeft' } }
            }
        }
    } catch { }

    # --- Netwerkpoort (ethernet)
    try {
        $eth = @($app.Eth | Where-Object { $_ })
        $ethUp = @($eth | Where-Object { $_.Status -eq 'Up' })
        if ($ethUp.Count) {
            $snelst = ($ethUp | Sort-Object Bps -Descending)[0]
            $mbit = [double]$snelst.Bps / 1e6
            if ($mbit -lt 1000) {
                Add-Suggestie -Categorie 'Hardware' -Titel "    ↳ Netwerkkabel loopt maar op $([Math]::Round($mbit)) Mbit/s" -Impact 'Middel' -Kosten 'netwerkkabel' -Verdict 'Eerst de kabel vervangen' -Volgorde 72 `
                    -Toelichting "De netwerkpoort ($($snelst.Naam)) is verbonden op $([Math]::Round($mbit)) Mbit/s. Bijna elke poort kan 1 Gbit/s. Vaak ligt het aan een oude of beschadigde kabel, of aan een oude switch of router. Probeer eerst een andere kabel (Cat 5e of Cat 6) en een andere poort op de router."
                $advies += @{ Naam = 'Netwerkkabel vervangen'; Impact = 'Middel'; Verdict = 'Goed' }
            } else {
                Add-Suggestie -Categorie 'Hardware' -Titel ("    ↳ Netwerkpoort: {0} (in orde)" -f $snelst.Tekst) -Impact 'Geen' -Kosten 'ca. € 30-65' -Verdict 'Alleen bij een netwerk sneller dan 1 Gbit/s' -Volgorde 72 `
                    -Toelichting ("Verbonden op {0} via {1}.`r`n`r`nEen 2,5 Gbit/s-adapter (via USB ongeveer € 30 tot € 65) helpt alleen als je router of switch én je NAS ook 2,5 Gbit/s of meer kunnen. Internet via je provider gaat er meestal niet sneller van." -f $snelst.Tekst, $snelst.Naam)
            }
        } elseif ($eth.Count) {
            Add-Suggestie -Categorie 'Hardware' -Titel '    ↳ Netwerkpoort: niet in gebruik' -Impact 'Geen' -Kosten '' -Verdict '' -Volgorde 72 `
                -Toelichting "Deze pc heeft een netwerkpoort ($($eth[0].Naam)), maar er zit geen kabel in. Een netwerkkabel is bijna altijd sneller en stabieler dan wifi, vooral voor grote bestanden en videobellen."
        }
    } catch { }

    # --- USB-poorten
    try {
        $usbNamen = @($app.Usb | Where-Object { $_ })
        if (-not $usbNamen.Count) { throw 'geen USB-gegevens' }
        $usb4 = @($usbNamen | Where-Object { $_ -match 'USB4|Thunderbolt' })
        $usb3 = @($usbNamen | Where-Object { $_ -match 'eXtensible|xHCI|USB 3' })
        if ($usb4.Count) {
            $uTekst = 'USB4/Thunderbolt'; $uImpact = 'Geen'
        } elseif ($usb3.Count) {
            $uTekst = 'USB 3'; $uImpact = 'Geen'
        } elseif (@($usbNamen | Where-Object { $_ -match 'Enhanced|EHCI|Universal Host|OHCI|UHCI' }).Count) {
            $uTekst = 'alleen USB 2'; $uImpact = $(if ($isLaptop) { 'Klein' } else { 'Middel' })
        } else {
            throw 'soort USB niet te herkennen'
        }
        $uUitleg = $(if ($uImpact -eq 'Geen') {
            "Deze pc heeft $uTekst. Dat is snel genoeg voor externe SSD's, back-upschijven en adapters. Gebruik voor een externe schijf wel een blauwe of als SS gemarkeerde poort; een USB 2-poort haalt maar ongeveer 40 MB/s."
        } elseif ($isLaptop) {
            "BitFit vindt alleen USB 2-aansluitingen. Een externe schijf of back-up gaat daardoor traag (ongeveer 40 MB/s). In een laptop kun je dat niet uitbreiden."
        } else {
            "BitFit vindt alleen USB 2-aansluitingen. Een externe schijf of back-up gaat daardoor traag (ongeveer 40 MB/s). In een desktop kan een USB 3-insteekkaart dat oplossen; die prijs heeft BitFit niet nagekeken."
        })
        Add-Suggestie -Categorie 'Hardware' -Titel "    ↳ USB-poorten: $uTekst" -Impact $uImpact -Kosten $(if ($uImpact -ne 'Geen' -and -not $isLaptop) { 'insteekkaart' } else { '' }) -Verdict $(if ($uImpact -eq 'Geen') { 'Niet nodig' } elseif ($isLaptop) { 'Niet mogelijk' } else { 'Redelijk' }) -Volgorde 73 `
            -Toelichting ("{0}`r`n`r`nGevonden: {1}" -f $uUitleg, (($usbNamen | Where-Object { $_ -match 'Host|Controller|USB4|Thunderbolt|Router' } | Select-Object -Unique) -join '; '))
    } catch { }

    # --- Bluetooth
    try {
        $btRadio = @($app.Bt | Where-Object { $_ })
        if ($btRadio.Count) {
            $lmpNaar = @{ 6 = '4.0'; 7 = '4.1'; 8 = '4.2'; 9 = '5.0'; 10 = '5.1'; 11 = '5.2'; 12 = '5.3'; 13 = '5.4'; 14 = '6.0' }
            $btVersie = $null
            foreach ($r in $btRadio) {
                if ($lmpNaar.ContainsKey([int]$r.Lmp)) { $btVersie = $lmpNaar[[int]$r.Lmp]; break }
            }
            $oudBt = ($btVersie -and [double]$btVersie -lt 5.0)
            Add-Suggestie -Categorie 'Hardware' -Titel ("    ↳ Bluetooth: {0}" -f $(if ($btVersie) { "versie $btVersie" } else { 'aanwezig (versie niet uit te lezen)' })) `
                -Impact 'Geen' -Kosten $(if ($oudBt) { 'ca. € 15-30' } else { '' }) -Verdict $(if ($oudBt) { 'Alleen bij haperende koptelefoon of muis' } else { 'Niet nodig' }) -Volgorde 74 `
                -Toelichting ("Bluetooth-adapter: {0}.`r`n`r`nBluetooth maakt de pc zelf niet sneller. Een nieuwere versie (5.x) geeft wel een stabielere verbinding en vaak beter bereik voor koptelefoons, muizen en toetsenborden. Een USB-dongle met Bluetooth 5.3 kost ongeveer € 15 tot € 30." -f (($btRadio | ForEach-Object Naam | Select-Object -Unique) -join '; '))
        }
    } catch { }

    # --- Thunderbolt / USB4
    try {
        $tb = @(Get-CimInstance Win32_PnPEntity -ErrorAction Stop | Where-Object { [string]$_.Name -match 'Thunderbolt|USB4' } | ForEach-Object { ([string]$_.Name).Trim() } | Select-Object -Unique)
        if ($tb.Count) {
            Add-Suggestie -Categorie 'Hardware' -Titel ("    ↳ Thunderbolt / USB4: aanwezig") -Impact 'Geen' -Kosten '' -Verdict 'Snelste aansluiting' -Volgorde 75 `
                -Toelichting ("Deze pc heeft een Thunderbolt- of USB4-aansluiting ({0}). Die haalt tot 40 Gbit/s: de snelste poort voor een externe SSD, een dock of een tweede scherm. Een externe NVMe-SSD in een Thunderbolt- of USB4-behuizing is bijna zo snel als een interne. Herken de poort aan het bliksem-symbool of 'USB4' naast de USB-C-poort." -f ($tb -join ', '))
        }
    } catch { }

    # --- Beeldscherm: verversingsfrequentie (een scherm op 60 Hz terwijl het meer kan voelt traag)
    try {
        $schermen = @(Get-CimInstance Win32_VideoController -ErrorAction Stop | Where-Object { [int]$_.CurrentRefreshRate -gt 1 -and [string]$_.Name -notmatch 'Basic|Remote|Virtual|Parsec|Mirror|Meta' })
        foreach ($v in $schermen) {
            $nu = [int]$v.CurrentRefreshRate; $max = [int]$v.MaxRefreshRate
            $res = $(if ($v.CurrentHorizontalResolution) { "$($v.CurrentHorizontalResolution)x$($v.CurrentVerticalResolution)" } else { '' })
            if ($max -gt $nu + 5 -and $max -le 500) {
                Add-Suggestie -Categorie 'Hardware' -Titel ("    ↳ Beeldscherm: {0} Hz, kan {1} Hz" -f $nu, $max) -Impact 'Middel' -Kosten 'gratis' -Verdict 'Hoger zetten' -Volgorde 76 -TitelRood `
                    -Toelichting ("Het scherm ({0}) staat op {1} Hz, maar volgens de videokaart kan het {2} Hz. Met een hogere verversingsfrequentie voelen muis, scrollen en vensters merkbaar vloeiender en sneller aan, zonder iets te kopen.`r`n`r`nZo zet je het hoger: Instellingen > Systeem > Beeldscherm > Geavanceerde weergave > Vernieuwingsfrequentie kiezen. Bij een losse pc: gebruik een DisplayPort- of goede HDMI-kabel; een oude HDMI-kabel kan het beperken." -f $res, $nu, $max) `
                    -Openen $openInstelling -Data @{ Uri = 'ms-settings:display-advanced' } -OpenenTekst 'Beeldscherm openen'
                $advies += @{ Naam = "Beeldscherm op $max Hz zetten (gratis)"; Impact = 'Middel'; Verdict = 'Gratis'; Gratis = $true }
            } else {
                Add-Suggestie -Categorie 'Hardware' -Titel ("    ↳ Beeldscherm: {0}{1} Hz (in orde)" -f $(if ($res) { "$res, " } else { '' }), $nu) -Impact 'Geen' -Kosten '' -Verdict 'In orde' -Volgorde 76 `
                    -Toelichting ("Het scherm staat op {0} Hz{1}. Dat is het hoogste wat de videokaart voor dit scherm meldt. Een scherm met 120 Hz of meer voelt vloeiender aan, maar dat is een nieuw scherm, geen instelling." -f $nu, $(if ($res) { " bij $res" } else { '' }))
            }
            break
        }
    } catch { }

    # --- Hoofdregel boven de poorten en onderdelen
    $poortKids = @($script:modHardware.Taken | Where-Object { $_.Data -and [int]$_.Data.Volgorde -ge 71 -and [int]$_.Data.Volgorde -le 79 })
    $poortLet = @($poortKids | Where-Object { [string]$_.Data.Impact -ne 'Geen' }).Count
    Add-Suggestie -Categorie 'Hardware' -Titel 'Componenten en poorten' -Impact 'Geen' -Kosten '' -Volgorde 70 `
        -Verdict $(if ($poortLet) { "$poortLet om naar te kijken" } else { 'In orde' }) `
        -Toelichting ("Netwerk, wifi, USB, Bluetooth, Thunderbolt en het beeldscherm. Klik op deze regel om de onderdelen te tonen of te verbergen.`r`n`r`n{0}" -f $(if ($poortLet) { "Bij $poortLet onderdeel/onderdelen valt iets te winnen; die staan in de lijst eronder." } else { 'Hier valt niets te winnen: alles werkt zoals het hoort.' }))

    # --- Videokaart
    try {
        $gpus = @($app.Gpu | Where-Object { $_ })
        if ($gpus.Count) {
            $los = @($gpus | Where-Object { $_ -match 'GeForce|RTX|GTX|Quadro|Radeon RX|Radeon Pro|Arc A|Arc B' })
            $gTekst = $(if ($los.Count) { "Losse videokaart: $($los -join ', ')." } else { "Alleen ingebouwde graphics: $($gpus -join ', ')." })
            Add-Suggestie -Categorie 'Hardware' -Titel ("Videokaart: {0}" -f $(if ($los.Count) { $los[0] } else { 'ingebouwd' })) -Impact 'Geen' `
                -Kosten $(if (-not $los.Count -and -not $isLaptop) { 'prijs wisselt sterk' } else { '' }) -Verdict $(if ($isLaptop) { 'Niet te vervangen' } else { 'Alleen voor games en video' }) -Volgorde 30 `
                -Toelichting ("{0}`r`n`r`nVoor internet, mail en kantoorwerk maakt een snellere videokaart geen verschil. Hij helpt alleen bij games, 3D en foto- en videobewerking.{1}" -f $gTekst, $(if ($isLaptop) { ' In een laptop is de videokaart niet te vervangen.' } elseif (-not $los.Count) { ' In een desktop kan een losse videokaart; let dan ook op de voeding en de ruimte in de kast.' } else { '' }))
        }
    } catch { }

    # --- Conclusie bovenaan de groep
    $script:hwAdvies = @($advies)
    $script:hwMerkModel = $merkModel
    Set-HwConclusie

    # ---------------------------------------------------------- beveiliging
    Set-Status 'Beveiliging bekijken...' 94
    # Windows-beveiliging houdt bij welke virusscanners er zijn en of ze aan staan (productState)
    $avBekend = $true
    try { $avs = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction Stop) } catch { $avs = @(); $avBekend = $false }
    $avActief = @(); $avOud = @(); $avUit = @()
    foreach ($av in $avs) {
        $hex = '{0:X6}' -f [int]$av.productState
        $aan = $hex.Substring(2, 2) -in '10', '11'
        $oud = $hex.Substring(4, 2) -ne '00'
        Write-Log ("Virusscanner: {0} ({1}{2})" -f $av.displayName, $(if ($aan) { 'actief' } else { 'niet actief' }), $(if ($aan -and $oud) { ', definities verouderd' } else { '' }))
        if ($aan) { $avActief += [string]$av.displayName; if ($oud) { $avOud += [string]$av.displayName } } else { $avUit += [string]$av.displayName }
    }
    $app = $vw.Apparaten
    $fwDerden = @(); $fwUit = @()
    if ($app) { $fwDerden = @($app.FwDerden | Where-Object { $_ }); $fwUit = @($app.FwUit | Where-Object { $_ }) }
    $problemen = 0
    if ($avActief.Count -ge 2) {
        $problemen++
        Add-Suggestie -Categorie 'Beveiliging' -Titel "Twee virusscanners tegelijk actief ($($avActief -join ', '))" -Impact 'Middel' `
            -Toelichting ("Actief: {0}.`r`n`r`nTwee scanners die allebei continu meekijken, vertragen de pc flink en zitten elkaar soms in de weg. Houd er een over: verwijder de andere via Software verwijderen, of zet hem uit in zijn eigen instellingen. Microsoft Defender gaat vanzelf uit als er een andere scanner actief is." -f ($avActief -join ', ')) `
            -Openen $openInstelling -Data @{ Uri = 'windowsdefender:' } -OpenenTekst 'Windows-beveiliging'
    } elseif ($avActief.Count -eq 0 -and $avBekend) {
        $problemen++
        Add-Suggestie -Categorie 'Beveiliging' -Titel 'Geen actieve virusscanner' -Impact 'Hoog' `
            -Toelichting ("Windows meldt dat er geen virusscanner actief is{0}. Zet Microsoft Defender aan in Windows-beveiliging > Virus- en bedreigingsbeveiliging, of zet je eigen scanner weer aan." -f $(if ($avUit) { " (wel aanwezig maar uit: $($avUit -join ', '))" } else { '' })) `
            -Openen $openInstelling -Data @{ Uri = 'windowsdefender:' } -OpenenTekst 'Windows-beveiliging'
    }
    if ($avOud.Count) {
        $problemen++
        Add-Suggestie -Categorie 'Beveiliging' -Titel "Virusdefinities verouderd ($($avOud -join ', '))" -Impact 'Middel' `
            -Toelichting 'De virusscanner werkt met verouderde gegevens en herkent nieuwe bedreigingen dan niet. Laat hem bijwerken (Software bijwerken doet dat voor Microsoft Defender via Windows Update) of open de scanner en zoek naar updates.' `
            -Openen $openInstelling -Data @{ Uri = 'windowsdefender:' } -OpenenTekst 'Windows-beveiliging'
    }
    if ($fwUit.Count -and $fwDerden.Count -eq 0) {
        $problemen++
        Add-Suggestie -Categorie 'Beveiliging' -Titel "Windows Firewall staat uit ($($fwUit -join ', '))" -Impact 'Klein' -Risico 'Geen' `
            -Toelichting ("De firewall staat uit voor: {0}. Er is ook geen andere firewall gevonden. Zonder firewall kan iedereen op hetzelfde netwerk (bijvoorbeeld een openbaar wifi-netwerk) proberen je pc te benaderen. BitFit zet hem weer aan. Terug te zetten met de knop Wijzigingen terugdraaien." -f ($fwUit -join ', ')) `
            -Actie $actFirewallAan -Data @{ Profielen = $fwUit }
    }
    if ($problemen -eq 0 -and $avActief.Count) {
        $fwKort = $(if ($fwDerden.Count) { "firewall: $($fwDerden -join ', ')" } else { 'Windows Firewall aan' })
        $fwZin = $(if ($fwDerden.Count) { "De firewall is $($fwDerden -join ', ')." } else { 'Windows Firewall staat aan.' })
        Add-Suggestie -Categorie 'Beveiliging' -Titel "Beveiliging in orde ($($avActief -join ', ') actief, $fwKort)" -Impact 'Geen' `
            -Toelichting ("Er is precies een virusscanner actief en up-to-date: {0}. {1}`r`n`r`nDit zegt niets over je wachtwoorden of back-ups; dat controleert BitFit niet." -f ($avActief -join ', '), $fwZin)
    }
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        $defenderActief = if ($mp.PSObject.Properties['AMRunningMode']) { $mp.AMRunningMode -eq 'Normal' } else { [bool]$mp.AntivirusEnabled }
        if ($defenderActief) {
            $laatste = $mp.QuickScanEndTime
            if (-not $laatste -or ((Get-Date) - $laatste).TotalDays -gt 7) {
                Add-Suggestie -Categorie 'Beveiliging' -Titel 'Snelle virusscan met Microsoft Defender' -Impact 'Klein' -Risico 'Geen' `
                    -Toelichting 'Malware is een zeldzame, maar mogelijke oorzaak van traagheid. De scan duurt meestal 2 tot 10 minuten.' `
                    -Actie $actDefenderScan -Admin
            }
        }
    } catch { }

    if ($build -lt 22000) {
        Add-Suggestie -Categorie 'Onderhoud' -Titel 'Windows 10 krijgt geen gewone updates meer' -Impact 'Klein' `
            -Toelichting 'De ondersteuning van Windows 10 is op 14 oktober 2025 gestopt. Dat is vooral een veiligheidsrisico. Kijk of de pc naar Windows 11 kan.' `
            -Openen $openInstelling -Data @{ Uri = 'ms-settings:windowsupdate' } -OpenenTekst 'Windows Update openen'
    }

    $script:modVersnellen.Info = '{0}   |   {1} GB geheugen, nu {2}% in gebruik   |   {3}   |   laatst opnieuw opgestart {4:N0} dag(en) geleden' -f `
        $cpu.Name.Trim(), $ramGB, $ramGebruiktPct, $script:sysVrijTekst, [Math]::Floor($uptime.TotalDays)
    Write-Log ("Analyse klaar: {0} regels" -f $script:modVersnellen.Taken.Count)
}

# ================================================================== terugdraaien
function Invoke-Herstel {
    $bestanden = @($script:herstelMappen | Where-Object { Test-Path -LiteralPath $_ } |
                   ForEach-Object { Get-ChildItem -LiteralPath $_ -Filter 'herstel-*.json' -ErrorAction SilentlyContinue } |
                   Where-Object { $_.Name -notlike '*.hersteld.json' } |
                   Sort-Object LastWriteTime -Descending)
    if ($bestanden.Count -eq 0) { Show-Melding 'Er is niets terug te draaien: BitFit heeft nog niets gewijzigd (of alles is al teruggedraaid).'; return }

    $alles = @(foreach ($f in $bestanden) {
        $items = @((Get-Content -LiteralPath $f.FullName -Raw | ConvertFrom-Json) | ForEach-Object { $_ })
        foreach ($i in $items) { [pscustomobject]@{ Bestand = $f; Item = $i } }
    })
    $lijst = ($alles | ForEach-Object { '- ' + $_.Item.Omschrijving }) -join "`r`n"
    if (-not (Show-Vraag "Deze wijzigingen worden teruggedraaid:`r`n`r`n$lijst`r`n`r`nDoorgaan?")) { return }

    if (($alles | Where-Object { $_.Item.Type -ne 'Opstart' -or $_.Item.Approved -like 'HKLM*' }) -and -not $script:isAdmin) {
        Show-Melding 'Voor een deel hiervan zijn beheerdersrechten nodig. Start BitFit via de snelkoppeling (als administrator).' 'Warning'
    }

    $mislukt = @{}; $fouten = @()
    foreach ($a in $alles) {
        $h = $a.Item
        try {
            switch ($h.Type) {
                'Opstart'       { Set-OpstartStatus -ApprovedKey $h.Approved -Naam $h.Naam -Aan $true }
                'Service'       {
                    & sc.exe config $h.Naam start= $h.Start | Out-Null
                    if ($LASTEXITCODE -ne 0) { throw "sc.exe gaf foutcode $LASTEXITCODE" }
                    if ($h.Start -in 'auto', 'delayed-auto') { Start-Service -Name $h.Naam -ErrorAction SilentlyContinue }
                }
                'Energie'       { & powercfg.exe /setactive $h.Guid; if ($LASTEXITCODE -ne 0) { throw "powercfg foutcode $LASTEXITCODE" } }
                'Transparantie' { Set-ItemProperty -LiteralPath $h.Key -Name EnableTransparency -Value ([int]$h.Waarde) -Type DWord -ErrorAction Stop }
                'Slaapstand'    { & powercfg.exe /hibernate on; if ($LASTEXITCODE -ne 0) { throw "powercfg foutcode $LASTEXITCODE" } }
                'StoreOpstart'  { Set-ItemProperty -LiteralPath $h.Sleutel -Name State -Value 2 -Type DWord -ErrorAction Stop }
                'Firewall'      { foreach ($p in @($h.Profielen)) { Set-NetFirewallProfile -Name $p -Enabled False -ErrorAction Stop } }
                'Geheugencompressie' { Disable-MMAgent -MemoryCompression -ErrorAction Stop }
                'Wisselbestand' {
                    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
                    Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $false } -ErrorAction Stop
                    Get-CimInstance Win32_PageFileSetting -ErrorAction SilentlyContinue | Remove-CimInstance -ErrorAction SilentlyContinue
                    foreach ($p in @($h.Oud)) {
                        if (-not $p -or -not $p.Naam) { continue }
                        $n = New-CimInstance -ClassName Win32_PageFileSetting -Property @{ Name = [string]$p.Naam } -ErrorAction Stop
                        Set-CimInstance -InputObject $n -Property @{ InitialSize = [uint32]$p.Begin; MaximumSize = [uint32]$p.Max } -ErrorAction Stop
                    }
                    $script:herstartNodig = $true
                }
                default         { throw "Onbekend type '$($h.Type)'" }
            }
            Write-Log "Teruggedraaid: $($h.Omschrijving)"
        } catch {
            $mislukt[$a.Bestand.FullName] = $true
            $fouten += "- $($h.Omschrijving): $($_.Exception.Message)"
            Write-Log "Terugdraaien mislukt: $($h.Omschrijving): $($_.Exception.Message)"
        }
    }
    foreach ($f in $bestanden) {
        if (-not $mislukt.ContainsKey($f.FullName)) {
            Rename-Item -LiteralPath $f.FullName -NewName ($f.BaseName + '.hersteld.json') -ErrorAction SilentlyContinue
        }
    }
    if ($fouten) {
        Show-Melding ("Niet alles lukte:`r`n`r`n{0}" -f ($fouten -join "`r`n")) 'Warning'
    } else {
        Show-Melding 'Alles is teruggedraaid. Opstartprogramma''s die weer aan staan, starten bij de volgende aanmelding.'
    }
}

# Voorwerk: mappen meten en grote bestanden zoeken, in een eigen werkruimte.
# Dit start meteen bij het openen van BitFit, zodat de analyse daarna snel klaar is.
$script:rsVW = $null
$script:vwTaak = $null
$script:blokVoorwerk = {
    $downloads = $args[0]; $sid = $args[1]; $isAdmin = $args[2]; $accuOverslaan = [bool]$args[3]
    $grens = (Get-Date).AddDays(-1)
    $r = @{ DownloadsPad = $downloads }
    $a = @{ Wlan = ''; WlanNu = ''; Eth = @(); Usb = @(); Bt = @(); Gpu = @(); FwUit = @(); FwDerden = @() }
    try { $a.Wlan = (& netsh.exe wlan show drivers 2>$null) -join "`n"; $a.WlanNu = (& netsh.exe wlan show interfaces 2>$null) -join "`n" } catch { }
    try {
        $a.Eth = @(Get-NetAdapter -Physical -ErrorAction Stop |
            Where-Object { [string]$_.MediaType -eq '802.3' -and [string]$_.InterfaceDescription -notmatch 'Wi-?Fi|Wireless|802\.11|Bluetooth' } |
            ForEach-Object { [pscustomobject]@{ Naam = [string]$_.InterfaceDescription; Status = [string]$_.Status; Bps = [double]$_.Speed; Tekst = [string]$_.LinkSpeed } })
    } catch { }
    try { $a.Usb = @(Get-PnpDevice -PresentOnly -Class USB -ErrorAction Stop | ForEach-Object { [string]$_.FriendlyName }) } catch { }
    try {
        $a.Bt = @(Get-PnpDevice -PresentOnly -Class Bluetooth -ErrorAction Stop |
            Where-Object { [string]$_.FriendlyName -match 'Bluetooth' -and [string]$_.FriendlyName -notmatch 'Enumerator|LE Generic|Device \(|Transport|Protocol|Microsoft Bluetooth' } |
            ForEach-Object {
                $lmp = @(Get-PnpDeviceProperty -InstanceId $_.InstanceId -ErrorAction SilentlyContinue | Where-Object { [string]$_.KeyName -match 'Lmp' -and $_.Data -is [ValueType] } | Select-Object -First 1)
                [pscustomobject]@{ Naam = [string]$_.FriendlyName; Lmp = $(if ($lmp.Count) { [int]$lmp[0].Data } else { -1 }) }
            })
    } catch { }
    try { $a.Gpu = @(Get-CimInstance Win32_VideoController -ErrorAction Stop | Where-Object { [string]$_.Name -notmatch 'Basic|Remote|Virtual|Parsec|Mirror|Meta' } | ForEach-Object { ([string]$_.Name).Trim() }) } catch { }
    try { $a.FwUit = @(Get-NetFirewallProfile -ErrorAction Stop | Where-Object { -not $_.Enabled } | ForEach-Object { [string]$_.Name }) } catch { }
    try { $a.FwDerden = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName FirewallProduct -ErrorAction Stop | ForEach-Object { [string]$_.displayName }) } catch { }
    $r.Apparaten = [pscustomobject]$a

    # Accurapport van Windows (powercfg) uitlezen: betrouwbaarder dan de losse WMI-waarden,
    # met typenummer, laadcycli en het verloop van de capaciteit.
    $r.Accu = $null
    # Het accurapport kost een paar seconden; BitFit maakt het eens per week (de uitslag wordt bewaard)
    if (-not $accuOverslaan) { try {
        $mobiel = ([int](Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).PCSystemType -eq 2) -or
            (@(@((Get-CimInstance Win32_SystemEnclosure -ErrorAction SilentlyContinue).ChassisTypes) | Where-Object { [int]$_ -in 8, 9, 10, 11, 12, 14, 18, 21, 30, 31, 32 }).Count -gt 0)
        if ($mobiel -and @(Get-CimInstance Win32_Battery -ErrorAction Stop).Count) {
            $xmlPad = Join-Path $env:TEMP ("bitfit-accu-{0}.xml" -f ([guid]::NewGuid().ToString('N').Substring(0, 6)))
            $p = Start-Process -FilePath "$env:windir\System32\powercfg.exe" -ArgumentList "/batteryreport /xml /output `"$xmlPad`"" -WindowStyle Hidden -PassThru
            [void]$p.Handle
            if (-not $p.WaitForExit(30000)) { try { $p.Kill() } catch { } }
            if (Test-Path -LiteralPath $xmlPad) {
                [xml]$x = Get-Content -LiteralPath $xmlPad -Raw
                Remove-Item -LiteralPath $xmlPad -Force -ErrorAction SilentlyContinue
                function Get-Veld($Knoop, [string]$Naam) { $k = @($Knoop.ChildNodes | Where-Object { $_.LocalName -eq $Naam } | Select-Object -First 1); if ($k.Count) { [string]$k[0].InnerText } else { '' } }
                $bat = @($x.SelectNodes("//*[local-name()='Batteries']/*[local-name()='Battery']"))
                $hist = @($x.SelectNodes("//*[local-name()='History']/*[local-name()='HistoryEntry']"))
                if ($bat.Count) {
                    $b = $bat[0]
                    $getal = { param($t) $w = 0.0; if ([double]::TryParse(($t -replace '[^0-9.]', ''), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$w)) { $w } else { $null } }
                    $oud = $null
                    if ($hist.Count) {
                        $h0 = $hist[0]
                        $oudVol = & $getal ([string]$h0.GetAttribute('FullChargeCapacity'))
                        $oudOntw = & $getal ([string]$h0.GetAttribute('DesignCapacity'))
                        $oudDatum = [string]$h0.GetAttribute('LocalStartDate')
                        try { $oudDatum = ([datetime]::Parse($oudDatum, [Globalization.CultureInfo]::InvariantCulture)).ToString('dd-MM-yyyy') } catch { }
                        if ($oudVol -and $oudOntw) { $oud = [pscustomobject]@{ Pct = [Math]::Round($oudVol / $oudOntw * 100); Datum = $oudDatum } }
                    }
                    $r.Accu = [pscustomobject]@{
                        Id        = (Get-Veld $b 'Id').Trim()
                        Fabrikant = (Get-Veld $b 'Manufacturer').Trim()
                        Chemie    = (Get-Veld $b 'Chemistry').Trim()
                        Ontwerp   = & $getal (Get-Veld $b 'DesignCapacity')
                        Vol       = & $getal (Get-Veld $b 'FullChargeCapacity')
                        Cycli     = & $getal (Get-Veld $b 'CycleCount')
                        Oud       = $oud
                        Aantal    = $bat.Count
                        Datum     = (Get-Date).ToString('s')
                    }
                }
            }
        }
    } catch { } }
    $r.TempGebruiker = Get-MapGrootte ([IO.Path]::GetTempPath()) -OuderDan $grens
    $r.TempWindows = $(if ($isAdmin) { Get-MapGrootte (Join-Path $env:windir 'Temp') -OuderDan $grens } else { [double]0 })
    $schijven = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady -and $_.TotalSize -gt 0 })
    $r.PrullenPaden = @($schijven | ForEach-Object { Join-Path $_.Name ('$Recycle.Bin\' + $sid) } | Where-Object { Test-Path -LiteralPath $_ })
    $r.Prullenbak = [double]0
    foreach ($p in $r.PrullenPaden) { $r.Prullenbak += Get-MapGrootte $p }
    $r.WuDownload = $(if ($isAdmin) { Get-MapGrootte (Join-Path $env:windir 'SoftwareDistribution\Download') } else { [double]0 })
    $r.DoCache = $(if ($isAdmin) { Get-MapGrootte (Join-Path $env:windir 'ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache') } else { [double]0 })
    $scanMappen = @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('MyDocuments'),
                    [Environment]::GetFolderPath('MyVideos'), $downloads) |
                  Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
    $alleenInCloud = 0x441000   # Offline, RecallOnOpen, RecallOnDataAccess: staat niet echt op de schijf
    $gevonden = New-Object System.Collections.Generic.List[object]
    foreach ($m in $scanMappen) {
        Get-ChildItem -LiteralPath $m -Recurse -File -Force -ErrorAction SilentlyContinue | ForEach-Object {
            if ($_.Length -ge 1GB -and (([int64]$_.Attributes -band $alleenInCloud) -eq 0)) { $gevonden.Add($_) }
        }
    }
    $r.Groot = @($gevonden | Sort-Object FullName -Unique | Sort-Object Length -Descending | Select-Object -First 15)
    $r.Downloads = Get-MapGrootte $downloads
    [pscustomobject]$r
}

function Start-VersnelVoorwerk {
    if ($script:vwTaak) { return }
    if (-not $script:rsVW) { $script:rsVW = New-Werkruimte }
    $code = "function Update-Scherm { }`n" + (Get-FunctieCode @('Get-MapGrootte')) + "`n" + $script:blokVoorwerk.ToString()
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $script:vwTaak = Start-InWerkruimte $script:rsVW ([scriptblock]::Create($code)) @((Get-DownloadsMap), $sid, $script:isAdmin, (Test-AccuCacheVers))
}

# Accurapport: de bewaarde uitslag is een week geldig
function Test-AccuCacheVers {
    try {
        $d = [string]$script:instellingen['AccuDatum']
        return [bool]($script:instellingen['AccuCache'] -and $d -and [datetime]::Parse($d, [Globalization.CultureInfo]::InvariantCulture) -gt (Get-Date).AddDays(-7))
    } catch { return $false }
}

function Get-VersnelVoorwerk {
    if (-not $script:vwTaak) { Start-VersnelVoorwerk }
    while (-not $script:vwTaak.Handle.IsCompleted) { Wait-Even 0.2 }
    $r = Receive-Werkruimte $script:vwTaak
    $script:vwTaak = $null
    if ($r.Uit.Count -and $r.Uit[0]) {
        $uit = $r.Uit[0]
        if ($uit.Accu) {
            $script:instellingen['AccuCache'] = $uit.Accu; $script:instellingen['AccuDatum'] = (Get-Date).ToString('s'); Save-Instellingen
        } elseif (Test-AccuCacheVers) {
            $uit.Accu = $script:instellingen['AccuCache']
        }
        return $uit
    }
    Write-Log "Opslag meten: $($r.Fout)"
    return [pscustomobject]@{ DownloadsPad = (Get-DownloadsMap); TempGebruiker = 0; TempWindows = 0; PrullenPaden = @(); Prullenbak = 0; WuDownload = 0; DoCache = 0; Groot = @(); Downloads = 0; Apparaten = $null; Accu = $null }
}

function Start-VersnelAnalyse {
    $M = $script:modVersnellen
    $H = $script:modHardware
    $wasBezig = $script:bezig
    $M.Scannen = $true; $H.Scannen = $true
    $script:scanModule = $M
    if (-not $wasBezig) { Set-Bezig $true }
    Update-ModuleLijst $M
    Update-ModuleLijst $H
    Start-VersnelVoorwerk
    try {
        Invoke-Analyse
        $M.Gescand = $true; $H.Gescand = $true
        $nUitv = @($M.Taken | Where-Object KanUitvoeren).Count
        Write-Log ("Windows versnellen: {0} suggesties, {1} uit te voeren" -f $M.Taken.Count, $nUitv)
    } catch {
        Write-Log "FOUT bij analyse: $_"
        $M.Info = "De analyse liep vast: $($_.Exception.Message)"
    } finally {
        $M.Scannen = $false; $H.Scannen = $false
        $script:scanModule = $null
        if (-not $wasBezig) { Set-Bezig $false }
    }
    $M.Extra['Voorlopig'] = $null; $H.Extra['Voorlopig'] = $null
    Update-ModuleLijst $M
    Update-ModuleLijst $H
    foreach ($x in @($M, $H)) { if ($x.InfoLabel) { $x.InfoLabel.Text = $x.Info; $x.InfoLabel.ForeColor = $script:kGrijs } }
    if ($M.Gescand) { Save-Momentopname $M; Save-Momentopname $H }
    Write-Opstart 'analyse Windows versnellen'
}

# Na uitvoeren: herstelgegevens bewaren
$script:modVersnellen.Na = {
    param($taken)
    if ($script:HerstelInfo.Count -gt 0) {
        $herstelBestand = Join-Path $script:werkMap ("herstel-{0}.json" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
        # Eerst omzetten naar eenvoudige waarden (tekst, getallen, lijsten): JSON maken struikelde in 0.81
        # op één pc ('Argumenttypen komen niet overeen'), waardoor terugdraaien niet kon.
        $plat = foreach ($h in $script:HerstelInfo) {
            $o = [ordered]@{}
            $props = $(if ($h -is [System.Collections.IDictionary]) { foreach ($k in $h.Keys) { [pscustomobject]@{ Name = [string]$k; Value = $h[$k] } } } else { $h.PSObject.Properties })
            foreach ($p in $props) {
                $v = $p.Value
                if ($null -eq $v -or $v -is [string] -or $v -is [ValueType]) { $o[$p.Name] = $v }
                elseif ($v -is [System.Collections.IDictionary]) { $o[$p.Name] = $v }
                elseif ($v -is [System.Collections.IEnumerable]) {
                    $o[$p.Name] = @(foreach ($x in $v) { if ($null -eq $x -or $x -is [string] -or $x -is [ValueType] -or $x -is [System.Collections.IDictionary]) { $x } else { [string]$x } })
                } else { $o[$p.Name] = [string]$v }
            }
            $o
        }
        $json = ConvertTo-Json -InputObject @($plat) -Depth 4
        [IO.File]::WriteAllText($herstelBestand, $json, (New-Object System.Text.UTF8Encoding $true))
        Write-Log "Herstelgegevens bewaard: $herstelBestand"
    }
}

# ================================================================== onderdeel 2: Software bijwerken
$script:modBijwerken = New-Module 'bijwerken' 'Software bijwerken' 2 `
    'Programma''s via winget, Store-apps en Windows Update. Wat je aanvinkt, wordt bijgewerkt; standaard staat alles aan.' `
    @('Wat', 'Huidige versie', 'Nieuw / grootte', 'Soort', 'Status', 'Tijd') `
    @(430, 110, 120, 80, 80, 56)
$script:modBijwerken.Snelkoppeling = 'Alles bijwerken'   # pictogram van de oude snelkoppeling
$script:modBijwerken.PictogramBron = '%SystemRoot%\System32\shell32.dll,238'
$script:modBijwerken.Groepen = @(
    @('klaar', 'Stand van zaken'),
    @('programmas', 'Programma''s (via winget)'),
    @('store', 'Microsoft Store, Office en Defender'),
    @('fabrikant', 'Drivers van de fabrikant (met het programma dat al op deze pc staat)'),
    @('windows', 'Windows Update'),
    @('optioneel', 'Optionele updates (alleen als je er een reden voor hebt)'),
    @('zelf', 'Niet automatisch: zelf doen')
)
$script:modBijwerken.Legenda = "Vink aan wat bijgewerkt mag worden. Gewone updates staan al aan.`r`n`r`n" +
    "Programma's worden een voor een stil bijgewerkt met winget. De Store werkt zijn apps daarna zelf op de achtergrond bij.`r`n" +
    "Windows-updates worden gedownload en geinstalleerd; daarna kan een herstart nodig zijn.`r`n" +
    "Grote Windows-versies en firmware (BIOS) installeert BitFit niet: die start je zelf in Windows Update.`r`n" +
    "Staat Dell Command | Update of Lenovo System Update al op de pc, dan laat BitFit dat de drivers van de fabrikant bijwerken. BIOS en firmware slaat BitFit daarbij over.`r`n" +
    "Bèta- en preview-updates (Windows Insider, 'Preview' in de naam) slaat BitFit altijd over. winget toont ook geen bètaversies.`r`n`r`n" +
    "BitFit gebruikt hiervoor alleen wat al op deze pc staat (winget, de Microsoft Store, Windows Update en eventueel het programma van de fabrikant) en installeert zelf geen extra software."
$script:modBijwerken.Sorteer = { param($taken) $taken }
$script:taakTekst = ''
$script:rsWU = $null
$script:rsWG = $null
$script:wuCodes = @{ 0 = 'niet gestart'; 1 = 'bezig'; 2 = 'gelukt'; 3 = 'gelukt met fouten'; 4 = 'mislukt'; 5 = 'afgebroken' }

# --- zoeken: draait in een eigen werkruimte, zodat het venster bruikbaar blijft
$script:blokZoekWinget = {
    $ErrorActionPreference = 'Stop'
    $naam = 'Microsoft.WinGet.Client'
    # Eerst de bronnen van winget vernieuwen, anders kijkt winget naar een verouderde lijst
    $wg = [string]$args[0]
    if ($wg -and (Test-Path -LiteralPath $wg)) {
        try {
            $ps = Start-Process -FilePath $wg -ArgumentList 'source update --disable-interactivity' -WindowStyle Hidden -PassThru
            [void]$ps.Handle
            if (-not $ps.WaitForExit(90000)) { try { $ps.Kill() } catch { } }
        } catch { }
    }
    function Get-WingetTabel {
        # De tabel lezen die 'winget upgrade' toont. Kolommen op de plaats van de kop (Name/Naam, Id, ...).
        if (-not $wg -or -not (Test-Path -LiteralPath $wg)) { throw 'winget is niet gevonden op deze pc.' }
        $uit = Join-Path $env:TEMP ('bitfit-wgzoek-{0}.txt' -f ([guid]::NewGuid().ToString('N').Substring(0, 8)))
        $ps = Start-Process -FilePath $wg -ArgumentList 'upgrade --include-unknown --accept-source-agreements --disable-interactivity' -WindowStyle Hidden -PassThru -RedirectStandardOutput $uit
        [void]$ps.Handle
        if (-not $ps.WaitForExit(180000)) { try { $ps.Kill() } catch { }; throw 'winget upgrade gaf binnen 3 minuten geen antwoord.' }
        $regels = @(Get-Content -LiteralPath $uit -Encoding UTF8 -ErrorAction SilentlyContinue)
        Remove-Item -LiteralPath $uit -Force -ErrorAction SilentlyContinue
        $kop = -1
        for ($k = 0; $k -lt $regels.Count - 1; $k++) {
            if ($regels[$k + 1] -match '^\s*-{10,}\s*$' -and $regels[$k] -match '\sId\s') { $kop = $k; break }
        }
        if ($kop -lt 0) { return }   # geen tabel: niets bij te werken
        $pos = @([regex]::Matches($regels[$kop], '\S+') | ForEach-Object { $_.Index })
        if ($pos.Count -lt 4) { throw "De uitvoer van winget upgrade is niet te lezen: $($regels[$kop])" }
        for ($k = $kop + 2; $k -lt $regels.Count; $k++) {
            $r = [string]$regels[$k]
            if (-not $r.Trim() -or $r -match '^\d+\s.*(upgrade|beschikbaar|available)') { break }
            $kol = @(for ($c = 0; $c -lt $pos.Count; $c++) {
                $b = $pos[$c]; $e = $(if ($c + 1 -lt $pos.Count) { [Math]::Min($pos[$c + 1], $r.Length) } else { $r.Length })
                $(if ($b -lt $r.Length -and $e -gt $b) { $r.Substring($b, $e - $b).Trim() } else { '' })
            })
            $id = $kol[1]
            if (-not $id -or $id -match '\s|…') { continue }
            $nu = $kol[2]; $nieuw = $kol[3]
            if (-not $nieuw) { continue }
            $onbekend = ($nu -eq 'Unknown' -or $nu -eq 'Onbekend')
            [pscustomobject]@{
                Naam     = $kol[0].TrimEnd('…')
                Id       = $id
                Nu       = $(if ($onbekend) { 'onbekend' } else { $nu })
                Nieuw    = $nieuw
                Bron     = $(if ($pos.Count -ge 5) { $kol[4] } else { '' })
                Onbekend = $onbekend
            }
        }
    }
    # Zonder de PowerShell-module (die staat niet op elke pc; BitFit installeert hem niet zelf), of als die
    # een fout geeft: de tabel van 'winget upgrade' lezen
    if (-not (Get-Module -ListAvailable -Name $naam)) { Get-WingetTabel; return }
    try { Import-Module $naam; $pakketten = @(Get-WinGetPackage) } catch { Get-WingetTabel; return }
    foreach ($p in $pakketten) {
        $onbekend = ([string]$p.InstalledVersion -eq 'Unknown')
        $nieuw = [string](@($p.AvailableVersions)[0])
        # Ook programma's waarvan winget de geïnstalleerde versie niet kent, maar wel een versie heeft
        if (-not $p.IsUpdateAvailable -and -not ($onbekend -and $nieuw)) { continue }
        [pscustomobject]@{
            Naam     = [string]$p.Name
            Id       = [string]$p.Id
            Nu       = $(if ($onbekend) { 'onbekend' } else { [string]$p.InstalledVersion })
            Nieuw    = $nieuw
            Bron     = [string]$p.Source
            Onbekend = $onbekend
        }
    }
}

$script:blokZoekWU = {
    $ErrorActionPreference = 'Stop'
    $huidig = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').DisplayVersion
    if ($huidig -match '^(\d{2})H([12])$') { $nu = [int]$Matches[1] * 10 + [int]$Matches[2] } else { $nu = 999 }
    $global:wuSessie = New-Object -ComObject Microsoft.Update.Session
    # Zoeken bij Windows Update zelf en, als 'Updates voor andere Microsoft-producten' aan staat, ook bij
    # Microsoft Update (Office, .NET en andere Microsoft-software). Beide, want sommige Windows-versies geven
    # de maandelijkse Windows-update alleen via de ene bron. Ook 'OptionalInstallation': updates die de
    # Instellingen-app los aanbiedt met een knop Installeren; die zoekt Windows niet standaard mee.
    $bronnen = @(@{ Naam = 'Windows Update'; Sel = 2; Id = '' })
    try {
        $mu = @((New-Object -ComObject Microsoft.Update.ServiceManager).Services | Where-Object { [string]$_.ServiceID -eq '7971f918-a847-4430-9279-4a52d1efe18d' })
        if ($mu.Count) { $bronnen += @{ Naam = 'Microsoft Update'; Sel = 3; Id = '7971f918-a847-4430-9279-4a52d1efe18d' } }
    } catch { }
    $gewoon = 'IsInstalled=0 and IsHidden=0'
    $metLos = "IsInstalled=0 and IsHidden=0 and DeploymentAction='Installation' or IsInstalled=0 and IsHidden=0 and DeploymentAction='OptionalInstallation'"
    $alle = [ordered]@{}
    $zoekLog = @()
    $laatsteFout = $null
    foreach ($b in $bronnen) {
        $zoeker = $global:wuSessie.CreateUpdateSearcher()
        $zoeker.ServerSelection = $b.Sel
        if ($b.Id) { $zoeker.ServiceID = $b.Id }
        $zoeker.Online = $true
        $res = $null
        try { $res = $zoeker.Search($metLos) } catch {
            try { $res = $zoeker.Search($gewoon) } catch { $laatsteFout = $_; $zoekLog += "$($b.Naam): fout $($_.Exception.Message)"; continue }
        }
        $zoekLog += "$($b.Naam): $($res.Updates.Count)"
        foreach ($u in $res.Updates) { $k = [string]$u.Identity.UpdateID; if (-not $alle.Contains($k)) { $alle[$k] = $u } }
    }
    if (-not @($zoekLog | Where-Object { $_ -notmatch ': fout' }).Count -and $laatsteFout) { throw $laatsteFout }
    $bron = ($bronnen | ForEach-Object { $_.Naam }) -join ' en '
    $global:wuUpdates = @{}
    $overgeslagen = @()
    foreach ($u in $alle.Values) {
        $id = [string]$u.Identity.UpdateID
        # Geen bèta: Insider-builds en preview-updates niet aanbieden
        if ([string]$u.Title -match '\bPreview\b|Voorbeeld|Insider|\bBeta\b|Bèta|Canary') { $overgeslagen += [string]$u.Title; continue }
        $global:wuUpdates[$id] = $u
        $isUpgrade = [bool]($u.Categories | Where-Object { $_.Name -eq 'Upgrades' })
        $hoger = $false
        if ($u.Title -match '\b(\d{2})H([12])\b') { $hoger = ([int]$Matches[1] * 10 + [int]$Matches[2]) -gt $nu }
        $soort = 'normaal'
        if ($isUpgrade -or $hoger) { $soort = 'groot' }
        elseif ($u.Type -eq 2 -and ($u.DriverClass -eq 'Firmware' -or $u.Title -match 'Firmware')) { $soort = 'firmware' }
        elseif ($u.BrowseOnly) { $soort = 'optioneel' }
        elseif ([int]$u.DeploymentAction -eq 4) {
            # Los aangeboden: alleen aanvinken als het een beveiligingsupdate is
            $veilig = ([string]$u.MsrcSeverity -or [string]$u.Title -match 'Security|Beveiliging' -or
                @($u.Categories | Where-Object { [string]$_.CategoryID -eq '0fa1201d-4330-4fa8-8ae9-b877473b6441' }).Count)
            if (-not $veilig) { $soort = 'optioneel' }
        }
        [pscustomobject]@{
            Id      = $id
            Titel   = [string]$u.Title
            Soort   = $soort
            Driver  = ($u.Type -eq 2)
            Grootte = [double]$u.MaxDownloadSize
            Uitleg  = [string]$u.Description
            Huidig  = [string]$huidig
        }
    }
    # Extra gegevens voor de lijst (zonder Id, dus geen update)
    $laatst = $null
    try { $laatst = (New-Object -ComObject Microsoft.Update.AutoUpdate).Results.LastSearchSuccessDate } catch { }
    $insider = $null
    try {
        $sel = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\WindowsSelfHost\UI\Selection' -ErrorAction Stop
        $app = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\WindowsSelfHost\Applicability' -ErrorAction SilentlyContinue
        $kanaal = [string]$(if ($sel.UIBranch) { $sel.UIBranch } elseif ($app.BranchName) { $app.BranchName } else { '' })
        if ($kanaal -and ([int]$app.EnablePreviewBuilds -ne 0 -or [int]$app.IsBuildFlightingEnabled -eq 1)) { $insider = $kanaal }
    } catch { }
    $snelst = $false
    try { $snelst = ([int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' -ErrorAction Stop).IsContinuousInnovationOptedIn -eq 1) } catch { }
    $def = $null
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        if ($mp.AntivirusEnabled) { $def = [pscustomobject]@{ Versie = [string]$mp.AntivirusSignatureVersion; Datum = $mp.AntivirusSignatureLastUpdated } }
    } catch { }
    [pscustomobject]@{ Id = $null; Meta = $true; Bron = $bron; Overgeslagen = $overgeslagen; Laatst = $laatst; Insider = $insider; Snelst = $snelst; Defender = $def; Aantal = [int]$alle.Count; ZoekLog = ($zoekLog -join ', ') }
}

$script:blokInstalleerWU = {
    param($id, $fase)
    $ErrorActionPreference = 'Stop'
    $u = $global:wuUpdates[$id]
    if (-not $u) { throw 'Deze update is niet meer bekend; zoek opnieuw naar updates.' }
    if (-not $u.EulaAccepted) { $u.AcceptEula() }
    $coll = New-Object -ComObject Microsoft.Update.UpdateColl
    [void]$coll.Add($u)
    if ($fase -eq 'download') {
        $dl = $global:wuSessie.CreateUpdateDownloader()
        $dl.Updates = $coll
        $r = $dl.Download()
        [pscustomobject]@{ Code = [int]$r.ResultCode; HResult = [int]$r.HResult; Herstart = $false }
    } else {
        $in = $global:wuSessie.CreateUpdateInstaller()
        $in.Updates = $coll
        $r = $in.Install()
        [pscustomobject]@{ Code = [int]$r.ResultCode; HResult = [int]$r.HResult; Herstart = [bool]$r.RebootRequired }
    }
}

$script:blokHerstartNodig = {
    try { [bool](New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired } catch { $false }
}

# Alvast de programma's tonen (alleen om te lezen), terwijl Windows Update nog zoekt
function Show-WingetVoorlopig([object[]]$Programmas) {
    $M = $script:modBijwerken
    $M.Extra['Voorlopig'] = $null
    $M.Taken.Clear()
    foreach ($p in $Programmas) {
        New-Taak -Module $M -Groep 'programmas' -Titel $p.Naam -Kolommen @($p.Nu, $p.Nieuw, $(if ($p.Bron) { $p.Bron } else { 'winget' })) `
            -Toelichting "Gevonden met winget. Windows Update zoekt nog; zodra dat klaar is, kun je dit aanvinken.`r`n`r`nId: $($p.Id)`r`nNu: $($p.Nu)`r`nNieuw: $($p.Nieuw)" -Grijs $false
    }
    New-Taak -Module $M -Groep 'windows' -Titel 'Windows Update: zoeken...' -Toelichting 'Windows Update en Microsoft Update worden nog doorzocht. Dat duurt meestal 10 tot 60 seconden.'
    Update-ModuleLijst $M
}

function Start-ZoekenUpdates {
    $M = $script:modBijwerken
    if ($M.Scannen) { return }
    if (-not $script:rsWU) { $script:rsWU = New-Werkruimte }
    if (-not $script:rsWG) { $script:rsWG = New-Werkruimte }
    $M.Scannen = $true
    $M.Extra.Start = Get-Date
    $M.Extra.Groot = $null
    $M.Extra['WG'] = $null
    # Staat de bewaarde uitslag er nog (bij het starten), dan die laten staan tot er iets nieuws is
    if (-not $M.Extra['Voorlopig']) { $M.Taken.Clear(); Update-ModuleLijst $M }
    Write-Log 'Software bijwerken: zoeken naar updates gestart.'
    $M.Extra.ZoekWG = Start-InWerkruimte $script:rsWG $script:blokZoekWinget @((Get-WingetPad))
    $M.Extra.ZoekWU = Start-InWerkruimte $script:rsWU $script:blokZoekWU
    Test-ZoekenUpdates
}

# Wordt elke seconde aangeroepen; maakt de lijst zodra beide zoekacties klaar zijn
function Test-ZoekenUpdates {
    $M = $script:modBijwerken
    if (-not $M.Scannen) { return }
    $wgKlaar = $M.Extra.ZoekWG.Handle.IsCompleted
    $wuKlaar = $M.Extra.ZoekWU.Handle.IsCompleted
    if (-not ($wgKlaar -and $wuKlaar)) {
        # winget is klaar en Windows Update nog niet: de programma's alvast laten zien
        if ($wgKlaar -and -not $M.Extra['WG']) {
            $M.Extra['WG'] = Receive-Werkruimte $M.Extra.ZoekWG
            Show-WingetVoorlopig @($M.Extra['WG'].Uit | Where-Object { $_ -and $_.Id })
        }
        if ($M.InfoLabel) {
            $nog = @()
            if (-not $wgKlaar) { $nog += 'programma''s (winget)' }
            if (-not $wuKlaar) { $nog += 'Windows Update' }
            $M.InfoLabel.Text = 'Zoeken naar updates: {0}... ({1}). Je kunt intussen de andere onderdelen gebruiken.' -f ($nog -join ' en '), (Format-Duur ((Get-Date) - $M.Extra.Start))
            $M.InfoLabel.ForeColor = $script:kPetrol
        }
        return
    }
    $M.Scannen = $false     # meteen, zodat dit maar een keer gebeurt
    $wg = $(if ($M.Extra['WG']) { $M.Extra['WG'] } else { Receive-Werkruimte $M.Extra.ZoekWG })
    $M.Extra['WG'] = $null
    $M.Extra['Voorlopig'] = $null
    $wu = Receive-Werkruimte $M.Extra.ZoekWU
    $M.Taken.Clear()

    # Programma's
    $programmas = @($wg.Uit | Where-Object { $_ -and $_.Id })
    if ($wg.Fout) { Write-Log "winget zoeken: $($wg.Fout)" }
    if ($programmas.Count -eq 0 -and $wg.Fout) {
        New-Taak -Module $M -Groep 'programmas' -Titel 'Alle programma''s bijwerken (winget upgrade --all)' -Kolommen @('', '', 'winget') `
            -Toelichting "De lijst met programma's kon niet worden opgehaald ($($wg.Fout)).`r`n`r`nBitFit kan wel alles in een keer laten bijwerken met winget upgrade --all." `
            -Actie $script:actWinget -Data @{ Alles = $true; Naam = 'alle programma''s'; Nieuw = '' } -Gekozen $true
    }
    $hardnekkigeIds = @()
    foreach ($p in $programmas) {
        $hn = Get-Hardnekkig $p.Id $p.Nieuw
        $isHard = ($hn -and [int]$hn.Keer -ge 2)
        if ($isHard) { $hardnekkigeIds += $p.Id }
        $extra = $(if ($isHard) { "`r`n`r`nDeze update is al eerder mislukt of deed niets ($([int]$hn.Keer) keer). Daarom staat het vinkje uit. Vaak ligt het aan het programma zelf: het werkt zichzelf bij, of het staat er twee keer. Bijwerken vanuit het programma zelf, of eerst de oude versie verwijderen, lost het meestal op." } elseif ($p.Onbekend) { "`r`n`r`nwinget weet niet welke versie er nu staat, dus misschien is deze al actueel. winget installeert dan de nieuwste versie eroverheen; dat kan geen kwaad. Vink uit als je dat niet wilt." } else { '' })
        New-Taak -Module $M -Groep 'programmas' -Titel $p.Naam -Kolommen @($p.Nu, $p.Nieuw, $(if ($p.Bron) { $p.Bron } else { 'winget' })) `
            -Toelichting "Wordt stil bijgewerkt met winget, zonder vensters.`r`n`r`nId: $($p.Id)`r`nBron: $($p.Bron)`r`nNu: $($p.Nu)`r`nNieuw: $($p.Nieuw)`r`n`r`nDraait het programma op dat moment, sluit het dan eerst; anders kan het bijwerken mislukken.$extra" `
            -Actie $script:actWinget -Data @{ Alles = $false; Id = $p.Id; Naam = $p.Naam; Bron = $p.Bron; Nieuw = $p.Nieuw; Nu = $p.Nu; Onbekend = [bool]$p.Onbekend } -Gekozen (-not $isHard)
    }
    $programmas = @($programmas | Where-Object { $_.Id -notin $hardnekkigeIds })

    # Store en Office: BitFit kan niet zien of er updates zijn, alleen erom vragen. De regels staan er
    # altijd, met wanneer het voor het laatst gevraagd is. Minder dan 24 uur geleden: niet aangevinkt.
    $microsoftNodig = $false
    $storeLaatst = Get-LaatstGedaan 'StoreGevraagd'
    New-Taak -Module $M -Groep 'store' -Titel 'Store-apps bijwerken' -Kolommen @(('laatst ' + (Format-Laatst $storeLaatst)), '', 'Store') `
        -Toelichting ("BitFit vraagt de Microsoft Store welke apps een update hebben (zoals onder Bibliotheek > Updates in de Store), laat die bijwerken en wacht tot ze klaar zijn. Daarna staat in de resultaatkolom welke apps zijn bijgewerkt.`r`n`r`nWelke apps het zijn, ziet BitFit pas als dit wordt uitgevoerd; daarom staat deze regel altijd aan.`r`n`r`nLaatst gedaan: {0}." -f (Format-Laatst $storeLaatst)) `
        -Actie $script:actStore -Gekozen (-not $script:storeDezeSessie)   # na uitvoeren pas na een herstart van BitFit weer aangevinkt

    # Microsoft 365 / Office (Klik-en-klaar-versie werkt zichzelf bij)
    $c2r = Join-Path $env:CommonProgramFiles 'microsoft shared\ClickToRun\OfficeC2RClient.exe'
    if (Test-Path -LiteralPath $c2r) {
        $officeLaatst = Get-LaatstGedaan 'OfficeGevraagd'
        $officeRecent = ($officeLaatst -and $officeLaatst -gt (Get-Date).AddHours(-24))
        if (-not $officeRecent) { $microsoftNodig = $true }
        New-Taak -Module $M -Groep 'store' -Titel 'Microsoft 365 / Office laten bijwerken' -Kolommen @((Format-Laatst $officeLaatst), '', 'Office') `
            -Toelichting ("Vraagt Office om te zoeken naar updates en die te installeren. Office doet dat zelf op de achtergrond; BitFit wacht daar niet op. Staat Word, Excel of Outlook open, dan maakt Office de update af zodra je ze sluit; BitFit sluit ze niet geforceerd.`r`n`r`nOffice volgt het updatekanaal dat al is ingesteld; BitFit zet het niet op een bètakanaal.`r`n`r`n{0}" -f (Get-LaatstZin $officeLaatst)) `
            -Actie $script:actOffice -Data @{ Pad = $c2r } -Gekozen (-not $officeRecent)
    }

    # Drivers van de fabrikant: alleen als Dell Command | Update of Lenovo System Update er al op staat
    $fab = Get-FabrikantTool
    if ($fab) {
        $fabLaatst = Get-LaatstGedaan 'FabrikantGevraagd'
        $fabRecent = ($fabLaatst -and $fabLaatst -gt (Get-Date).AddHours(-24))
        New-Taak -Module $M -Groep 'fabrikant' -Titel "Drivers bijwerken met $($fab.Naam)" -Kolommen @(('laatst ' + (Format-Laatst $fabLaatst)), '', $fab.Merk) `
            -Toelichting ("{0} staat al op deze pc. BitFit laat het zoeken naar drivers en software van {1} en die stil installeren, zonder vensters en zonder herstart. Windows Update heeft niet altijd de nieuwste drivers van de fabrikant; dit vult dat aan.`r`n`r`nBIOS- en firmware-updates slaat BitFit over: valt de stroom tijdens zo'n update uit, dan start de pc soms niet meer op. Die doe je zelf in {0}, met de lader aangesloten.`r`n`r`nWelke drivers het zijn, ziet BitFit pas bij het uitvoeren. Dit kan 5 tot 20 minuten duren. Daarna is vaak een herstart nodig.`r`n`r`n{2}`r`nProgramma: {3}" -f $fab.Naam, $fab.Merk, (Get-LaatstZin $fabLaatst), $fab.Pad) `
            -Actie $script:actFabrikant -Data @{ Soort = $fab.Soort; Pad = $fab.Pad; Naam = $fab.Naam } -Gekozen (-not $fabRecent)
    }

    # Windows Update
    $wuMeta = @($wu.Uit | Where-Object { $_ -and $_.Meta } | Select-Object -First 1)
    $wuMeta = $(if ($wuMeta.Count) { $wuMeta[0] } else { $null })
    $wuLijst = @($wu.Uit | Where-Object { $_ -and $_.Id })
    $defNodig = $false
    if ($wuMeta) {
        Write-Log ("Windows Update per bron: {0}" -f $wuMeta.ZoekLog)
        Write-Log ("Windows Update: gezocht via {0}; {1} gevonden, {2} bèta/preview overgeslagen; Windows zocht zelf laatst {3}; Insider: {4}" -f $wuMeta.Bron, $wuMeta.Aantal, @($wuMeta.Overgeslagen).Count, $wuMeta.Laatst, $(if ($wuMeta.Insider) { $wuMeta.Insider } else { 'nee' }))
        foreach ($o in @($wuMeta.Overgeslagen)) { Write-Log "  overgeslagen (bèta/preview): $o" }
        # Defender: definities via Defender zelf, als Windows Update ze niet al aanbiedt
        $d = $wuMeta.Defender
        if ($d -and -not @($wuLijst | Where-Object { $_.Titel -match 'Defender' }).Count) {
            $oud = $(if ($d.Datum) { ((Get-Date) - [datetime]$d.Datum).TotalHours } else { 999 })
            $defNodig = ($oud -ge 12)
            New-Taak -Module $M -Groep 'store' -Titel 'Microsoft Defender-definities bijwerken' -Kolommen @(('van ' + (Format-Laatst $d.Datum)), $d.Versie, 'Defender') `
                -Toelichting ("De virusdefinities zijn van {0:dd-MM-yyyy HH:mm} ({1:N0} uur oud, versie {2}). {3} BitFit laat Defender de nieuwste ophalen, zoals de knop 'Controleren op updates' in Windows-beveiliging." -f $d.Datum, $oud, $d.Versie, $(if ($defNodig) { 'Dat is ouder dan 12 uur, dus deze regel staat aan.' } else { 'Dat is recent genoeg; deze regel staat daarom niet aan.' })) `
                -Actie $script:actDefender -Gekozen $defNodig
        }
        if ($wuMeta.Insider) {
            New-Taak -Module $M -Groep 'zelf' -Titel "Deze pc doet mee aan Windows Insider (kanaal: $($wuMeta.Insider))" -Kolommen @('', '', 'Bèta') `
                -Toelichting "Windows Insider geeft bètaversies van Windows. Windows installeert die zelf; BitFit biedt ze bewust niet aan.`r`n`r`nWil je geen bèta meer: Instellingen > Windows Update > Windows Insider-programma > Stoppen met het ontvangen van preview-builds. Terug naar een gewone versie kan soms pas bij de volgende grote Windows-versie, of met een herinstallatie." `
                -Openen $script:openInstelling -Data @{ Uri = 'ms-settings:windowsinsider' } -OpenenTekst 'Insider-instellingen'
        }
        # Deze tip hoogstens eens per week tonen
        $snelstGetoond = $null
        try { if ($script:instellingen.SnelstGetoond) { $snelstGetoond = [datetime]::Parse([string]$script:instellingen.SnelstGetoond, [Globalization.CultureInfo]::InvariantCulture) } } catch { }
        if ($wuMeta.Snelst -and -not $wuMeta.Insider -and (-not $snelstGetoond -or $snelstGetoond -lt (Get-Date).AddDays(-7))) {
            $script:instellingen['SnelstGetoond'] = (Get-Date).ToString('s'); Save-Instellingen
            New-Taak -Module $M -Groep 'zelf' -Titel "'Krijg de nieuwste updates zodra ze beschikbaar zijn' staat aan" -Kolommen @('', '', 'Windows') `
                -Toelichting "Met deze instelling krijg je nieuwe functies en niet-beveiligingsupdates eerder dan anderen, vaak voordat ze breed getest zijn. Geen bèta, maar wel vroeg.`r`n`r`nWil je alleen updates die al breed zijn uitgerold: zet de schakelaar in Windows Update uit. BitFit verandert dit niet zelf." `
                -Openen $script:openInstelling -Data @{ Uri = 'ms-settings:windowsupdate' } -OpenenTekst 'Windows Update openen'
        }
    }
    $huidig = $(if ($wuLijst.Count) { $wuLijst[0].Huidig } else { '' })
    if ($wu.Fout) {
        Write-Log "Windows Update zoeken: $($wu.Fout)"
        New-Taak -Module $M -Groep 'zelf' -Titel 'Windows Update kon niet zoeken' -Kolommen @('', '', 'Windows') `
            -Toelichting "Fout: $($wu.Fout)`r`n`r`nOpen Windows Update en kijk daar. Zoek daarna eventueel opnieuw met de knop Opnieuw zoeken." `
            -Openen $script:openInstelling -Data @{ Uri = 'ms-settings:windowsupdate' } -OpenenTekst 'Windows Update openen'
    }
    foreach ($u in $wuLijst) {
        $soortTekst = $(if ($u.Driver) { 'Driver' } else { 'Windows' })
        $grootte = $(if ($u.Grootte -gt 0) { Format-Grootte $u.Grootte } else { '' })
        $data = @{ Id = $u.Id; Titel = $u.Titel; Soort = $u.Soort; Uri = 'ms-settings:windowsupdate' }
        switch ($u.Soort) {
            'normaal' {
                $toel = $(if ($u.Driver) { 'Aanbevolen stuurprogramma van Windows Update.' } else { 'Update van Windows Update.' })
                $toel += " Wordt gedownload en geinstalleerd; daarna kan een herstart nodig zijn."
                if ($u.Uitleg) { $toel += "`r`n`r`n$($u.Uitleg)" }
                New-Taak -Module $M -Groep 'windows' -Titel $u.Titel -Kolommen @('', $grootte, $soortTekst) -Toelichting $toel `
                    -Actie $script:actWU -Data $data -Gekozen $true
            }
            'optioneel' {
                $toel = 'Optionele update. Windows installeert deze niet vanzelf. Alleen installeren als je er een reden voor hebt, bijvoorbeeld een probleem met een apparaat.'
                if ($u.Uitleg) { $toel += "`r`n`r`n$($u.Uitleg)" }
                New-Taak -Module $M -Groep 'optioneel' -Titel $u.Titel -Kolommen @('', $grootte, $soortTekst) -Toelichting $toel `
                    -Actie $script:actWU -Data $data -Gekozen $false
            }
            'firmware' {
                New-Taak -Module $M -Groep 'zelf' -Titel $u.Titel -Kolommen @('', $grootte, 'Firmware') `
                    -Toelichting 'Firmware- of BIOS-update. BitFit installeert die niet: een firmware-update heeft een werkende, geladen accu nodig. Installeer hem zelf in Windows Update, met de lader aangesloten.' `
                    -Openen $script:openInstelling -Data $data -OpenenTekst 'Windows Update openen'
            }
            'groot' {
                $script:modBijwerken.Extra.Groot = $u.Titel
                New-Taak -Module $M -Groep 'zelf' -Titel $u.Titel -Kolommen @($huidig, $grootte, 'Nieuwe versie') `
                    -Toelichting 'Grote Windows-update (nieuwe versie van Windows). BitFit start die niet automatisch. Start hem zelf in Windows Update, op een moment dat je de pc een tijd niet nodig hebt.' `
                    -Openen $script:openInstelling -Data $data -OpenenTekst 'Windows Update openen'
            }
        }
    }

    $M.Gescand = $true
    $nGekozen = @(Get-GekozenTaken $M).Count
    $duur = Format-Duur ((Get-Date) - $M.Extra.Start)
    $overTekst = $(if ($wuMeta -and @($wuMeta.Overgeslagen).Count) { " $(@($wuMeta.Overgeslagen).Count) bèta/preview overgeslagen." } else { '' })
    $allesBij = ($programmas.Count -eq 0 -and -not $defNodig -and -not $microsoftNodig -and @($wuLijst | Where-Object { $_.Soort -eq 'normaal' }).Count -eq 0)
    if ($allesBij) {
        New-Taak -Module $M -Groep 'klaar' -Titel ("{0} Alles is bijgewerkt (gecontroleerd om {1:HH:mm})" -f [char]0x2713, (Get-Date)) -Kolommen @('', '', '') -Kleuren @(, @(0, $script:kGroen, $true)) -Grijs $false `
            -Toelichting ("Er zijn geen updates gevonden voor programma's (winget) en Windows ({0}). Store-apps ziet BitFit pas bij het uitvoeren; die regel staat daarom altijd aan.`r`n`r`nOptionele updates en dingen die je zelf moet doen staan hieronder, als die er zijn." -f $(if ($wuMeta) { $wuMeta.Bron } else { 'Windows Update' }))
    }
    $M.Info = $(if ($allesBij) {
        "Alles is bijgewerkt (gezocht om {0:HH:mm} via winget en {3}, duurde {1}).{4} {2}" -f (Get-Date), $duur, $script:taakTekst, $(if ($wuMeta) { $wuMeta.Bron } else { 'Windows Update' }), $overTekst
    } else {
        "{0} programma('s), {1} Windows-update(s){5} gevonden (gezocht om {2:HH:mm}, duurde {3}).{6} {4}" -f $programmas.Count, @($wuLijst | Where-Object { $_.Soort -in 'normaal', 'optioneel' }).Count, (Get-Date), $duur, $script:taakTekst, $(if ($defNodig) { ' en verouderde Defender-definities' } else { '' }), $overTekst
    })
    Write-Log "Software bijwerken: $($M.Info)"
    Write-Opstart 'zoeken naar updates'
    Update-ModuleLijst $M
    if ($M.InfoLabel) { $M.InfoLabel.Text = $M.Info; $M.InfoLabel.ForeColor = $script:kGrijs }
    Save-Momentopname $M
}

# --- acties
function Get-WingetPad {
    $c = Get-Command winget.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { return $c.Source }
    $p = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    if (Test-Path -LiteralPath $p) { return $p }
    return $null
}

function Get-SchoneRegel([string]$Regel) {
    $r = ("$Regel" -split "`r")[-1].TrimEnd()
    if ($r.Trim() -eq '' -or $r.Trim() -match '^[-\\|/]+$' -or $r -match '[█▒]') { return $null }
    return $r.Trim()
}

# Draait het programma dat bijgewerkt wordt nog (vaak onzichtbaar bij de klok)? Dan eerst netjes
# sluiten; anders mislukt het bijwerken. Programma's met een open venster krijgen het verzoek
# om te sluiten (zoals op het kruisje klikken) en worden nooit geforceerd: daar kan werk in staan.
# Wat alleen op de achtergrond draaide, start BitFit na het bijwerken weer.
function Get-ProgrammaMap([string]$Naam) {
    $sleutels = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*')
    $hit = @(Get-ItemProperty $sleutels -ErrorAction SilentlyContinue | Where-Object { [string]$_.DisplayName -eq $Naam }) +
           @(Get-ItemProperty $sleutels -ErrorAction SilentlyContinue | Where-Object { [string]$_.DisplayName -like "$Naam*" })
    foreach ($h in $hit) {
        $kandidaten = @([string]$h.InstallLocation,
            ([string]$h.DisplayIcon -replace '"', '' -replace ',\s*-?\d+$', ''),
            ([regex]::Match([string]$h.UninstallString, '"([^"]+)"').Groups[1].Value))
        foreach ($k in $kandidaten) {
            if (-not $k) { continue }
            $m = $(if (Test-Path -LiteralPath $k -PathType Leaf) { Split-Path -Parent $k } else { $k })
            $m = $m.TrimEnd('\')
            if (-not (Test-Path -LiteralPath $m -PathType Container)) { continue }
            # Nooit te algemene mappen (zoals Program Files zelf of de Windows-map)
            $algemeen = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:windir, $env:LOCALAPPDATA, $env:APPDATA, $env:ProgramData, "$env:LOCALAPPDATA\Programs", $env:USERPROFILE) | Where-Object { $_ }
            if ($m -in $algemeen -or ($m -split '\\').Count -lt 3 -or $m -like "$env:windir*") { continue }
            return $m
        }
    }
    return $null
}

function Stop-ProgrammaVoorUpdate([string]$Naam) {
    $herstart = @()
    $uit = [pscustomobject]@{ Exes = @(); Services = @() }
    $map = Get-ProgrammaMap $Naam
    if (-not $map) { Write-Log "    Map van $Naam niet gevonden; niets gesloten."; return $uit }
    $eigen = @($PID)
    # Services uit de map van het programma (zoals de GOG Galaxy-service) netjes stoppen en straks weer starten
    try {
        foreach ($sv in @(Get-CimInstance Win32_Service -ErrorAction Stop | Where-Object { $_.State -eq 'Running' -and ([string]$_.PathName -replace '"', '') -like "$map\*" })) {
            try { Stop-Service -Name $sv.Name -Force -ErrorAction Stop; $uit.Services += [string]$sv.Name; Write-Log "    Service gestopt: $($sv.DisplayName)" } catch { Write-Log "    Service $($sv.Name) stoppen lukte niet: $($_.Exception.Message)" }
        }
        $eigen += @(Get-CimInstance Win32_Service -Filter 'ProcessId > 0' -ErrorAction Stop | ForEach-Object { [int]$_.ProcessId })
    } catch { }
    $procs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        try { $_.Id -notin $eigen -and $_.Path -and $_.Path.StartsWith($map + '\', [StringComparison]::OrdinalIgnoreCase) } catch { $false } })
    if (-not $procs.Count) { return $uit }
    Write-Log "    Nog actief in $($map): $((@($procs | ForEach-Object { $_.ProcessName }) | Select-Object -Unique) -join ', ')"
    foreach ($p in $procs) {
        try {
            if ($p.MainWindowHandle -ne [IntPtr]::Zero) {
                Set-Status "$($p.ProcessName) vragen om te sluiten..."
                [void]$p.CloseMainWindow()
            } else {
                # Alleen op de achtergrond (bijvoorbeeld bij de klok): stoppen en straks weer starten
                if ($p.Path -notin $herstart) { $herstart += $p.Path }
                Stop-Process -Id $p.Id -Force -ErrorAction Stop
                Write-Log "    Gestopt (achtergrond): $($p.ProcessName)"
            }
        } catch { }
    }
    $eind = (Get-Date).AddSeconds(10)
    while ((Get-Date) -lt $eind -and @($procs | Where-Object { -not $_.HasExited }).Count) { Wait-Even 0.5; foreach ($p in $procs) { try { $p.Refresh() } catch { } } }
    $open = @($procs | Where-Object { -not $_.HasExited })
    if ($open.Count) { Write-Log "    Nog open (niet geforceerd, er kan werk in staan): $((@($open | ForEach-Object { $_.ProcessName }) | Select-Object -Unique) -join ', ')" }
    $uit.Exes = $herstart
    return $uit
}

# Versies van een programma zoals Windows ze kent (Apps en onderdelen), om te zien of er twee naast elkaar staan
function Get-ArpVersies([string]$Naam) {
    $sleutels = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*')
    $kort = ($Naam -replace '\s+\d+(\.\d+)*$', '')
    @(Get-ItemProperty $sleutels -ErrorAction SilentlyContinue | Where-Object { [string]$_.DisplayName -like "$kort*" } |
        ForEach-Object { "$($_.DisplayName) $($_.DisplayVersion)".Trim() } | Select-Object -Unique)
}

# Updates die steeds mislukken of niets doen: onthouden, zodat ze niet elke keer weer aangevinkt staan
function Get-Hardnekkig([string]$Id, [string]$Nieuw) {
    try {
        $h = $script:instellingen['Hardnekkig']
        if (-not $h) { return $null }
        $w = $(if ($h -is [hashtable]) { $h[$Id] } else { $p = $h.PSObject.Properties[$Id]; if ($p) { $p.Value } else { $null } })
        if ($w -and [string]$w.Nieuw -eq $Nieuw) { return $w }
    } catch { }
    return $null
}
function Add-Hardnekkig([string]$Id, [string]$Nieuw, [bool]$Meteen) {
    $h = @{}
    try { $oud = $script:instellingen['Hardnekkig']; if ($oud -is [hashtable]) { $h = $oud } elseif ($oud) { foreach ($p in $oud.PSObject.Properties) { $h[$p.Name] = $p.Value } } } catch { }
    $vorig = $h[$Id]
    $keer = $(if ($vorig -and [string]$vorig.Nieuw -eq $Nieuw) { [int]$vorig.Keer + 1 } else { 1 })
    if ($Meteen) { $keer = [Math]::Max($keer, 2) }
    $h[$Id] = [pscustomobject]@{ Nieuw = $Nieuw; Keer = $keer }
    $script:instellingen['Hardnekkig'] = $h
    Save-Instellingen
}

# Uit de uitvoer van winget halen welke programma's mislukten, met de foutcode van hun installatieprogramma.
# winget meldt per programma eerst "(1/3) Found Naam [Id] Version x" (of in het Nederlands "Gevonden ...")
# en bij een fout "Installer failed with exit code: 1603".
function Get-WingetMislukt([string[]]$Uitvoer) {
    $lijst = @()
    $naam = $null; $id = $null
    foreach ($r in $Uitvoer) {
        $m = [regex]::Match($r, '^(?:\(\d+/\d+\)\s*)?(?:Found|Gevonden)\s+(.+?)\s*\[([^\]\s]+)\]')
        if ($m.Success) { $naam = $m.Groups[1].Value.Trim(); $id = $m.Groups[2].Value; continue }
        $f = [regex]::Match($r, '(?:exit code|afsluitcode|foutcode)\D*?(-?\d{1,10})\s*$')
        if ($f.Success -and ($r -match 'fail|mislukt|fout')) {
            $c = [int64]$f.Groups[1].Value
            if ($c -lt 0) { $c += 4294967296 }
            $lijst += [pscustomobject]@{ Naam = $naam; Id = $id; Code = $c; Uitleg = (Get-InstallerUitleg $c) }
        }
    }
    return $lijst
}
# De meest voorkomende foutcodes van installatieprogramma's (MSI en enkele bekende)
function Get-InstallerUitleg([int64]$Code) {
    switch ($Code) {
        1602 { return 'geannuleerd' }
        1603 { return 'het installatieprogramma liep vast; vaak draait het programma nog' }
        1618 { return 'er liep al een andere installatie' }
        1619 { return 'het installatiebestand kon niet worden geopend' }
        1638 { return 'er staat al een andere versie van dit programma' }
        1641 { return 'gelukt; Windows wordt opnieuw opgestart' }
        3010 { return 'gelukt; Windows moet opnieuw opstarten' }
        default { return '' }
    }
}

$script:actWinget = {
    param($d)
    $wg = Get-WingetPad
    if (-not $wg) { throw 'winget is niet gevonden op deze pc.' }
    if ($d.Alles) {
        $arg = 'upgrade --all --silent --accept-source-agreements --accept-package-agreements --disable-interactivity'
    } else {
        $arg = "upgrade --id `"$($d.Id)`" --exact --silent --accept-source-agreements --accept-package-agreements --disable-interactivity"
        if ($d.Bron) { $arg += " --source $($d.Bron)" }
        if ($d.Onbekend) { $arg += ' --include-unknown' }
    }
    $gestopt = [pscustomobject]@{ Exes = @(); Services = @() }
    if (-not $d.Alles) { try { $gestopt = Stop-ProgrammaVoorUpdate $d.Naam } catch { Write-Log "    Programma sluiten: $($_.Exception.Message)" } }
    $uitBestand = Join-Path $env:TEMP ('bitfit-winget-{0}.txt' -f ([guid]::NewGuid().ToString('N').Substring(0, 8)))
    Set-Status 'winget starten...'
    $p = Start-Process -FilePath $wg -ArgumentList $arg -WindowStyle Hidden -PassThru -RedirectStandardOutput $uitBestand
    [void]$p.Handle
    $volgende = Get-Date
    while (-not $p.HasExited) {
        Wait-Even 0.3
        if ((Get-Date) -ge $volgende -and (Test-Path -LiteralPath $uitBestand)) {
            $volgende = (Get-Date).AddSeconds(1)
            try {
                $laatste = @(Get-Content -LiteralPath $uitBestand -Tail 5 -Encoding UTF8 -ErrorAction Stop | ForEach-Object { Get-SchoneRegel $_ } | Where-Object { $_ })
                if ($laatste.Count) { Set-Status $laatste[-1] }
            } catch { }
        }
    }
    $code = $p.ExitCode
    # Wat op de achtergrond draaide weer starten (als het bestand er na het bijwerken nog is)
    foreach ($sv in @($gestopt.Services)) { try { Start-Service -Name $sv -ErrorAction Stop; Write-Log "    Service weer gestart: $sv" } catch { } }
    foreach ($exe in @($gestopt.Exes)) {
        # Via Verkenner starten, zodat het weer als gewone gebruiker draait (niet als beheerder, zoals BitFit)
        if (Test-Path -LiteralPath $exe) { try { Start-Process -FilePath explorer.exe -ArgumentList "`"$exe`"" -ErrorAction Stop; Write-Log "    Weer gestart: $(Split-Path -Leaf $exe)" } catch { } }
    }
    $uitvoer = @()
    if (Test-Path -LiteralPath $uitBestand) {
        foreach ($r in Get-Content -LiteralPath $uitBestand -Encoding UTF8 -ErrorAction SilentlyContinue) {
            $s = Get-SchoneRegel $r
            if ($s) { Write-Log "    $s"; $uitvoer += $s }
        }
        Remove-Item -LiteralPath $uitBestand -Force -ErrorAction SilentlyContinue
    }
    if ($code -eq -1978335189) { return 'Geen update meer nodig.' }
    if ($code -ne 0) {
        # Begrijpelijke uitleg bij de meest voorkomende foutcodes van winget
        $hex = '0x{0:X8}' -f $code
        $uitleg = switch ($hex) {
            '0x8A150006' { 'Het installatieprogramma van het programma zelf gaf een fout. Meestal draait het programma nog (kijk ook rechtsonder bij de klok); sluit het en probeer opnieuw.' }
            '0x8A150101' { 'Het programma draait nog. Sluit het (kijk ook rechtsonder bij de klok) en probeer opnieuw.' }
            '0x8A150103' { 'Een bestand van het programma is in gebruik. Sluit het programma en probeer opnieuw.' }
            '0x8A150102' { 'Er loopt al een andere installatie. Probeer het later opnieuw.' }
            '0x8A150105' { 'De schijf is vol.' }
            '0x8A150107' { 'Geen internetverbinding tijdens het downloaden.' }
            '0x8A150109' { 'Gelukt, maar Windows moet opnieuw opstarten om het af te maken.' }
            '0x8A15010A' { 'Windows moet eerst opnieuw opstarten; probeer het daarna opnieuw.' }
            '0x8A150011' { 'Het gedownloade bestand klopt niet met wat winget verwacht (controlegetal). Meestal is de maker net een nieuwe versie aan het uitbrengen; probeer het later opnieuw.' }
            '0x8A15002C' { 'Niet elk programma kon worden bijgewerkt; de andere wel.' }
            default { '' }
        }
        $mislukt = @(Get-WingetMislukt $uitvoer)
        if ($d.Id) { Add-Hardnekkig $d.Id $d.Nieuw $false }
        $tekst = "winget gaf foutcode $hex."
        if ($uitleg) { $tekst += " $uitleg" }
        if ($mislukt.Count) {
            # Per programma: welk installatieprogramma faalde, met de code zoals de maker die gebruikt (hex)
            $delen = foreach ($x in $mislukt) {
                $wie = $(if ($x.Naam) { $x.Naam } elseif ($d.Naam) { $d.Naam } else { 'een programma' })
                $c = $(if ($x.Code -gt 65535) { '0x{0:X8}' -f $x.Code } else { [string]$x.Code })
                "$wie (installatieprogramma gaf foutcode $c$(if ($x.Uitleg) { ': ' + $x.Uitleg }))"
            }
            $tekst += ' Mislukt: ' + ($delen -join '; ') + '.'
            if (-not ($mislukt | Where-Object { $_.Uitleg })) { $tekst += ' Sluit het programma en probeer het opnieuw; lukt dat niet, werk het dan bij via het programma zelf of de website van de maker.' }
        } else {
            $reden = @($uitvoer | Where-Object { $_ -match 'exit code|afsluitcode|failed|mislukt|error|fout' } | Select-Object -Last 1)
            if ($reden.Count) { $tekst += " (winget: $($reden[0]))" }
        }
        throw $tekst
    }
    if ($d.Alles) { return 'winget is klaar.' }

    # Controleren of de versie echt veranderd is: sommige installatieprogramma's melden succes,
    # maar zetten de nieuwe versie naast de oude of veranderen niets.
    try {
        $na = Invoke-OpAchtergrond -MaxMinuten 2 -Argumenten @($d.Id) -Blok {
            Import-Module Microsoft.WinGet.Client -ErrorAction Stop
            $x = @(Get-WinGetPackage -Id $args[0] -MatchOption Equals -ErrorAction Stop | Select-Object -First 1)
            if ($x.Count) { [string]$x[0].InstalledVersion } else { '' }
        }
        $na = [string](@($na)[0])
        $nietVeranderd = ($na -and $d.Nu -and $d.Nu -ne 'onbekend' -and $na -eq $d.Nu)
        $onzichtbaar = ($na -eq 'Unknown')
        if ($nietVeranderd -or $onzichtbaar) {
            Add-Hardnekkig $d.Id $d.Nieuw $true
            $arp = @(Get-ArpVersies $d.Naam)
            $inWindows = $(if ($arp.Count) { " Windows kent: $($arp -join '; ')." } else { '' })
            $begin = $(if ($onzichtbaar) { 'winget meldde dat het gelukt is, maar kan daarna niet zien welke versie er staat.' } else { "winget meldde dat het gelukt is, maar er staat nog steeds versie $na." })
            throw "$begin$inWindows Staat het programma er twee keer, verwijder dan de oude versie bij Software verwijderen. BitFit vinkt deze update niet meer vanzelf aan zolang winget dezelfde versie aanbiedt."
        }
        if ($na) { return "Bijgewerkt naar $na." }
    } catch {
        if ($_.Exception.Message -like 'winget meldde*') { throw }
        Write-Log "    Versie na het bijwerken niet te controleren: $($_.Exception.Message)"
    }
    return "Bijgewerkt naar $($d.Nieuw)."
}

# Wanneer is iets voor het laatst gedaan? (of $null)
function Get-LaatstGedaan([string]$Sleutel) {
    try { $w = [string]$script:instellingen[$Sleutel]; if ($w) { return [datetime]::Parse($w, [Globalization.CultureInfo]::InvariantCulture) } } catch { }
    return $null
}
function Format-Laatst($Tijd) {
    if (-not $Tijd) { return 'nog nooit' }
    $t = [datetime]$Tijd
    if ($t.Date -eq (Get-Date).Date) { return ('vandaag {0:HH:mm}' -f $t) }
    if ($t.Date -eq (Get-Date).Date.AddDays(-1)) { return ('gisteren {0:HH:mm}' -f $t) }
    return ('{0:dd-MM HH:mm}' -f $t)
}
function Get-LaatstZin($Tijd) {
    if (-not $Tijd) { return 'BitFit heeft dit op deze pc nog niet eerder gevraagd.' }
    $zin = "Laatst gevraagd: $(Format-Laatst $Tijd)."
    if ([datetime]$Tijd -gt (Get-Date).AddHours(-24)) { $zin += ' Dat is minder dan 24 uur geleden, daarom staat deze regel niet aan. Aanvinken mag altijd.' }
    return $zin
}

# Geeft de tijd terug als iets minder dan 24 uur geleden is gedaan.
function Get-RecentGedaan([string]$Sleutel) {
    try {
        $w = [string]$script:instellingen[$Sleutel]
        if (-not $w) { return $null }
        $t = [datetime]::Parse($w, [Globalization.CultureInfo]::InvariantCulture)
        if ($t -gt (Get-Date).AddHours(-24)) { return $t }
    } catch { }
    return $null
}
function Set-Gedaan([string]$Sleutel) { $script:instellingen[$Sleutel] = (Get-Date).ToString('s'); Save-Instellingen }

# --- drivers van de fabrikant. BitFit installeert deze programma's niet; het gebruikt ze alleen als ze er al staan.
function Get-FabrikantTool {
    $pf = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramW6432) | Where-Object { $_ } | Select-Object -Unique
    foreach ($p in $pf) {
        $dell = Join-Path $p 'Dell'
        if (Test-Path -LiteralPath $dell) {
            # Dell Command | Update, en Dell/Alienware Update als die dezelfde dcu-cli.exe meebrengen
            $exe = @(Get-ChildItem -LiteralPath $dell -Filter 'dcu-cli.exe' -Recurse -Depth 2 -ErrorAction SilentlyContinue | Select-Object -First 1)
            if ($exe.Count) {
                $naam = $(if ($exe[0].DirectoryName -match 'Alienware') { 'Alienware Update' } elseif ($exe[0].DirectoryName -match 'CommandUpdate') { 'Dell Command | Update' } else { 'Dell Update' })
                return [pscustomobject]@{ Soort = 'dell'; Merk = 'Dell'; Naam = $naam; Pad = $exe[0].FullName }
            }
        }
    }
    foreach ($p in $pf) {
        $exe = Join-Path $p 'Lenovo\System Update\tvsu.exe'
        if (Test-Path -LiteralPath $exe) { return [pscustomobject]@{ Soort = 'lenovo'; Merk = 'Lenovo'; Naam = 'Lenovo System Update'; Pad = $exe } }
    }
    return $null
}

# Afsluitcodes van dcu-cli.exe volgens de handleiding van Dell Command | Update 4/5 (niet op elke versie getest)
$script:dellCodes = @{
    0 = 'klaar'; 1 = 'klaar, herstart nodig'; 2 = 'onbekende fout in Dell Command | Update'; 3 = 'dit is geen Dell-pc'
    4 = 'geen beheerdersrechten'; 5 = 'er wacht nog een herstart van een eerdere update'; 6 = 'Dell Command | Update draait al'
    7 = 'dit model wordt niet ondersteund'; 500 = 'geen updates gevonden'; 501 = 'fout bij het zoeken naar updates'
    502 = 'afgebroken'; 503 = 'downloaden mislukt'
}

$script:blokFabrikant = {
    param($soort, $pad, $log)
    $ErrorActionPreference = 'Stop'
    if ($soort -eq 'dell') {
        # Alleen drivers, programma's en overige; BIOS en firmware niet. BitLocker wordt gepauzeerd voor het geval
        # een oudere versie het filter negeert en toch een BIOS-update meeneemt.
        $arg = "/applyUpdates -updateType=driver,application,others -reboot=disable -autoSuspendBitLocker=enable -outputLog=`"$log`""
    } else {
        # R = kritiek en aanbevolen (geen optionele). Herstarttype 3 = 'herstart nodig' maar herstart niet zelf.
        # Pakketten die zelf herstarten of uitschakelen (1, 4) en BIOS/firmware (5) slaat BitFit over.
        $arg = '/CM -search R -action INSTALL -includerebootpackages 3 -noreboot -noicon -nolicense'
    }
    $p = Start-Process -FilePath $pad -ArgumentList $arg -WindowStyle Hidden -Wait -PassThru
    # Lenovo geeft het werk door aan Tvsukernel.exe; wacht tot die ook klaar is
    while (Get-Process -Name 'Tvsukernel' -ErrorAction SilentlyContinue) { Start-Sleep -Seconds 3 }
    $regels = @()
    if ($log -and (Test-Path -LiteralPath $log)) { $regels = @(Get-Content -LiteralPath $log -Tail 25 -ErrorAction SilentlyContinue) }
    [pscustomobject]@{ Code = [int]$p.ExitCode; Regels = $regels }
}

$script:actFabrikant = {
    param($d)
    Set-Status "$($d.Naam) zoekt en installeert drivers. Dat kan 5 tot 20 minuten duren..."
    $log = $(if ($d.Soort -eq 'dell') { Join-Path $env:TEMP ("BitFit-dell-{0:yyyyMMdd-HHmmss}.log" -f (Get-Date)) } else { '' })
    $uit = @(Invoke-OpAchtergrond -MaxMinuten 45 -Stopbaar -Blok $script:blokFabrikant -Argumenten @($d.Soort, $d.Pad, $log))
    $r = @($uit | Where-Object { $_ -and $_.PSObject.Properties['Code'] } | Select-Object -Last 1)
    if (-not $r.Count) { throw "$($d.Naam) gaf geen antwoord." }
    $r = $r[0]
    foreach ($regel in @($r.Regels)) { if ("$regel".Trim()) { Write-Log "    $($d.Naam): $regel" } }
    if ($log) { Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue }
    Set-Gedaan 'FabrikantGevraagd'
    if ($d.Soort -eq 'dell') {
        $uitleg = $(if ($script:dellCodes.ContainsKey($r.Code)) { $script:dellCodes[$r.Code] } else { "afsluitcode $($r.Code)" })
        if ($r.Code -in 1, 5) { $script:herstartNodig = $true; $script:herstartReden.Add($d.Naam) }
        if ($r.Code -notin 0, 1, 5, 500) { throw "$($d.Naam): $uitleg (code $($r.Code))." }
        return "$($uitleg.Substring(0,1).ToUpper())$($uitleg.Substring(1))."
    }
    # Lenovo geeft geen bruikbare afsluitcode; of er iets is geinstalleerd, zie je aan een wachtende herstart
    $wacht = $false
    foreach ($k in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')) { if (Test-Path -LiteralPath $k) { $wacht = $true } }
    try { if ((Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction Stop).PendingFileRenameOperations) { $wacht = $true } } catch { }
    if ($wacht) { $script:herstartNodig = $true; $script:herstartReden.Add($d.Naam); return 'Klaar; herstart nodig om de nieuwe drivers te gebruiken.' }
    "Klaar (afsluitcode $($r.Code)). Details staan in Lenovo System Update zelf."
}

# Store-apps bijwerken via de Store zelf (AppInstallManager, dezelfde route als Bibliotheek > Updates).
# Lukt dat niet, dan valt BitFit terug op het oude verzoek aan de Store (zonder wachten).
$script:blokStore = {
    $ErrorActionPreference = 'Stop'
    $null = [System.Reflection.Assembly]::LoadWithPartialName('System.Runtime.WindowsRuntime')
    $type = $null
    foreach ($asm in @('Windows.ApplicationModel.Store.Preview', 'Windows.ApplicationModel', 'Windows.Foundation.UniversalApiContract')) {
        try { $type = [Type]::GetType("Windows.ApplicationModel.Store.Preview.InstallControl.AppInstallManager, $asm, ContentType=WindowsRuntime"); if ($type) { break } } catch { }
    }
    $log = New-Object System.Collections.Generic.List[string]
    if (-not $type) { throw 'De Store-koppeling van Windows is niet beschikbaar (type niet gevonden).' }
    $log.Add("Store-koppeling geladen uit $($type.Assembly.GetName().Name).")
    $alsTaak = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
    function Wacht($Op, [Type]$Soort, [int]$Sec) {
        $t = $alsTaak.MakeGenericMethod($Soort).Invoke($null, @($Op))
        if (-not $t.Wait($Sec * 1000)) { throw 'De Store reageert niet.' }
        return $t.Result
    }
    $itemType = [Type]::GetType('Windows.ApplicationModel.Store.Preview.InstallControl.AppInstallItem, ' + $type.Assembly.FullName)
    $lijstType = [Type]::GetType('System.Collections.Generic.IReadOnlyList`1').MakeGenericType($itemType)
    $mgr = [Activator]::CreateInstance($type)
    $items = @(Wacht ($mgr.SearchForAllUpdatesAsync()) $lijstType 180)
    $log.Add("Store meldt $($items.Count) update(s): " + ((@($items | ForEach-Object { "$($_.PackageFamilyName) [$($_.GetCurrentStatus().InstallState)]" })) -join '; '))
    if (-not $items.Count) { return [pscustomobject]@{ Tekst = 'Geen updates gevonden door de Store.'; Log = $log.ToArray() } }
    # Updates die nog niet lopen, zelf starten
    foreach ($i in $items) {
        try {
            $st = [string]$i.GetCurrentStatus().InstallState
            if ($st -in 'Paused', 'ReadyToDownload', 'Canceled', 'Pending') {
                [void](Wacht ($mgr.UpdateAppByPackageFamilyNameAsync($i.PackageFamilyName, '', $false)) $itemType 60)
                $log.Add("Gestart: $($i.PackageFamilyName) (was $st)")
            }
        } catch { $log.Add("Starten van $($i.PackageFamilyName) lukte niet: $($_.Exception.Message)") }
    }
    # Wachten tot alles klaar is: hoogstens 20 minuten, en niet langer dan 3 minuten zonder voortgang
    $eind = (Get-Date).AddMinutes(20)
    $vorige = ''; $stilSinds = Get-Date
    do {
        Start-Sleep -Seconds 3
        $bezig = @($items | Where-Object { [string]$_.GetCurrentStatus().InstallState -notin 'Completed', 'Error', 'Canceled' })
        $stand = (@($items | ForEach-Object { $s = $_.GetCurrentStatus(); "$($s.InstallState)$([int]$s.PercentComplete)" }) -join '|')
        if ($stand -ne $vorige) { $vorige = $stand; $stilSinds = Get-Date }
    } while ($bezig.Count -and (Get-Date) -lt $eind -and ((Get-Date) - $stilSinds).TotalMinutes -lt 3)
    $namen = @{}
    try { foreach ($a in Get-AppxPackage -ErrorAction Stop) { $namen[[string]$a.PackageFamilyName] = [string]$a.Name } } catch { }
    $ok = @(); $fout = @(); $nog = @()
    foreach ($i in $items) {
        $naam = $(if ($namen[[string]$i.PackageFamilyName]) { $namen[[string]$i.PackageFamilyName] } else { ([string]$i.PackageFamilyName -split '_')[0] })
        $naam = ($naam -replace '^[0-9A-F]{8}\.|^Microsoft\.', '')
        switch ([string]$i.GetCurrentStatus().InstallState) {
            'Completed' { $ok += $naam }
            'Error'     { $fout += $naam }
            'Canceled'  { $fout += $naam }
            default     { $nog += $naam }
        }
    }
    $r = "$($ok.Count) van $($items.Count) Store-app(s) bijgewerkt"
    if ($ok.Count) { $r += ': ' + ($ok -join ', ') }
    if ($fout.Count) { $r += ". Mislukt: $($fout -join ', ')" }
    if ($nog.Count) { $r += ". Nog bezig (de Store maakt het af): $($nog -join ', ')" }
    $log.Add('Eindstand: ' + ((@($items | ForEach-Object { $s = $_.GetCurrentStatus(); "$($_.PackageFamilyName) [$($s.InstallState) $([int]$s.PercentComplete)% $($s.ErrorCode)]" })) -join '; '))
    return [pscustomobject]@{ Tekst = "$r."; Log = $log.ToArray() }
}

$script:actStore = {
    param($d)
    Set-Status 'De Store zoekt en installeert updates. Dat kan een paar minuten duren...'
    $res = $null
    try {
        $uit = @(Invoke-OpAchtergrond -MaxMinuten 25 -Blok $script:blokStore)
        $obj = @($uit | Where-Object { $_ -and $_.PSObject.Properties['Tekst'] } | Select-Object -Last 1)
        if ($obj.Count) {
            foreach ($regel in @($obj[0].Log)) { Write-Log "    Store: $regel" }
            $res = $obj[0].Tekst
        } else { $res = ($uit -join ' ') }
    } catch {
        Write-Log "Store-apps via de Store-koppeling: $($_.Exception.Message). Terugvallen op verzoek aan de Store."
        Invoke-OpAchtergrond -MaxMinuten 10 -Blok {
            Get-CimInstance -Namespace 'Root\cimv2\mdm\dmmap' -ClassName 'MDM_EnterpriseModernAppManagement_AppManagement01' -ErrorAction Stop |
                Invoke-CimMethod -MethodName UpdateScanMethod -ErrorAction Stop | Out-Null
        } | Out-Null
        $res = 'Gevraagd aan de Store; die werkt de apps op de achtergrond bij.'
    }
    Set-Gedaan 'StoreGevraagd'
    $script:storeDezeSessie = $true
    (@($res) -join ' ').Trim()
}

$script:actOffice = {
    param($d)
    Start-Process -FilePath $d.Pad -ArgumentList '/update user displaylevel=false forceappshutdown=false' -WindowStyle Hidden -ErrorAction Stop
    Set-Gedaan 'OfficeGevraagd'
    'Gestart; Office werkt zichzelf op de achtergrond bij.'
}

$script:actDefender = {
    param($d)
    Invoke-OpAchtergrond -MaxMinuten 5 -Blok { Update-MpSignature -ErrorAction Stop } | Out-Null
    $v = $null
    try { $v = (Get-MpComputerStatus -ErrorAction Stop).AntivirusSignatureVersion } catch { }
    $(if ($v) { "Bijgewerkt naar versie $v." } else { 'Bijgewerkt.' })
}

$script:actWU = {
    param($d)
    Set-Status 'Downloaden...'
    $r = Invoke-InWerkruimte $script:rsWU $script:blokInstalleerWU @($d.Id, 'download')
    if ($r.Fout -and -not $r.Uit.Count) { throw "Downloaden mislukt: $($r.Fout)" }
    $uit = $r.Uit[0]
    if ($uit.Code -ne 2 -and $uit.Code -ne 3) { throw ('Downloaden {0} (0x{1:X8})' -f $script:wuCodes[[int]$uit.Code], $uit.HResult) }
    Set-Status 'Installeren...'
    $r = Invoke-InWerkruimte $script:rsWU $script:blokInstalleerWU @($d.Id, 'install')
    if ($r.Fout -and -not $r.Uit.Count) { throw "Installeren mislukt: $($r.Fout)" }
    $uit = $r.Uit[0]
    if ($uit.Herstart) { $script:herstartNodig = $true; $script:herstartReden.Add('Windows Update') }
    if ($uit.Code -ne 2 -and $uit.Code -ne 3) { throw ('Installeren {0} (0x{1:X8})' -f $script:wuCodes[[int]$uit.Code], $uit.HResult) }
    $tekst = 'Geinstalleerd'
    if ($uit.Code -eq 3) { $tekst += ' (met fouten)' }
    if ($uit.Herstart) { $tekst += '; herstart nodig' }
    "$tekst."
}

$script:modBijwerken.Na = {
    param($taken)
    if ($script:rsWU) {
        Set-Status 'Controleren of een herstart nodig is...'
        $r = Invoke-InWerkruimte $script:rsWU $script:blokHerstartNodig
        if ($r.Uit.Count -and $r.Uit[0]) {
            if (-not $script:herstartNodig) { $script:herstartReden.Add('Windows Update') }
            $script:herstartNodig = $true
        }
    }
    if ($script:stil -and $script:modBijwerken.Extra.Groot) {
        Write-Log "Grote update beschikbaar: $($script:modBijwerken.Extra.Groot). Windows Update wordt geopend."
        Start-Process explorer.exe 'ms-settings:windowsupdate'
    }
}

# --- Snel starten: zonder UAC-vraag. Een geplande taak met hoogste rechten start BitFit; de snelkoppelingen
# starten die taak (schtasks /run). Uit te zetten via Meer > Starten zonder UAC-vraag.
$script:snelStartTaak = 'BitFit - starten'
function Get-BitFitSnelkoppelingen {
    $lijst = @((Join-Path ([Environment]::GetFolderPath('Desktop')) 'BitFit.lnk'), (Join-Path ([Environment]::GetFolderPath('Programs')) 'BitFit.lnk'),
        (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar\BitFit.lnk'))
    @($lijst | Where-Object { Test-Path -LiteralPath $_ })
}
function Set-SnelkoppelingBeheerder([string]$Pad, [bool]$Aan) {
    # Byte 0x15, bit 0x20 = 'Als administrator uitvoeren'
    $b = [IO.File]::ReadAllBytes($Pad)
    if ($Aan) { $b[0x15] = $b[0x15] -bor 0x20 } else { $b[0x15] = $b[0x15] -band 0xDF }
    [IO.File]::WriteAllBytes($Pad, $b)
}
function Update-SnelStart {
    if (-not $script:isAdmin -or $script:stil) { return }
    $aan = ($script:instellingen['SnelStart'] -ne $false)
    $bitfit = Join-Path $script:map 'BitFit.ps1'
    $schtasks = Join-Path $env:windir 'System32\schtasks.exe'
    $shell = New-Object -ComObject WScript.Shell
    try {
        if ($aan) {
            $argumenten = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$bitfit`""
            $taak = Get-ScheduledTask -TaskName $script:snelStartTaak -ErrorAction SilentlyContinue
            $goed = $taak -and @($taak.Actions)[0].Execute -eq $script:psExe -and @($taak.Actions)[0].Arguments -eq $argumenten
            if (-not $goed) {
                if ($taak) { Unregister-ScheduledTask -TaskName $script:snelStartTaak -Confirm:$false -ErrorAction SilentlyContinue }
                $actie  = New-ScheduledTaskAction -Execute $script:psExe -Argument $argumenten -WorkingDirectory $script:map
                $wie    = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Highest
                $regels = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan) -MultipleInstances Parallel
                Register-ScheduledTask -TaskName $script:snelStartTaak -Action $actie -Principal $wie -Settings $regels -Description 'Start BitFit met beheerdersrechten, zonder UAC-vraag (VitAll IT)' -ErrorAction Stop | Out-Null
                Write-Log "Snel starten: geplande taak '$($script:snelStartTaak)' aangemaakt."
            }
            foreach ($p in Get-BitFitSnelkoppelingen) {
                $sc = $shell.CreateShortcut($p)
                if ($sc.TargetPath -ieq $schtasks) { continue }
                $sc.TargetPath = $schtasks
                $sc.Arguments = "/run /tn `"$($script:snelStartTaak)`""
                $sc.WindowStyle = 7
                $sc.WorkingDirectory = $script:map
                $sc.IconLocation = (Join-Path $script:map 'BitFit.ico') + ',0'
                $sc.Save()
                Set-SnelkoppelingBeheerder $p $false
                Write-Log "Snel starten: snelkoppeling aangepast: $p"
            }
        } else {
            foreach ($p in Get-BitFitSnelkoppelingen) {
                $sc = $shell.CreateShortcut($p)
                if ($sc.TargetPath -ieq $script:psExe) { continue }
                $sc.TargetPath = $script:psExe
                $sc.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$bitfit`""
                $sc.WindowStyle = 1
                $sc.WorkingDirectory = $script:map
                $sc.IconLocation = (Join-Path $script:map 'BitFit.ico') + ',0'
                $sc.Save()
                Set-SnelkoppelingBeheerder $p $true
            }
            if (Get-ScheduledTask -TaskName $script:snelStartTaak -ErrorAction SilentlyContinue) {
                Unregister-ScheduledTask -TaskName $script:snelStartTaak -Confirm:$false -ErrorAction SilentlyContinue
                Write-Log 'Snel starten uitgezet: snelkoppelingen vragen weer om toestemming (UAC).'
            }
        }
    } catch { Write-Log "Snel starten: $($_.Exception.Message)" }
}

# --- geplande taak: elke zondag om 12:00 BitFit in stille modus
function Update-WekelijkseTaak {
    $taakNaam = 'BitFit - software bijwerken (wekelijks)'
    $bitfit = Join-Path $script:map 'BitFit.ps1'
    $argumenten = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$bitfit`" -Bijwerken -Stil"
    try {
        $taak = Get-ScheduledTask -TaskName $taakNaam -ErrorAction SilentlyContinue
        if (-not $taak) {
            $actie   = New-ScheduledTaskAction -Execute $script:psExe -Argument $argumenten
            $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At '12:00'
            $wie     = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Highest
            $regels  = New-ScheduledTaskSettingsSet -StartWhenAvailable -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 12)
            Register-ScheduledTask -TaskName $taakNaam -Action $actie -Trigger $trigger -Principal $wie -Settings $regels -ErrorAction Stop | Out-Null
            Write-Log "Geplande taak '$taakNaam' aangemaakt: elke zondag om 12:00."
        } else {
            $a = @($taak.Actions)[0]
            if ($a.Arguments -ne $argumenten -or $a.Execute -ne $script:psExe) {
                $a.Execute = $script:psExe
                $a.Arguments = $argumenten
                Set-ScheduledTask -TaskName $taak.TaskName -TaskPath $taak.TaskPath -Action $a -ErrorAction Stop | Out-Null
                Write-Log 'Geplande taak wijst nu naar BitFit (stille modus).'
            }
        }
        # Pas als de nieuwe taak er is, de oude taken opruimen
        foreach ($oud in @('Alles bijwerken (wekelijks)', 'Alles bijwerken (maandelijks)', 'Alles bijwerken (dagelijks)')) {
            if (Get-ScheduledTask -TaskName $oud -ErrorAction SilentlyContinue) {
                Unregister-ScheduledTask -TaskName $oud -Confirm:$false
                Write-Log "Oude taak '$oud' verwijderd."
            }
        }
        # Zelf uitgezet (vinkje in BitFit of Taakplanner)? Dan niet weer aanzetten.
        if ([string](Get-ScheduledTask -TaskName $taakNaam -ErrorAction Stop).State -eq 'Disabled') { return 'Wekelijks bijwerken staat uit.' }
        $info = Get-ScheduledTaskInfo -TaskName $taakNaam -ErrorAction Stop
        if ($info.NextRunTime -and $info.NextRunTime.Year -gt 2000) {
            return ('Wekelijks vanzelf: zondag 12:00, volgende keer {0:dddd d MMMM}.' -f $info.NextRunTime)
        }
        return 'Wekelijks vanzelf: zondag 12:00.'
    } catch {
        Write-Log "Geplande taak: $($_.Exception.Message)"
        return "Wekelijkse taak instellen lukte niet ($($_.Exception.Message))."
    }
}

# ================================================================== onderdeel 0: Keuringsrapport
# De APK van de pc op één scherm, zoals op bitfit.vitall.nu: per onderdeel de uitslag en een oordeel
# (in orde, gratis winst, veiliger, let op, aanschaf loont). Het rapport meet zelf niets: het leest de
# uitslagen van Hardware versnellen, Windows versnellen en Software bijwerken (ook de bewaarde uitslag
# van de vorige keer). Klik op een regel en dan op de knop om naar dat onderdeel te gaan.
$script:modKeuring = New-Module 'keuring' 'Keuringsrapport' 0 `
    'De APK van je pc: per onderdeel de uitslag. Klik op een regel voor uitleg en om erheen te gaan.' `
    @('Onderdeel', 'Uitslag', 'Oordeel', 'Status', 'Tijd') `
    @(150, 520, 130, 0, 0)
$script:modKeuring.Groepen = @(
    @('hardware', 'Hardware'),
    @('veilig', 'Veiligheid'),
    @('onderhoud', 'Onderhoud')
)
$script:modKeuring.Sorteer = { param($taken) $taken }
$script:modKeuring.Extra['BreedKolom'] = 1
$script:modKeuring.Legenda = "Zo leest BitFit je pc, net als bij een APK:`r`n" +
    "  in orde: niets te doen`r`n" +
    "  gratis winst: sneller zonder iets te kopen (een instelling, een driver, opruimen)`r`n" +
    "  veiliger: een update of beveiligingsinstelling die ontbreekt`r`n" +
    "  let op: iets wat aandacht nodig heeft, zoals een slijtende accu of een schijf met problemen`r`n" +
    "  aanschaf loont: een upgrade die echt verschil maakt, met wat het ongeveer kost`r`n`r`n" +
    "Met 'Gratis verbeteringen aanvinken' zet BitFit de updates en de veilige keuzes van Windows versnellen klaar; daarna klik je op Alles starten. " +
    "Gratis winst die in het BIOS of in Windows-instellingen zit (zoals de geheugensnelheid of de verversing van het scherm), doe je zelf; de uitleg staat bij de regel."
$script:keuringVuil = $false

# Oordeel -> kleur in de lijst
$script:keurKleur = @{
    'in orde'          = @($script:kGroen, $false)
    'gratis winst'     = @($script:kOranje, $true)
    'veiliger'         = @($script:kPetrol, $true)
    'let op'           = @($script:kHoog, $true)
    'aanschaf loont'   = @($script:kDonkerblauw, $true)
    'nog niet bekeken' = @($script:kGrijs, $false)
}

# Naar een regel in een ander onderdeel: dat onderdeel openen, ingeklapte groep openklappen en de regel kiezen
function Select-Taak($Module, $Taak, $Ouder) {
    if (-not $Module -or -not $Module.Lv) { return }
    foreach ($poging in 1, 2) {
        foreach ($it in $Module.Lv.Items) {
            if ($Taak -and $it.Tag -eq $Taak) {
                $it.Selected = $true; $it.Focused = $true; $it.EnsureVisible(); [void]$Module.Lv.Focus()
                Show-Details $Module $Taak
                return
            }
        }
        # Niet te zien: de subregel zit in een ingeklapte groep
        if ($poging -eq 1 -and $Ouder -and $Ouder.PSObject.Properties['InklapSleutel'] -and $Ouder.InklapSleutel -and -not $Ouder.InklapOpen) { Switch-Inklap $Module $Ouder }
    }
    if ($Ouder -and $Ouder.Item) { $Ouder.Item.Selected = $true; $Ouder.Item.EnsureVisible(); Show-Details $Module $Ouder }
}
$script:openKeuring = {
    param($d)
    Show-Module $d.Doel
    Select-Taak $d.Doel $d.Taak $d.Ouder
}

function Update-Keuring {
    $K = $script:modKeuring
    if (-not $K) { return }
    # .ToArray() in plaats van @(...): @() om een List[object] geeft in PowerShell soms 'Argumenttypen komen niet overeen'
    $H = $script:modHardware.Taken.ToArray(); $V = $script:modVersnellen.Taken.ToArray(); $B = $script:modBijwerken.Taken.ToArray()
    $kaal = { param($t) (([string]$t.Titel).Trim() -replace ('^' + [char]0x21B3 + '\s*'), '').Trim() }
    $vg = { param($t) $(if ($t.Data -and $null -ne $t.Data.Volgorde) { [int]$t.Data.Volgorde } else { -1 }) }
    $rood = { param($t) [bool]@($t.Kleuren | Where-Object { $_ -and $_[0] -eq 0 }).Count }
    $kol = { param($t, $i) $(if ($t.Kolommen -and $t.Kolommen.Count -gt $i) { [string]$t.Kolommen[$i] } else { '' }) }
    $rijen = New-Object System.Collections.Generic.List[object]
    $voeg = {
        param($Groep, $Onderdeel, $Uitslag, $Oordeel, $Doel, $Taak, $Ouder)
        $rijen.Add([pscustomobject]@{ Groep = $Groep; Onderdeel = $Onderdeel; Uitslag = $Uitslag; Oordeel = $Oordeel; Doel = $Doel; Taak = $Taak; Ouder = $Ouder })
    }

    # ---------------------------------------------------------- hardware (uit Hardware versnellen)
    if (-not $H.Count) {
        & $voeg 'hardware' 'Hardware' $(if ($script:modHardware.Scannen -or $script:modVersnellen.Scannen) { 'wordt bekeken...' } else { 'nog niet bekeken; BitFit kijkt zodra het even niets anders doet' }) 'nog niet bekeken' $script:modHardware $null $null
    } else {
        $bij = { param($van, $tot) @($H | Where-Object { $v = & $vg $_; $v -ge $van -and $v -le $tot }) }
        # Processor (20 en 21)
        $p = @(& $bij 20 20); $pk = @(& $bij 21 21)
        $rem = @($p | Where-Object { ([string]$_.Titel) -like 'De processor is de beperkende factor*' })
        if ($pk.Count -and (& $rood $pk[0])) { & $voeg 'hardware' 'Processor' ((& $kaal $pk[0]) -replace '^Processor:\s*', '') 'let op' $script:modHardware $pk[0] $p[-1] }
        elseif ($rem.Count) { & $voeg 'hardware' 'Processor' 'remt de rest van de pc af; alleen een nieuwe pc helpt' 'aanschaf loont' $script:modHardware $rem[0] $null }
        elseif ($p.Count) { & $voeg 'hardware' 'Processor' $(if ($pk.Count) { (& $kaal $pk[0]) -replace '^Processor:\s*', '' } else { (& $kaal $p[-1]) -replace '^Processor:\s*', '' }) 'in orde' $script:modHardware $(if ($pk.Count) { $pk[0] } else { $p[-1] }) $p[-1] }
        # Geheugen (40 en 41)
        $g = @(& $bij 40 40); $gk = @(& $bij 41 41)
        if ($gk.Count -and (& $kol $gk[0] 2) -eq 'gratis' -and (& $kol $gk[0] 0) -ne 'Geen') { & $voeg 'hardware' 'Geheugen' ((& $kaal $gk[0]) -replace '^Geheugen:\s*', '') 'gratis winst' $script:modHardware $gk[0] $g[0] }
        elseif ($gk.Count -and (& $rood $gk[0])) { & $voeg 'hardware' 'Geheugen' ((& $kaal $gk[0]) -replace '^Geheugen:\s*', '') 'let op' $script:modHardware $gk[0] $g[0] }
        elseif ($g.Count -and (& $kol $g[0] 0) -in 'Hoog', 'Middel') { & $voeg 'hardware' 'Geheugen' ('{0}{1}' -f (& $kaal $g[0]), $(if (& $kol $g[0] 2) { ' · ' + (& $kol $g[0] 2) } else { '' })) 'aanschaf loont' $script:modHardware $g[0] $null }
        elseif ($g.Count -or $gk.Count) { & $voeg 'hardware' 'Geheugen' $(if ($gk.Count) { ((& $kaal $gk[0]) -replace '^Geheugen:\s*', '' -replace '\s*\(in orde\)$', '') } else { & $kaal $g[0] }) 'in orde' $script:modHardware $(if ($gk.Count) { $gk[0] } else { $g[0] }) $(if ($g.Count) { $g[0] } else { $null }) }
        # Schijven (50 tot en met 59)
        $s = @(& $bij 50 50); $sk = @(& $bij 51 59)
        $sProb = @($sk | Where-Object { (& $rood $_) -or ([string]$_.Titel) -match 'problemen' })
        if ($sProb.Count) { & $voeg 'hardware' 'Schijven' (& $kaal $sProb[0]) 'let op' $script:modHardware $sProb[0] $(if ($s.Count) { $s[0] } else { $null }) }
        elseif ($s.Count -and (& $kol $s[0] 0) -in 'Hoog', 'Middel') { & $voeg 'hardware' 'Schijven' ('{0}{1}' -f ((& $kaal $s[0]) -replace '^Meer opslag:\s*', ''), $(if (& $kol $s[0] 2) { ' · ' + (& $kol $s[0] 2) } else { '' })) 'aanschaf loont' $script:modHardware $s[0] $null }
        elseif ($s.Count) {
            $st = $(if ($script:sysVrijTekst) { [string]$script:sysVrijTekst } else { 'Windows-schijf' })
            if (([string]$s[0].Titel) -match 'niet gemeten') { $st += ' · snelheid nog niet gemeten' }
            & $voeg 'hardware' 'Schijven' $st 'in orde' $script:modHardware $s[0] $null
        }
        # Videokaart (31)
        $vk = @(& $bij 31 31); $vp = @(& $bij 30 30)
        if ($vk.Count) {
            $o = $(if ((& $kol $vk[0] 1) -eq 'Driver bijwerken') { 'gratis winst' } elseif (& $rood $vk[0]) { 'let op' } else { 'in orde' })
            & $voeg 'hardware' 'Videokaart' ((& $kaal $vk[0]) -replace '^Videokaart:\s*', '') $o $script:modHardware $vk[0] $(if ($vp.Count) { $vp[-1] } else { $null })
        }
        # Beeldscherm (76)
        $bs = @(& $bij 76 76); $cp = @(& $bij 70 70)
        if ($bs.Count) {
            $o = $(if ((& $kol $bs[0] 2) -eq 'gratis' -and (& $kol $bs[0] 0) -ne 'Geen') { 'gratis winst' } else { 'in orde' })
            & $voeg 'hardware' 'Beeldscherm' ((& $kaal $bs[0]) -replace '^Beeldscherm:\s*', '' -replace '\s*\(in orde\)$', '') $o $script:modHardware $bs[0] $(if ($cp.Count) { $cp[0] } else { $null })
        }
        # Accu (60): alleen bij laptops
        $ac = @(& $bij 60 60)
        if ($ac.Count) {
            $t = [string]$ac[0].Titel
            $o = $(if ($t -match 'laadt niet' -or (& $kol $ac[0] 0) -ne 'Geen') { 'let op' } else { 'in orde' })
            $u = $(if ($t -match '\((.+)\)') { $Matches[1] } elseif ($o -eq 'in orde') { 'in orde' } else { 'aan vervanging toe' })
            & $voeg 'hardware' 'Accu' $u $o $script:modHardware $ac[0] $null
        }
        # Aansluitingen (71 tot en met 75)
        $po = @(& $bij 71 75)
        $poProb = @($po | Where-Object { (& $kol $_ 0) -in 'Hoog', 'Middel' })
        if ($poProb.Count) {
            $o = $(if (([string]$poProb[0].Titel) -match 'Netwerkkabel') { 'let op' } else { 'aanschaf loont' })
            & $voeg 'hardware' 'Aansluitingen' (& $kaal $poProb[0]) $o $script:modHardware $poProb[0] $(if ($cp.Count) { $cp[0] } else { $null })
        } elseif ($po.Count) { & $voeg 'hardware' 'Aansluitingen' 'wifi, netwerk, USB en Bluetooth' 'in orde' $script:modHardware $po[0] $(if ($cp.Count) { $cp[0] } else { $null }) }
        # BIOS (10)
        $bi = @(& $bij 10 10)
        if ($bi.Count) {
            if (& $rood $bi[0]) { & $voeg 'veilig' 'BIOS' 'nieuwere versie via Windows Update' 'veiliger' $script:modHardware $bi[0] $null }
            elseif (([string]$bi[0].Toelichting) -match 'biedt geen nieuwere BIOS') { & $voeg 'veilig' 'BIOS' 'geen nieuwere via Windows Update' 'in orde' $script:modHardware $bi[0] $null }
        }
    }

    # ---------------------------------------------------------- veiligheid (uit Windows versnellen en Software bijwerken)
    if ($V.Count) {
        $titels = @($V | ForEach-Object { [string]$_.Titel })
        $vs = @($V | Where-Object { ([string]$_.Titel) -match '^(Geen actieve virusscanner|Twee virusscanners|Virusdefinities verouderd)' })
        $ok = @($V | Where-Object { ([string]$_.Titel) -like 'Beveiliging in orde*' })
        if ($vs.Count) {
            $o = $(if (([string]$vs[0].Titel) -like 'Twee virusscanners*') { 'let op' } else { 'veiliger' })
            & $voeg 'veilig' 'Virusscanner' (& $kaal $vs[0]) $o $script:modVersnellen $vs[0] $null
        } elseif ($ok.Count) {
            $u = $(if (([string]$ok[0].Titel) -match '\(([^,]+) actief') { "$($Matches[1]) actief en bijgewerkt" } else { 'actief' })
            & $voeg 'veilig' 'Virusscanner' $u 'in orde' $script:modVersnellen $ok[0] $null
        }
        $fw = @($V | Where-Object { ([string]$_.Titel) -like 'Windows Firewall staat uit*' })
        if ($fw.Count) { & $voeg 'veilig' 'Firewall' ((& $kaal $fw[0]) -replace '^Windows Firewall staat uit', 'uit') 'veiliger' $script:modVersnellen $fw[0] $null }
        else { & $voeg 'veilig' 'Firewall' $(if ($ok.Count -and ([string]$ok[0].Titel) -match 'firewall: ([^)]+)\)') { "$($Matches[1]) actief" } else { 'Windows Firewall aan' }) 'in orde' $script:modVersnellen $(if ($ok.Count) { $ok[0] } else { $null }) $null }
        $w10 = @($V | Where-Object { ([string]$_.Titel) -like 'Windows 10 krijgt geen gewone updates meer*' })
        if ($w10.Count) { & $voeg 'veilig' 'Windows' 'Windows 10 krijgt geen gewone updates meer' 'let op' $script:modVersnellen $w10[0] $null }
    } else {
        & $voeg 'veilig' 'Virusscanner en firewall' $(if ($script:modVersnellen.Scannen) { 'wordt bekeken...' } else { 'nog niet bekeken' }) 'nog niet bekeken' $script:modVersnellen $null $null
    }
    # Updates
    if ($script:modBijwerken.Gescand -or $B.Count) {
        $up = @($B | Where-Object { $_.Groep -in 'programmas', 'windows', 'fabrikant' -and $_.Status -ne 'Gedaan' -and -not ([string]$_.Titel -like 'Alles is bijgewerkt*') })
        $bv = @($up | Where-Object { ([string]$_.Titel) -match 'Security|Beveiliging|Cumulative|Cumulatieve|Malicious|schadelijke software|Defender' })
        if ($up.Count) {
            $u = $(if ($bv.Count) { '{0} klaar, waarvan {1} voor beveiliging' -f $up.Count, $bv.Count } else { '{0} klaar' -f $up.Count })
            & $voeg 'veilig' 'Updates' $u 'veiliger' $script:modBijwerken $up[0] $null
        } elseif (-not $script:modBijwerken.Scannen) {
            & $voeg 'veilig' 'Updates' 'alles is bijgewerkt' 'in orde' $script:modBijwerken $null $null
        } else {
            & $voeg 'veilig' 'Updates' 'wordt gezocht...' 'nog niet bekeken' $script:modBijwerken $null $null
        }
    } else {
        & $voeg 'veilig' 'Updates' $(if ($script:modBijwerken.Scannen) { 'wordt gezocht...' } else { 'nog niet gezocht' }) 'nog niet bekeken' $script:modBijwerken $null $null
    }

    # ---------------------------------------------------------- onderhoud (uit Windows versnellen)
    if ($V.Count) {
        $mee = @($V | Where-Object { $_.Groep -eq 'Opstarten' -and (& $kol $_ 1) -eq 'Laag' -and $_.Status -ne 'Gedaan' })
        if ($mee.Count -ge 3) { & $voeg 'onderhoud' 'Opstarten' ("{0} programma's starten onnodig mee" -f $mee.Count) 'gratis winst' $script:modVersnellen $mee[0] $null }
        else { & $voeg 'onderhoud' 'Opstarten' $(if ($mee.Count) { "$($mee.Count) programma('s) starten mee" } else { 'geen onnodige meestarters' }) 'in orde' $script:modVersnellen $(if ($mee.Count) { $mee[0] } else { $null }) $null }
        $weg = @($V | Where-Object { $_.Groep -eq 'Opslag' -and (& $kol $_ 2) -eq 'Kan BitFit doen' -and $_.Status -ne 'Gedaan' })
        if ($weg.Count) { & $voeg 'onderhoud' 'Opruimen' $(if ($weg.Count -eq 1) { '1 onderdeel op te ruimen' } else { '{0} onderdelen op te ruimen' -f $weg.Count }) 'gratis winst' $script:modVersnellen $weg[0] $null }
        else { & $voeg 'onderhoud' 'Opruimen' 'niets bijzonders op te ruimen' 'in orde' $script:modVersnellen $null $null }
        $gn = @($V | Where-Object { ([string]$_.Titel) -like 'Geheugen nu:*' })
        if ($gn.Count) { & $voeg 'onderhoud' 'Geheugengebruik' ((& $kaal $gn[0]) -replace '^Geheugen nu:\s*', '') $(if (& $rood $gn[0]) { 'let op' } else { 'in orde' }) $script:modVersnellen $gn[0] $null }
    }

    # ---------------------------------------------------------- de lijst opbouwen
    $K.Taken.Clear()
    foreach ($r in $rijen) {
        $kl = $script:keurKleur[$r.Oordeel]
        $toel = "Uitslag: $($r.Uitslag)`r`nOordeel: $($r.Oordeel)"
        if ($r.Taak -and $r.Taak.Toelichting) { $toel += "`r`n`r`n" + ([string]$r.Taak.Toelichting) }
        $naar = $(if ($r.Doel) { "Naar $($r.Doel.Naam)" } else { 'Openen' })
        New-Taak -Module $K -Groep $r.Groep -Titel $r.Onderdeel -Kolommen @($r.Uitslag, $r.Oordeel) -Toelichting $toel `
            -Openen $(if ($r.Doel) { $script:openKeuring } else { $null }) -OpenenTekst $naar `
            -Data @{ Doel = $r.Doel; Taak = $r.Taak; Ouder = $r.Ouder; Oordeel = $r.Oordeel } `
            -Kleuren @(, @(2, $kl[0], $kl[1])) -Grijs ($r.Oordeel -eq 'nog niet bekeken')
    }
    $tel = @{}; foreach ($r in $rijen) { $tel[$r.Oordeel] = 1 + [int]$tel[$r.Oordeel] }
    $K.Extra['Telling'] = $tel
    $K.Gescand = $true
    $delen = @(foreach ($o in 'gratis winst', 'veiliger', 'let op', 'aanschaf loont') { if ($tel[$o]) { "$($tel[$o]) $o" } })
    $voorlopig = @($script:modHardware, $script:modVersnellen, $script:modBijwerken | Where-Object { $_.Extra['Voorlopig'] }).Count
    $K.Info = $(if ($delen.Count) { $delen -join '   ·   ' } else { 'Alles in orde' }) + $(if ($voorlopig) { '   (deels de uitslag van de vorige keer; BitFit kijkt opnieuw)' } else { "   ·   gekeurd om $(Get-Date -Format 'HH:mm')" })
    Update-ModuleLijst $K
    if ($K.InfoLabel) { $K.InfoLabel.Text = $K.Info; $K.InfoLabel.ForeColor = $(if ($voorlopig) { $script:kPetrol } else { $script:kGrijs }) }
    if ($K.ZijItem) { $K.ZijItem.Invalidate() }
}

# Gratis verbeteringen klaarzetten: de updates en de veilige keuzes van Windows versnellen.
# Hardware-adviezen (BIOS, schermverversing) kan BitFit niet zelf doen; die staan als uitleg bij de regel.
function Set-GratisVerbeteringen {
    $n = 0
    foreach ($t in $script:modBijwerken.Taken) { if ($t.Groep -in 'programmas', 'store', 'windows' -and $t.KanUitvoeren -and $t.Status -ne 'Gedaan') { Set-Gekozen $t $true; if ($t.Gekozen) { $n++ } } }
    foreach ($t in $script:modVersnellen.Taken) {
        if ($t.KanUitvoeren -and $t.Status -ne 'Gedaan' -and $t.Data.Risico -in 'Geen', 'Laag' -and $t.Groep -notin 'Processen', 'Onderhoud') { Set-Gekozen $t $true; if ($t.Gekozen) { $n++ } }
    }
    Update-Tellers
    $zelf = @($script:modKeuring.Taken | Where-Object { $_.Data.Oordeel -eq 'gratis winst' -and $_.Data.Doel -eq $script:modHardware }).Count
    $extra = $(if ($zelf) { "`r`n`r`n$zelf gratis verbetering(en) bij de hardware doe je zelf (bijvoorbeeld in het BIOS of de Windows-instellingen); de uitleg staat bij de regel in het rapport." } else { '' })
    if ($n) { Show-Melding ("{0} verbetering(en) aangevinkt in Software bijwerken en Windows versnellen. Klik op Alles starten om ze door te voeren.{1}" -f $n, $extra) }
    elseif (-not $script:modVersnellen.Gescand) { Show-Melding 'Windows versnellen is nog niet bekeken. Wacht tot het rapport klaar is en probeer het dan opnieuw.' }
    else { Show-Melding ("Er staan geen gratis verbeteringen klaar die BitFit zelf kan doen.{0}" -f $extra) }
}

# Pictogram: een klembord met een vinkje, zelf getekend
function New-RapportPictogram([int]$Maat) {
    $b = New-Object System.Drawing.Bitmap($Maat, $Maat)
    $g = [System.Drawing.Graphics]::FromImage($b)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $f = $Maat / 32.0
    $kw = New-Object System.Drawing.SolidBrush($script:kMint)
    $g.FillRectangle($kw, [single](6 * $f), [single](5 * $f), [single](20 * $f), [single](25 * $f))
    $klem = New-Object System.Drawing.SolidBrush($script:kWit)
    $g.FillRectangle($klem, [single](11 * $f), [single](2 * $f), [single](10 * $f), [single](6 * $f))
    $lijn = New-Object System.Drawing.Pen($script:kDonkerblauw, [single](1.6 * $f))
    foreach ($y in 13, 18) { $g.DrawLine($lijn, [single](10 * $f), [single]($y * $f), [single](15 * $f), [single]($y * $f)) }
    $vink = New-Object System.Drawing.Pen($script:kOranje, [single](3 * $f))
    $vink.StartCap = 'Round'; $vink.EndCap = 'Round'; $vink.LineJoin = 'Round'
    $g.DrawLines($vink, [System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF([single](15 * $f), [single](22 * $f))),
        (New-Object System.Drawing.PointF([single](18.5 * $f), [single](25.5 * $f))),
        (New-Object System.Drawing.PointF([single](24 * $f), [single](15 * $f)))))
    $kw.Dispose(); $klem.Dispose(); $lijn.Dispose(); $vink.Dispose(); $g.Dispose()
    return $b
}

# ================================================================== alles op een rij
$script:modules = @($script:modKeuring, $script:modVerwijderen, $script:modBijwerken, $script:modVersnellen, $script:modHardware)
$script:maakHerstelpunt = $true
$script:actieTitel = ''
$script:totaalGekozen = 0
$script:gekozenTekst = ''

# Logboeken en rapporten van 30 dagen en ouder weg. Herstelbestanden (herstel-*.json) blijven:
# die zijn nodig om wijzigingen terug te draaien.
function Remove-OudeLogboeken {
    try {
        $grens = (Get-Date).Date.AddDays(-29)
        $oud = @(Get-ChildItem -LiteralPath $script:werkMap -Filter 'logboek-*.txt' -ErrorAction SilentlyContinue)
        $rapMap = Join-Path $script:werkMap 'rapporten'
        if (Test-Path -LiteralPath $rapMap) { $oud += @(Get-ChildItem -LiteralPath $rapMap -Filter '*.html' -ErrorAction SilentlyContinue) }
        $oud = @($oud | Where-Object { $_.LastWriteTime -lt $grens -and $_.FullName -ne $script:logBestand })
        if ($oud.Count) {
            $oud | Remove-Item -Force -ErrorAction SilentlyContinue
            Write-Log "$($oud.Count) logboek(en) en rapport(en) van 30 dagen en ouder verwijderd."
        }
    } catch { }
}

# Rapport als webpagina: wat er gedaan is, wat het opleverde en de hardware.
# Staat in Documenten\BitFit\rapporten en opent in de browser (ook te printen of als PDF te bewaren).
function New-Rapport {
    param([object[]]$Taken, [object[]]$Modules, [TimeSpan]$Duur, [double]$Winst, [string]$Herstelpunt)
    $enc = { param($t) [System.Net.WebUtility]::HtmlEncode([string]$t) }
    $map = Join-Path $script:werkMap 'rapporten'
    New-Item -ItemType Directory -Path $map -Force | Out-Null
    $pad = Join-Path $map ('rapport-{0:yyyyMMdd-HHmmss}{1}.html' -f (Get-Date), $(if ($script:stil) { '-wekelijks' } else { '' }))
    $hw = @($script:hwInfo)
    if (-not $hw -or -not $hw[0]) { $hw = @(Get-HardwareInfo) }

    $logo = ''
    $logoPad = Join-Path $script:map 'BitFit-logo-zonder-punten.png'
    if (Test-Path -LiteralPath $logoPad) {
        $b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($logoPad))
        $logo = "<span class=""logo""><img src=""data:image/png;base64,$b64"" alt=""BitFit""><i style=""left:33.88%""></i><i style=""left:80.04%""></i></span>"
    } else { $logo = '<b class="woord">BitFit</b>' }

    $ok = @($Taken | Where-Object { $_.Status -eq 'Gedaan' }).Count
    $fout = @($Taken | Where-Object { $_.Status -eq 'Mislukt' }).Count
    $niet = @($Taken | Where-Object { $_.Status -notin 'Gedaan', 'Mislukt' }).Count
    $kaart = { param($getal, $wat) "<div class=""kaart""><b>$getal</b><span>$wat</span></div>" }
    $kaarten = (& $kaart $Taken.Count 'acties') + (& $kaart $ok 'gelukt') + (& $kaart $fout 'mislukt') + (& $kaart (Format-Duur $Duur) 'doorlooptijd')
    if ($Winst -ge 50MB) { $kaarten += (& $kaart (Format-Grootte $Winst) "vrijgemaakt op $env:SystemDrive") }

    $secties = ''
    foreach ($mod in $Modules) {
        $eigen = @($Taken | Where-Object { $_.Module -eq $mod })
        if ($eigen.Count -eq 0) { continue }
        $rijen = foreach ($t in $eigen) {
            $klasse = $(switch ($t.Status) { 'Gedaan' { 'ok' } 'Mislukt' { 'fout' } default { 'niet' } })
            $status = $(if ($t.Status) { $t.Status } else { 'Niet uitgevoerd' })
            "<tr><td>$(& $enc $t.Titel)</td><td class=""$klasse"">$(& $enc $status)</td><td>$(& $enc $t.Resultaat)</td><td class=""duur"">$(Format-Duur $t.Duur)</td></tr>"
        }
        $secties += "<h2>$($mod.Nr). $(& $enc $mod.Naam)</h2><table><colgroup><col style=""width:38%""><col style=""width:11%""><col style=""width:42%""><col style=""width:9%""></colgroup><thead><tr><th>Actie</th><th>Status</th><th>Resultaat</th><th>Duur</th></tr></thead><tbody>$($rijen -join '')</tbody></table>"
    }

    $herstart = $(if ($script:herstartNodig) { 'Ja (' + ((@($script:herstartReden) | Select-Object -Unique) -join ', ') + ')' } else { 'Nee' })
    $extra = "<li><b>Herstelpunt:</b> $(& $enc $Herstelpunt)</li><li><b>Herstart nodig:</b> $(& $enc $herstart)</li>"
    if ($niet -gt 0) { $extra += "<li><b>Niet uitgevoerd:</b> $niet (gestopt op verzoek)</li>" }
    if ($script:HerstelInfo.Count -gt 0) { $extra += '<li><b>Terugdraaien:</b> wijzigingen van Windows versnellen zijn terug te draaien met de knop Wijzigingen terugdraaien in BitFit.</li>' }

    $html = @"
<!DOCTYPE html>
<html lang="nl"><head><meta charset="utf-8"><title>BitFit-rapport $env:COMPUTERNAME $('{0:dd-MM-yyyy HH:mm}' -f (Get-Date))</title>
<style>
body{margin:0;font-family:"Segoe UI",Arial,sans-serif;color:#14213D;background:#fff;font-size:15px}
.kop{display:flex;align-items:center;justify-content:space-between;padding:18px 40px;border-bottom:1px solid #DCE4EC}
.logo{position:relative;display:inline-block;height:44px}.logo img{height:44px;display:block}
.logo i{position:absolute;top:21.64%;width:7.8px;height:7.8px;margin:-3.9px 0 0 -3.9px;border-radius:50%;background:#FF7F27}
.woord{font-size:30px;color:#1E439B}.vitall{color:#38839E;font-size:14px}
.band{background:#1E439B;color:#fff;padding:26px 40px;border-bottom:4px solid #FF7F27}
.band h1{margin:0;font-size:26px;font-weight:600}.band p{margin:6px 0 0;color:#E8F6FD}
.wrap{max-width:1040px;margin:0 auto;padding:10px 40px 30px}
.kaarten{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:16px;margin:22px 0 8px}
.kaart{border:1px solid #DCE4EC;padding:14px 16px;box-shadow:6px 6px 0 #84CFC5}.kaart b{display:block;font-size:26px;color:#1E439B}.kaart span{color:#3F4B5E}
h2{color:#1E439B;font-size:19px;margin:30px 0 8px}
table{width:100%;border-collapse:collapse;table-layout:fixed}td{overflow-wrap:anywhere}th,td{text-align:left;padding:8px 10px;border-bottom:1px solid #DCE4EC;vertical-align:top}
th{background:#E8F6FD;font-weight:600}.ok{color:#228B22;font-weight:600}.fout{color:#B22222;font-weight:600}.niet{color:#808080}.duur{white-space:nowrap}
ul{padding-left:20px}li{margin:4px 0}.pc{background:#EDF8F6;padding:12px 16px}
footer{color:#3F4B5E;font-size:13px;padding:18px 40px;border-top:1px solid #DCE4EC}
@media print{.kaart{box-shadow:none}.band{-webkit-print-color-adjust:exact;print-color-adjust:exact}}
</style></head><body>
<div class="kop">$logo<span class="vitall">VitAll IT</span></div>
<div class="band"><h1>Rapport van $((Get-Date).ToString('dddd d MMMM yyyy, HH:mm', [Globalization.CultureInfo]'nl-NL'))</h1><p>$(& $enc $env:COMPUTERNAME)$(if ($script:stil) { ' &middot; wekelijkse update (automatisch)' })</p></div>
<div class="wrap">
<div class="kaarten">$kaarten</div>
<h2>Deze pc</h2><div class="pc">$(($hw | Where-Object { $_ } | ForEach-Object { & $enc $_ }) -join '<br>')</div>
$secties
<h2>Verder</h2><ul>$extra</ul>
</div>
<footer>Gemaakt met BitFit $script:versieNaam van VitAll IT. BitFit gebruikt alleen wat al op deze pc staat (Windows, PowerShell, winget, de Microsoft Store en Windows Update) en installeert zelf geen extra software. Logboek: $(& $enc $script:logBestand)</footer>
</body></html>
"@
    [IO.File]::WriteAllText($pad, $html, (New-Object System.Text.UTF8Encoding $true))
    Write-Log "Rapport: $pad"
    return $pad
}

function New-Herstelpunt {
    try {
        $r = Invoke-OpAchtergrond -MaxMinuten 10 -Stopbaar -Blok {
            param($omschr)
            # Er is al een herstelpunt van minder dan 24 uur oud? Dan dat gebruiken in plaats van een nieuw.
            try {
                $laatste = @(Get-ComputerRestorePoint -ErrorAction Stop | Sort-Object SequenceNumber | Select-Object -Last 1)
                if ($laatste.Count) {
                    $t = [Management.ManagementDateTimeConverter]::ToDateTime([string]$laatste[0].CreationTime)
                    if ($t -gt (Get-Date).AddHours(-24)) { return [pscustomobject]@{ Nieuw = $false; Tekst = ('Er is al een herstelpunt van {0:dd-MM HH:mm} ({1}); geen nieuw gemaakt.' -f $t, $laatste[0].Description) } }
                }
            } catch { }
            try { Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction Stop } catch { }
            $w = $null
            Checkpoint-Computer -Description $omschr -RestorePointType MODIFY_SETTINGS -ErrorAction Stop -WarningVariable w -WarningAction SilentlyContinue
            if ($w) { [pscustomobject]@{ Nieuw = $false; Tekst = 'Geen nieuw herstelpunt: Windows maakt er maximaal een per 24 uur, en er is er al een.' } }
            else { [pscustomobject]@{ Nieuw = $true; Tekst = 'Herstelpunt gemaakt.' } }
        } -Argumenten @("Voor BitFit $script:stempel")
        $o = @($r | Where-Object { $_ -and $_.PSObject.Properties['Nieuw'] }) | Select-Object -Last 1
        if ($o) { return @{ Ok = $true; Nieuw = [bool]$o.Nieuw; Tekst = [string]$o.Tekst } }
        return @{ Ok = $true; Nieuw = $true; Tekst = ($r | Out-String).Trim() }
    } catch {
        return @{ Ok = $false; Tekst = $_.Exception.Message }
    }
}

# Klik op een startknop. Is BitFit nog aan het bekijken, dan start het zodra dat klaar is.
# --- Tijdschatting: per onderdeel de gemiddelde duur van een actie onthouden (instellingen.json)
function Get-ActieDuurGem([string]$Sleutel) {
    if (-not $script:instellingen) { return $null }
    $t = $script:instellingen['ActieDuur']
    if (-not $t) { return $null }
    $w = $(if ($t -is [hashtable]) { $t[$Sleutel] } elseif ($t.PSObject.Properties[$Sleutel]) { $t.$Sleutel } else { $null })
    if ($null -eq $w) { return $null }
    return [double]$w
}
function Set-ActieDuurGem([string]$Sleutel, [double]$Seconden) {
    if (-not $script:instellingen) { return }
    $t = $script:instellingen['ActieDuur']
    $h = @{}
    if ($t -is [hashtable]) { $h = $t } elseif ($t) { foreach ($p in $t.PSObject.Properties) { $h[$p.Name] = $p.Value } }
    $oud = $h[$Sleutel]
    $h[$Sleutel] = $(if ($null -eq $oud) { $Seconden } else { [Math]::Round(0.7 * [double]$oud + 0.3 * $Seconden, 1) })
    $script:instellingen['ActieDuur'] = $h
}
# Nog te gaan: voor elke actie die nog moet de gemiddelde duur van zijn onderdeel (of 45 s), min wat de
# huidige actie al bezig is. Geeft $null als er niets te schatten valt.
function Get-RestSchatting {
    if (-not $script:runTaken) { return $null }
    $rest = 0.0
    foreach ($t in $script:runTaken) {
        if ($t.Status -notin 'Wacht', 'Bezig...') { continue }
        $g = Get-ActieDuurGem $t.Module.Sleutel
        if ($null -eq $g) { $g = $(if ($script:runKlaar -gt 0 -and $script:runDuurSom -gt 0) { $script:runDuurSom / $script:runKlaar } else { 45 }) }
        $rest += $g
    }
    if ($script:huidigeTaak -and $script:actieStart) {
        $al = ((Get-Date) - $script:actieStart).TotalSeconds
        $g = Get-ActieDuurGem $script:huidigeTaak.Module.Sleutel; if ($null -eq $g) { $g = 45 }
        $rest -= [Math]::Min($al, $g * 0.9)
    }
    return [Math]::Max(0, $rest)
}
function Format-Rest($Sec) {
    if ($null -eq $Sec) { return '' }
    if ($Sec -lt 60) { return 'nog minder dan een minuut' }
    return ('nog ca. {0} min' -f [Math]::Ceiling($Sec / 60))
}

function Request-Uitvoeren([object[]]$Modules) {
    if ($script:uitvoeren -or $script:wachtendeStart) { return }
    if ($script:bezig) {
        $script:wachtendeStart = $Modules
        $wie = $(if ($script:scanModule) { $script:scanModule.Naam } else { 'BitFit' })
        Write-Log "Starten gevraagd; wacht tot $wie klaar is met bekijken."
        Update-Tellers
        return
    }
    Start-Uitvoeren $Modules
}

function Start-Uitvoeren([object[]]$Modules) {
    if ($script:bezig) { return }
    $Modules = @($Modules | Where-Object { $_.Sleutel -ne 'hardware' })   # alleen advies, niets uit te voeren
    # Leest een onderdeel nog in op de achtergrond? Dan eerst wachten (of zonder dat onderdeel verder)
    $lezend = @($Modules | Where-Object { $_.Scannen })
    if ($lezend.Count) {
        $namen = ($lezend | ForEach-Object { $_.Naam }) -join ' en '
        if ($script:stil -or (Show-Vraag "$namen is nog aan het inlezen.`r`n`r`nWachten tot dat klaar is en meenemen wat je daar aanvinkt of wat standaard aan staat?`r`n(Nee = zonder $namen verder)")) {
            $script:uitvoeren = $true
            Set-Bezig $true
            $script:runStart = Get-Date; $script:actieStart = Get-Date; $script:runTotaal = 0; $script:runKlaar = 0
            $script:actieTitel = "Wachten tot $namen klaar is met inlezen"
            try {
                while (@($lezend | Where-Object { $_.Scannen }).Count) {
                    Wait-Even 0.5
                    Test-ZoekenUpdates
                    if (Get-Command Test-SoftwareScan -ErrorAction SilentlyContinue) { Test-SoftwareScan }
                }
            } finally { $script:uitvoeren = $false; Set-Bezig $false }
        } else {
            $Modules = @($Modules | Where-Object { -not $_.Scannen })
        }
    }

    $taken = @(foreach ($mod in $Modules) { Get-GekozenTaken $mod })
    if ($taken.Count -eq 0) {
        Show-Melding 'Er is niets aangevinkt om uit te voeren.'
        return
    }

    # Alleen bijwerken is veilig en terug te zetten: dan geen bevestiging. Verwijderen en
    # versnellen veranderen de pc wel; daarvoor eerst het overzicht laten zien.
    $alleenBijwerken = (@($taken | Where-Object { $_.Module -ne $script:modBijwerken }).Count -eq 0)
    if (-not $script:stil -and -not $alleenBijwerken) {
        $regels = @()
        foreach ($mod in $Modules) {
            $eigen = @($taken | Where-Object { $_.Module -eq $mod })
            if ($eigen.Count -eq 0) { continue }
            $regels += ''
            $regels += "$($mod.Nr). $($mod.Naam) ($($eigen.Count))"
            foreach ($t in ($eigen | Select-Object -First 12)) {
                $r = "     - $($t.Titel)"
                if ($t.Data -and $t.Data.LetOp) { $r += "   << LET OP: $($t.Data.LetOp)" }
                $regels += $r
            }
            if ($eigen.Count -gt 12) { $regels += "     ... en nog $($eigen.Count - 12)" }
        }
        $vraag = "Dit wordt na elkaar uitgevoerd:`r`n" + ($regels -join "`r`n")
        if ($script:maakHerstelpunt) { $vraag += "`r`n`r`nEerst wordt een herstelpunt gemaakt (als er nog geen is van de afgelopen 24 uur)." }
        if (@($taken | Where-Object { $_.Module -eq $script:modVerwijderen }).Count -and -not $script:stilVerwijderen) {
            $vraag += "`r`n`r`nBij Software verwijderen opent per programma het eigen verwijderprogramma: blijf dus even in de buurt."
        }
        $vraag += "`r`n`r`nStarten?"
        if (-not (Show-Vraag $vraag)) { return }
    }

    $script:uitvoeren = $true
    $script:stopGevraagd = $false
    $script:runStart = Get-Date
    $script:runTotaal = $taken.Count
    $script:runKlaar = 0; $script:runOk = 0; $script:runFout = 0
    $script:runTaken = $taken; $script:runDuurSom = 0.0
    $script:HerstelInfo.Clear()
    $script:herstartNodig = $false
    $script:herstartReden.Clear()
    foreach ($t in $taken) { $t.Status = 'Wacht'; $t.Resultaat = ''; $t.Duur = $null; Update-TaakItem $t }
    Set-Bezig $true
    if ($script:knopStart) { $script:knopStart.Visible = $false; $script:knopStop.Visible = $true; $script:knopStop.Enabled = $true; $script:knopStop.Text = 'Stoppen na deze actie' }
    $vrijStart = Get-VrijeRuimte
    $samen = ''
    $hpTekst = 'niet gemaakt (uitgezet)'
    $rapport = $null
    Write-Log ("=== Uitvoeren: {0} actie(s) ===" -f $taken.Count)
    try {
        if ($script:maakHerstelpunt) {
            $script:huidigeTaak = $null
            $script:actieTitel = 'Herstelpunt maken'
            $script:actieStart = Get-Date
            Set-Status 'Windows maakt een herstelpunt. Meestal duurt dat minder dan een minuut; na 10 minuten gaat BitFit verder zonder.'
            Write-Log 'Herstelpunt maken gestart.'
            $hp = New-Herstelpunt
            Write-Log "Herstelpunt: $($hp.Tekst)"
            $hpTekst = $(if ($hp.Ok) { $hp.Tekst } else { "mislukt: $($hp.Tekst)" })
            if ($script:stopGevraagd) {
                foreach ($t in $taken) { $t.Status = ''; Update-TaakItem $t }
                $samen = 'Gestopt voor de start; er is niets gewijzigd.'
                return
            }
            # Geen nieuw herstelpunt (Windows maakt er hoogstens een per 24 uur): laten weten welk herstelpunt geldt
            if ($hp.Ok -and -not $hp.Nieuw) {
                $script:herstelMelding = "Geen nieuw herstelpunt gemaakt. $($hp.Tekst -replace '; geen nieuw gemaakt\.', '.') Windows maakt er hoogstens een per 24 uur. Dat herstelpunt is van vóór deze wijzigingen, dus je kunt ze er ook mee terugzetten."
                if (-not $script:stil) { try { Show-Toast 'Geen nieuw herstelpunt' $script:herstelMelding } catch { } }
            }
            if (-not $hp.Ok -and $script:stil) { try { Show-Toast 'Geen herstelpunt' "Het herstelpunt kon niet worden gemaakt: $($hp.Tekst). BitFit is toch doorgegaan." } catch { } }
            if (-not $hp.Ok -and -not $script:stil) {
                if (-not (Show-Vraag ("Het herstelpunt kon niet worden gemaakt:`r`n{0}`r`n`r`nToch doorgaan zonder herstelpunt?" -f $hp.Tekst) 'Warning')) {
                    foreach ($t in $taken) { $t.Status = ''; Update-TaakItem $t }
                    $samen = 'Afgebroken voor de start; er is niets gewijzigd.'
                    return
                }
            }
        }

        $voerUit = {
            param($t)
            Show-Module $t.Module
            $script:huidigeTaak = $t
            $script:actieTitel = "$($t.Module.Naam)  ›  $($t.Titel)"
            $script:actieStart = Get-Date
            $script:faseTekst = ''
            $t.Status = 'Bezig...'
            Update-TaakItem $t
            if ($t.Item -and $t.Item.ListView) { $t.Item.EnsureVisible() }
            Write-Log "--- [$($t.Module.Naam)] $($t.Titel)"
            Update-Tellers
            Update-Scherm
            try {
                $res = (& $t.Actie $t.Data | Out-String).Trim()
                $t.Status = 'Gedaan'
                $script:runOk++
            } catch {
                $res = $_.Exception.Message
                $t.Status = 'Mislukt'
                $script:runFout++
            }
            $t.Resultaat = $res
            $t.Duur = (Get-Date) - $script:actieStart
            $script:runDuurSom += $t.Duur.TotalSeconds
            Set-ActieDuurGem $t.Module.Sleutel $t.Duur.TotalSeconds
            Write-Log ('{0}: {1} ({2})' -f $t.Status, $res, (Format-Duur $t.Duur))
            Set-Gekozen $t $false
            $script:runKlaar++
            Update-TaakItem $t
            if ($t.Item -and $t.Item.Selected) { Show-Details $t.Module $t }
            Update-Tellers
        }
        foreach ($t in $taken) {
            if ($script:stopGevraagd) { break }
            & $voerUit $t
        }
        foreach ($t in $taken) { if ($t.Status -eq 'Wacht') { $t.Status = ''; Update-TaakItem $t } }

        # Na het bijwerken opnieuw zoeken: een update maakt soms een volgende zichtbaar (bijvoorbeeld
        # bij Windows Update). Wat nieuw is, meteen ook bijwerken. Hoogstens twee extra rondes, en
        # nooit iets dat in deze run al geprobeerd is.
        $ronde = 0
        try {
        while ($ronde -lt 2 -and -not $script:stopGevraagd -and @($taken | Where-Object { $_.Module -eq $script:modBijwerken -and $_.Status -eq 'Gedaan' }).Count) {
            $ronde++
            $script:actieTitel = 'Software bijwerken: opnieuw zoeken naar updates'
            $script:actieStart = Get-Date
            Set-Status 'Controleren of er na het bijwerken nog nieuwe updates zijn...'
            Write-Log "Na het bijwerken opnieuw zoeken (ronde $ronde)."
            Start-ZoekenUpdates
            # Windows Update kan lang blijven zoeken als het nog met een installatie bezig is (bijvoorbeeld
            # Store-apps of Defender). Na 2 minuten niet meer wachten: het zoeken loopt op de achtergrond door
            # en de lijst van Software bijwerken vult zich daarna vanzelf.
            $zoekTot = (Get-Date).AddMinutes(2)
            while ($script:modBijwerken.Scannen -and (Get-Date) -lt $zoekTot) { Wait-Even 0.5; Test-ZoekenUpdates; if ($script:stopGevraagd) { break } }
            if ($script:stopGevraagd) { break }
            if ($script:modBijwerken.Scannen) {
                $nog = @(); if (-not $script:modBijwerken.Extra.ZoekWG.Handle.IsCompleted) { $nog += 'winget' }; if (-not $script:modBijwerken.Extra.ZoekWU.Handle.IsCompleted) { $nog += 'Windows Update' }
                Write-Log ("Opnieuw zoeken duurt langer dan 2 minuten (nog bezig: {0}); BitFit rondt af en zoekt op de achtergrond verder." -f ($nog -join ' en '))
                break
            }
            $al = @($taken | ForEach-Object { $_.Titel })
            $nieuw = @(Get-GekozenTaken $script:modBijwerken | Where-Object { $_.Titel -notin $al })
            if (-not $nieuw.Count) { Write-Log 'Geen nieuwe updates meer gevonden.'; break }
            Write-Log "Na het bijwerken nog $($nieuw.Count) update(s) gevonden; die worden nu ook bijgewerkt."
            $taken += $nieuw
            $script:runTaken = $taken
            $script:runTotaal = $taken.Count
            foreach ($t in $nieuw) { $t.Status = 'Wacht'; Update-TaakItem $t }
            foreach ($t in $nieuw) {
                if ($script:stopGevraagd) { break }
                & $voerUit $t
            }
            foreach ($t in $nieuw) { if ($t.Status -eq 'Wacht') { $t.Status = ''; Update-TaakItem $t } }
        }
        } catch { Write-Log "Opnieuw zoeken na het bijwerken lukte niet: $($_.Exception.Message)"; $script:modBijwerken.Scannen = $false }

        # Afronden per onderdeel
        $script:huidigeTaak = $null
        foreach ($mod in $Modules) {
            $eigen = @($taken | Where-Object { $_.Module -eq $mod -and $_.Status -in 'Gedaan', 'Mislukt' })
            if ($eigen.Count -eq 0 -or -not $mod.Na) { continue }
            $script:actieTitel = "$($mod.Naam): afronden"
            $script:actieStart = Get-Date
            try { & $mod.Na $eigen } catch { Write-Log ("Afronden {0}: {1} [regel {2}: {3}]" -f $mod.Naam, $_.Exception.Message, $_.InvocationInfo.ScriptLineNumber, ([string]$_.InvocationInfo.Line).Trim()) }
        }

        $duur = (Get-Date) - $script:runStart
        $samen = '{0} van {1} acties uitgevoerd in {2}: {3} gelukt, {4} mislukt.' -f $script:runKlaar, $taken.Count, (Format-Duur $duur), $script:runOk, $script:runFout
        if ($script:runKlaar -lt $taken.Count) { $samen += ' Gestopt op jouw verzoek.' }
        $winst = (Get-VrijeRuimte) - $vrijStart
        if ($winst -ge 50MB) { $samen += ' Vrijgemaakt op {0}: {1}.' -f $env:SystemDrive, (Format-Grootte $winst) }
        try { $rapport = New-Rapport -Taken $taken -Modules $Modules -Duur $duur -Winst $winst -Herstelpunt $hpTekst } catch { Write-Log "Rapport maken mislukt: $($_.Exception.Message)" }
    } finally {
        if ($samen) { $script:vorigeRun = "Vorige keer: $samen"; Write-Log $samen }
        $script:uitvoeren = $false
        $script:huidigeTaak = $null
        $script:stopGevraagd = $false
        if ($script:knopStart) { $script:knopStart.Visible = $true; $script:knopStop.Visible = $false }
        Set-Bezig $false
    }
    if (-not $samen -or $samen -like 'Afgebroken*' -or $samen -like 'Gestopt voor de start*') { return }
    Save-Instellingen   # bewaart ook de gemiddelde duur per onderdeel (voor de tijdschatting)

    # Klaar-melding: na meer dan een minuut een belletje, en een Windows-melding als je iets anders aan het doen bent
    if (-not $script:stil -and $duur -and $duur.TotalSeconds -ge 60) {
        try { Invoke-UpdateBel } catch { }
        $actief = $false
        try { $actief = ([System.Windows.Forms.Form]::ActiveForm -eq $script:form -and $script:form.WindowState -ne 'Minimized') } catch { }
        if (-not $actief) { try { Show-Toast 'BitFit is klaar' $samen } catch { } }
    }

    $redenen = (@($script:herstartReden) | Select-Object -Unique) -join ', '
    if ($script:stil) {
        $melding = "Programma's en Windows: $($script:runOk) gelukt, $($script:runFout) mislukt."
        if ($script:herstartNodig) { $melding += ' Herstart nodig.' }
        if ($script:modBijwerken.Extra.Groot) { $melding += ' Er staat een grote Windows-update klaar.' }
        if ($rapport) { $melding += ' Rapport: Documenten\BitFit\rapporten.' }
        Show-Toast 'BitFit: software is bijgewerkt' $melding
        return
    }
    $bericht = $samen
    if ($script:runFout -gt 0) { $bericht += "`r`n`r`nKlik op een regel met 'Mislukt' om te zien waarom." }
    if ($script:HerstelInfo.Count -gt 0) { $bericht += "`r`n`r`nWijzigingen van Windows versnellen kun je terugdraaien met de knop 'Wijzigingen terugdraaien'." }
    if (@($taken | Where-Object { $_.Status -eq 'Gedaan' -and $_.Data -and $_.Data.Categorie -in 'Opstarten', 'Services' }).Count) {
        $bericht += "`r`n`r`nOpstartprogramma's en services merk je pas na opnieuw opstarten."
    }
    if ($rapport) {
        if (Show-Vraag "$bericht`r`n`r`nRapport bekijken? Het opent in je browser; daar kun je het ook printen of als PDF bewaren." 'Information') { Start-Process $rapport }
    } else {
        Show-Melding $bericht
    }
    if ($script:herstartNodig) {
        if (Show-Vraag "Een herstart is nodig of aangeraden ($redenen).`r`n`r`nNu opnieuw opstarten (over 60 seconden)? Sla eerst je werk op.") {
            Write-Log 'Herstart gestart.'
            & shutdown.exe /r /t 60 /c 'Herstart door BitFit. Afbreken: typ shutdown /a'
            Show-Melding 'De pc start over 60 seconden opnieuw op. Toch niet? Typ in een Terminal: shutdown /a'
        }
    }
}

# Stille modus voor de geplande taak: alles bijwerken zonder venster en zonder vragen
function Invoke-StilBijwerken {
    Write-Log "=== BitFit stille modus: software bijwerken (geplande taak) op $env:COMPUTERNAME ==="
    Remove-OudeLogboeken
    $script:taakTekst = Update-WekelijkseTaak
    Start-ZoekenUpdates
    while ($script:modBijwerken.Scannen) { Start-Sleep -Milliseconds 500; Test-ZoekenUpdates }
    if (@(Get-GekozenTaken $script:modBijwerken).Count -eq 0) {
        Write-Log 'Niets bij te werken.'
        return
    }
    Start-Uitvoeren @($script:modBijwerken)
}
# ================================================================== BitFit zelf bijwerken
# Kijkt op GitHub (vitall-it/BitFit) of er een nieuwere versie is. Een nieuwe versie wordt alleen
# geplaatst als (1) het controlegetal klopt, (2) de handtekening klopt met de sleutel in deze versie,
# (3) het versienummer in het bestand gelijk is aan dat in versie.json en (4) de code zonder fouten
# te lezen is. De vorige versie blijft bewaard als BitFit-vorige.ps1.

$script:blokUpdate = {
    $basis = [string]$args[0]; $huidig = [string]$args[1]; $sleutelXml = [string]$args[2]; $map = [string]$args[3]
    $etagVorig = [string]$args[4]
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
    $wc = New-Object System.Net.WebClient
    $wc.Encoding = [System.Text.Encoding]::UTF8
    $q = $(if ($basis -like 'http*') { "?t=$([DateTime]::UtcNow.Ticks)" } else { '' })

    # De gewone adressen (.../main/...) worden door GitHub tot 5 minuten bewaard. Daarom eerst bij
    # GitHub vragen wat de laatste versie (commit) is, en de bestanden van precies die commit ophalen:
    # die zijn meteen actueel en altijd onderling gelijk. Met de ETag telt een ongewijzigd antwoord
    # niet mee voor de limiet van GitHub (60 vragen per uur per internetaansluiting).
    $etag = $etagVorig
    if ($basis -match '^https://raw\.githubusercontent\.com/([^/]+)/([^/]+)/main/$') {
        $eigenaar = $Matches[1]; $repo = $Matches[2]
        try {
            $req = [System.Net.HttpWebRequest]::Create("https://api.github.com/repos/$eigenaar/$repo/commits/main")
            $req.UserAgent = 'BitFit'
            $req.Accept = 'application/vnd.github.sha'
            $req.Timeout = 20000
            if ($etagVorig) { $req.Headers.Add('If-None-Match', $etagVorig) }
            try {
                $resp = $req.GetResponse()
                $etag = [string]$resp.Headers['ETag']
                $lezer = New-Object System.IO.StreamReader($resp.GetResponseStream())
                $commit = $lezer.ReadToEnd().Trim()
                $resp.Close()
                if ($commit -match '^[0-9a-f]{40}$') { $basis = "https://raw.githubusercontent.com/$eigenaar/$repo/$commit/"; $q = '' }
            } catch [System.Net.WebException] {
                $r = $_.Exception.Response
                if ($r -and [int]$r.StatusCode -eq 304) {
                    # Niets veranderd sinds de vorige keer
                    return [pscustomobject]@{ Status = 'actueel'; Versie = $huidig; Etag = $etagVorig }
                }
            }
        } catch { }
    }
    $wc.Headers.Add('Cache-Control', 'no-cache')
    try { $info = $wc.DownloadString("${basis}versie.json$q") | ConvertFrom-Json }
    catch { return [pscustomobject]@{ Status = 'fout'; Melding = "GitHub niet bereikbaar: $($_.Exception.Message)" } }
    $nieuw = [string]$info.versie
    try { $isNieuwer = ([version]$nieuw -gt [version]$huidig) } catch { return [pscustomobject]@{ Status = 'fout'; Melding = "Onbekend versienummer: $nieuw" } }
    if (-not $isNieuwer) { return [pscustomobject]@{ Status = 'actueel'; Versie = $nieuw; Etag = $etag } }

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
        try { $bytes = $wc.DownloadData("${basis}BitFit.ps1$q") }
        catch { return [pscustomobject]@{ Status = 'fout'; Melding = "Downloaden mislukt: $($_.Exception.Message)" } }
        $hash = (($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') }) -join '')
    }
    if ($hash -ne ([string]$info.sha256).ToLower()) { return [pscustomobject]@{ Status = 'fout'; Melding = "Controlegetal klopt niet (GitHub is misschien nog aan het bijwerken)." } }

    try { $rsa = New-Object System.Security.Cryptography.RSACng } catch { $rsa = [System.Security.Cryptography.RSA]::Create() }
    $rsa.FromXmlString($sleutelXml)
    $tekst = [System.Text.Encoding]::UTF8.GetBytes("BitFit|$nieuw|$hash")
    $ok = $false
    try { $ok = $rsa.VerifyData($tekst, [Convert]::FromBase64String([string]$info.handtekening), [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1) } catch { }
    if (-not $ok) { return [pscustomobject]@{ Status = 'geweigerd'; Melding = "Handtekening van versie $nieuw klopt niet; niet geplaatst." } }

    $code = [System.Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xFEFF)
    if ($code -notmatch ("\`$script:versie = '" + [regex]::Escape($nieuw) + "'")) { return [pscustomobject]@{ Status = 'geweigerd'; Melding = "Versienummer in het bestand is niet $nieuw; niet geplaatst." } }
    $tok = $null; $fouten = $null
    [void][System.Management.Automation.Language.Parser]::ParseInput($code, [ref]$tok, [ref]$fouten)
    if (@($fouten).Count) { return [pscustomobject]@{ Status = 'geweigerd'; Melding = "Versie $nieuw bevat fouten; niet geplaatst." } }

    # Het nummer dat de gebruiker ziet (versieNaam); oudere versies hebben dat niet
    $mn = [regex]::Match($code, "\`$script:versieNaam = '([^']+)'")
    $naam = $(if ($mn.Success) { $mn.Groups[1].Value } else { $nieuw })
    $pad = Join-Path $map 'BitFit-nieuw.ps1'
    [IO.File]::WriteAllBytes($pad, $bytes)
    return [pscustomobject]@{ Status = 'klaar'; Versie = $nieuw; Naam = $naam; Pad = $pad; Datum = [string]$info.datum }
}

# Een fris belletje uit de geluiden die in Windows zelf zitten (C:\Windows\Media). Windows heeft
# geen eigen 'Windows Update'-geluid; dit is de meest heldere bel die er standaard bij zit.
function Invoke-UpdateBel {
    foreach ($n in @('Windows Notify Calendar.wav', 'Windows Notify Messaging.wav', 'Windows Notify System Generic.wav', 'chimes.wav')) {
        $p = Join-Path $env:windir "Media\$n"
        if (Test-Path -LiteralPath $p) {
            try { (New-Object System.Media.SoundPlayer $p).Play(); return } catch { }
        }
    }
    try { [System.Media.SystemSounds]::Asterisk.Play() } catch { }
}

function Test-UpdateMogelijk {
    return ($script:updateSleutel -and $script:updateSleutel -notlike '__*' -and $script:bitfitPad -and -not $script:geenUpdate)
}

# De gedownloade versie op zijn plaats zetten; de huidige blijft als BitFit-vorige.ps1
function Install-BitFitUpdate($Res) {
    $hier = Join-Path $script:map 'BitFit.ps1'
    Copy-Item -LiteralPath $hier -Destination (Join-Path $script:map 'BitFit-vorige.ps1') -Force
    Move-Item -LiteralPath $Res.Pad -Destination $hier -Force
    Write-Log "BitFit $($Res.Naam) (intern $($Res.Versie)) geplaatst (was $script:versieNaam). Vorige versie bewaard als BitFit-vorige.ps1."
}

function Set-VersieStatus([string]$Tekst, $Kleur, [string]$Tip = '') {
    if (-not $script:versieStatus) { return }
    $script:versieStatus.Text = $Tekst
    $script:versieStatus.ForeColor = $Kleur
    if ($script:tipsZij) { $script:tipsZij.SetToolTip($script:versieStatus, $Tip) }
}

function Start-UpdateZoeken {
    $stil = [bool]$script:updateStil
    $script:updateStil = $false
    if (-not (Test-UpdateMogelijk)) { return }
    if ($script:updateTaak) { return }
    # Al een nieuwe versie geplaatst? Niet nog eens: dan zou BitFit-vorige.ps1 de nieuwe versie worden
    if ($script:updateGeplaatst) {
        if ($script:updateHandmatig) { $script:updateHandmatig = $false; Show-Melding "Versie $script:updateGeplaatst staat al klaar. Klik linksonder op de oranje tekst om BitFit opnieuw te starten." }
        return
    }
    $script:rsUpdate = New-Werkruimte
    $script:updateTaak = Start-InWerkruimte $script:rsUpdate $script:blokUpdate @($script:updateBasis, $script:versie, $script:updateSleutel, $script:map, [string]$script:updateEtag)
    # Bij de controle elke 3 minuten de regel linksonder niet laten knipperen
    if (-not $stil) { Set-VersieStatus 'Zoeken naar een nieuwe versie...' $script:kMint }
}

# Wordt elke seconde aangeroepen; $Handmatig = melding ook als er niets nieuws is
function Test-UpdateZoeken {
    if (-not $script:updateTaak -or -not $script:updateTaak.Handle.IsCompleted) { return }
    $r = Receive-Werkruimte $script:updateTaak
    $script:updateTaak = $null
    try { $script:rsUpdate.Dispose() } catch { }
    $res = @($r.Uit | Where-Object { $_ -and $_.Status } | Select-Object -First 1)
    $handmatig = $script:updateHandmatig
    $script:updateHandmatig = $false
    if (-not $res.Count) {
        # Bij een stille herhaling (geen internet even) de lichtblauwe melding laten staan
        if (-not $script:laatstActueel -or $handmatig) { Set-VersieStatus 'Nieuwe versie zoeken lukte niet' $script:kMint ([string]$r.Fout) }
        Write-Log "Nieuwe versie zoeken mislukt: $($r.Fout)"
        if ($handmatig) { Show-Melding "Zoeken naar een nieuwe versie lukte niet: $($r.Fout)" 'Warning' }
        return
    }
    $res = $res[0]
    switch ($res.Status) {
        'actueel' {
            $script:laatstActueel = Get-Date
            if ($res.Etag) { $script:updateEtag = [string]$res.Etag }
            Set-VersieStatus ([string][char]0x2713 + ' Je hebt de nieuwste versie') $script:kLichtblauw ("Gecontroleerd om {0:HH:mm} op github.com/vitall-it/BitFit." -f (Get-Date))
            if ($handmatig) { Show-Melding "Je hebt de nieuwste versie van BitFit ($script:versieNaam)." }
        }
        'klaar' {
            try {
                Install-BitFitUpdate $res
                $script:updateGeplaatst = $res.Versie
                $script:updateLink.Text = "BitFit $($res.Naam) beschikbaar`r`nHerstart BitFit"
                Invoke-UpdateBel
                if (-not $script:updateLink.Visible) {
                    $script:updateLink.Visible = $true
                    $script:zijOnder.Height += $script:updateLink.Height
                }
            } catch {
                Write-Log "Nieuwe versie plaatsen mislukt: $($_.Exception.Message)"
                if ($handmatig) { Show-Melding "De nieuwe versie kon niet worden geplaatst: $($_.Exception.Message)" 'Warning' }
            }
        }
        default {
            Set-VersieStatus 'Nieuwe versie niet geplaatst' $script:kMint ([string]$res.Melding)
            Write-Log "Nieuwe versie: $($res.Melding)"
            if ($handmatig) { Show-Melding $res.Melding 'Warning' }
        }
    }
}

function Start-BitFitOpnieuw {
    if ($script:bezig -or $script:uitvoeren) { Show-Melding 'BitFit is nog bezig. Herstart als het klaar is.'; return }
    Start-Process -FilePath $script:psExe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $script:map 'BitFit.ps1')`""
    [Environment]::Exit(0)
}

# Stille modus: eerst zelf bijwerken, dan met de nieuwe versie verder
function Invoke-StilZelfUpdate {
    if (-not (Test-UpdateMogelijk)) { return }
    try {
        $rs = New-Werkruimte
        $r = Invoke-InWerkruimte $rs $script:blokUpdate @($script:updateBasis, $script:versie, $script:updateSleutel, $script:map, [string]$script:updateEtag)
        $rs.Dispose()
        $res = @($r.Uit | Where-Object { $_ -and $_.Status } | Select-Object -First 1)
        if (-not $res.Count) { Write-Log "Nieuwe versie zoeken mislukt: $($r.Fout)"; return }
        if ($res[0].Status -eq 'klaar') {
            Install-BitFitUpdate $res[0]
            Start-Process -FilePath $script:psExe -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $script:map 'BitFit.ps1')`" -Bijwerken -Stil -GeenUpdate"
            exit
        } elseif ($res[0].Status -ne 'actueel') { Write-Log "Nieuwe versie: $($res[0].Melding)" }
    } catch { Write-Log "Nieuwe versie zoeken: $($_.Exception.Message)" }
}

# ================================================================== stille modus: geen venster
if ($script:stil) {
    Invoke-StilZelfUpdate
    try { Invoke-StilBijwerken } catch { Write-Log "FOUT in stille modus: $_" }
    exit
}

# ================================================================== venster
# Eigen taakbalk-identiteit. Zonder deze regel ziet Windows BitFit als 'PowerShell' en toont het
# in de taakbalk het PowerShell-pictogram; met een eigen id gebruikt de taakbalk het BitFit-pictogram
# van het venster. Aangeroepen via een tijdelijke koppeling in het geheugen (geen Add-Type, geen
# bestand op schijf, dus geen probleem met Smart App Control).
function Set-TaakbalkId([string]$Id) {
    try {
        $naam = New-Object System.Reflection.AssemblyName('BitFitTaakbalk')
        $asm = [System.Reflection.Emit.AssemblyBuilder]::DefineDynamicAssembly($naam, [System.Reflection.Emit.AssemblyBuilderAccess]::Run)
        $mb = $asm.DefineDynamicModule('BitFitTaakbalk')
        $tb = $mb.DefineType('BitFitShell32', [System.Reflection.TypeAttributes]'Public, Class')
        $m = $tb.DefinePInvokeMethod('SetCurrentProcessExplicitAppUserModelID', 'shell32.dll',
            [System.Reflection.MethodAttributes]'Public, Static, PinvokeImpl', [System.Reflection.CallingConventions]::Standard,
            [int], [Type[]]@([string]), [System.Runtime.InteropServices.CallingConvention]::Winapi, [System.Runtime.InteropServices.CharSet]::Unicode)
        $m.SetImplementationFlags([System.Reflection.MethodImplAttributes]::PreserveSig)
        $type = $tb.CreateType()
        $hr = $type.GetMethod('SetCurrentProcessExplicitAppUserModelID').Invoke($null, @($Id))
        if ($hr -ne 0) { Write-Log ("Taakbalk-id instellen gaf code {0:X8}" -f $hr) }
    } catch { Write-Log "Taakbalk-id instellen lukte niet: $($_.Exception.Message)" }
}
if (-not $script:taakbalkGezet) { Set-TaakbalkId 'VitAllIT.BitFit' }

[System.Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object System.Windows.Forms.Form
$script:form = $form
$form.Text = "BitFit $script:versieNaam"
$form.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96)
$form.AutoScaleMode = 'Dpi'
$form.Font = $script:fNormaal
$form.BackColor = $script:kWit
$form.ClientSize = New-Object System.Drawing.Size(1240, 760)
$form.MinimumSize = New-Object System.Drawing.Size(1060, 640)
$form.StartPosition = 'CenterScreen'
$icoPad = Join-Path $script:map 'BitFit.ico'
if (Test-Path -LiteralPath $icoPad) { try { $form.Icon = New-Object System.Drawing.Icon($icoPad) } catch { } }

$g0 = $form.CreateGraphics()
$script:schaal = [double]($g0.DpiX / 96.0)
$g0.Dispose()
function S([double]$Waarde) { return [int][Math]::Round($Waarde * $script:schaal) }

$script:oranjeKwast = New-Object System.Drawing.SolidBrush($script:kOranje)
$script:animatie = $true
$script:klok = [System.Diagnostics.Stopwatch]::StartNew()

function New-Knop([string]$Tekst, [scriptblock]$Klik, [switch]$Primair) {
    $k = New-Object System.Windows.Forms.Button
    $k.Text = $Tekst
    $k.AutoSize = $true
    $k.AutoSizeMode = 'GrowAndShrink'
    $k.FlatStyle = 'Flat'
    $k.Padding = New-Object System.Windows.Forms.Padding(10, 4, 10, 4)
    $k.Margin = New-Object System.Windows.Forms.Padding(0, 0, 8, 0)
    $k.Cursor = [System.Windows.Forms.Cursors]::Hand
    if ($Primair) {
        $k.BackColor = $script:kDonkerblauw
        $k.ForeColor = $script:kWit
        $k.Font = $script:fKnop
        $k.FlatAppearance.BorderSize = 0
        $k.FlatAppearance.MouseOverBackColor = $script:kPetrol
    } else {
        $k.BackColor = $script:kWit
        $k.ForeColor = $script:kDonkerblauw
        $k.FlatAppearance.BorderColor = $script:kDonkerblauw
        $k.FlatAppearance.BorderSize = 1
        $k.FlatAppearance.MouseOverBackColor = $script:kTintBlauw
    }
    if ($Klik) { $k.add_Click($Klik) }
    # Platte knoppen zien er uitgeschakeld bijna hetzelfde uit; daarom zelf grijs maken
    $k.add_EnabledChanged({
        param($afz, $e)
        $primair = ($afz.FlatAppearance.BorderSize -eq 0)
        if ($afz.Enabled) {
            $afz.BackColor = $(if ($primair) { $script:kDonkerblauw } else { $script:kWit })
            $afz.FlatAppearance.BorderColor = $script:kDonkerblauw
        } else {
            $afz.BackColor = $(if ($primair) { $script:kUit } else { $script:kWit })
            $afz.FlatAppearance.BorderColor = $script:kUit
        }
    })
    return $k
}

# ------------------------------------------------------------------ kopbalk: logo, hardware, grafieken
$kop = New-Object System.Windows.Forms.Panel
$kop.Dock = 'Top'
$kop.Height = 96
$kop.BackColor = $script:kWit
$script:kop = $kop

$kopLijn = New-Object System.Windows.Forms.Panel
$kopLijn.Dock = 'Bottom'
$kopLijn.Height = 1
$kopLijn.BackColor = $script:kLijn
$kop.Controls.Add($kopLijn)

# Logo met springende stippen (om beurten, zoals het Alias-logo)
$script:logoBeeld = $null
$logoPad = Join-Path $script:map 'BitFit-logo-zonder-punten.png'
# Afbeeldingen via het geheugen laden: Image.FromFile houdt het bestand vast, waardoor
# opnieuw installeren of bijwerken het niet kan vervangen zolang BitFit open staat.
function Get-Beeld([string]$Pad) {
    $ms = New-Object System.IO.MemoryStream(, [IO.File]::ReadAllBytes($Pad))
    return [System.Drawing.Image]::FromStream($ms)
}
if (Test-Path -LiteralPath $logoPad) { try { $script:logoBeeld = Get-Beeld $logoPad } catch { } }
$script:sprongKf = @(@(0.0, 0.0), @(0.74, 0.0), @(0.79, -0.32), @(0.84, 0.0), @(0.88, -0.12), @(0.92, 0.0), @(1.0, 0.0))
function Get-Sprong([double]$f) {
    for ($i = 0; $i -lt 6; $i++) {
        $a = $script:sprongKf[$i]; $b = $script:sprongKf[$i + 1]
        if ($f -ge $a[0] -and $f -le $b[0]) {
            if ($b[0] -eq $a[0]) { return $a[1] }
            $t = ($f - $a[0]) / ($b[0] - $a[0])
            $e = $(if ($t -lt 0.5) { 4 * $t * $t * $t } else { 1 - [Math]::Pow(-2 * $t + 2, 3) / 2 })
            return $a[1] + ($b[1] - $a[1]) * $e
        }
    }
    return 0.0
}

$script:logoPaneel = New-GladPaneel
$script:logoPaneel.Location = New-Object System.Drawing.Point(22, 8)
$script:logoPaneel.Size = New-Object System.Drawing.Size(170, 80)
$script:logoPaneel.BackColor = $script:kWit
$script:logoPaneel.Cursor = [System.Windows.Forms.Cursors]::Hand
$script:logoPaneel.add_Click({ try { Start-Process 'https://bitfit.vitall.nu' } catch { } })
$script:logoPaneel.add_Paint({
    param($afz, $e)
    try {
        $g = $e.Graphics
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $beeld = $script:logoBeeld
        if (-not $beeld) {
            [System.Windows.Forms.TextRenderer]::DrawText($g, 'BitFit', (New-Object System.Drawing.Font('Segoe UI', 24, [System.Drawing.FontStyle]::Bold)), (New-Object System.Drawing.Point(0, 20)), $script:kDonkerblauw)
            return
        }
        $h = [single]($afz.ClientSize.Height * 0.56)
        $w = [single]($h * $beeld.Width / $beeld.Height)
        if ($w -gt $afz.ClientSize.Width) { $w = [single]$afz.ClientSize.Width; $h = [single]($w * $beeld.Height / $beeld.Width) }
        $x = [single]0
        $y = [single](($afz.ClientSize.Height - $h) / 2 + $h * 0.14)
        $g.DrawImage($beeld, $x, $y, $w, $h)
        $em = [double]$h * 1000.0 / 980.0
        $tijd = $script:klok.Elapsed.TotalSeconds
        $fx = @(0.3388, 0.8004)
        for ($i = 0; $i -lt 2; $i++) {
            $dy = 0.0
            if ($script:animatie) {
                $fase = ((($tijd - 0.5 * $i) % 4.8) + 4.8) % 4.8 / 4.8
                $dy = Get-Sprong $fase
            }
            $r = [single](0.0879 * $h)
            $cx = [single]($x + $fx[$i] * $w)
            $cy = [single]($y + 0.2164 * $h + $dy * $em)
            $g.FillEllipse($script:oranjeKwast, [single]($cx - $r), [single]($cy - $r), [single](2 * $r), [single](2 * $r))
        }
    } catch { }
})
$kop.Controls.Add($script:logoPaneel)

# Hardware
$script:hwLabels = @()
for ($i = 0; $i -lt 4; $i++) {
    $l = New-Object System.Windows.Forms.Label
    $l.AutoSize = $false
    $l.AutoEllipsis = $true
    $l.Font = $(if ($i -eq 0) { $script:fTegel } else { $script:fNormaal })
    $l.ForeColor = $(if ($i -eq 0) { $script:kDonkerblauw } else { $script:kZacht })
    $l.Location = New-Object System.Drawing.Point(214, (22 + $i * 22))
    $l.Size = New-Object System.Drawing.Size(420, 20)
    $l.Text = $(if ($i -eq 0) { 'Hardware bekijken...' } else { '' })
    $kop.Controls.Add($l)
    $script:hwLabels += $l
}

# Prestatiegrafieken (zoals Taakbeheer)
$script:grafieken = @()
foreach ($def in @(@('CPU', '#1E439B'), @('Geheugen', '#38839E'), @('Schijf', '#2E9E8C'), @('Netwerk', '#FF7F27'))) {
    $p = New-GladPaneel
    $p.Size = New-Object System.Drawing.Size(136, 80)
    $p.BackColor = $script:kWit
    $p.Tag = @{ Titel = $def[0]; Kleur = (Get-Kleur $def[1]); Waarden = (New-Object System.Collections.Generic.List[double]); Max = 100.0; Tekst = '' }
    $p.add_Paint({
        param($afz, $e)
        try {
            $d = $afz.Tag
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $w = $afz.ClientSize.Width; $h = $afz.ClientSize.Height
            $boven = [int]($h * 0.25)
            [System.Windows.Forms.TextRenderer]::DrawText($g, $d.Titel, $script:fVet, (New-Object System.Drawing.Point(0, 0)), $script:kTekst)
            [System.Windows.Forms.TextRenderer]::DrawText($g, $d.Tekst, $script:fKlein, (New-Object System.Drawing.Rectangle(0, 1, ($w - 1), $boven)), $script:kZacht,
                ([System.Windows.Forms.TextFormatFlags]::Right -bor [System.Windows.Forms.TextFormatFlags]::Top -bor [System.Windows.Forms.TextFormatFlags]::EndEllipsis))
            $gh = $h - $boven - 1
            $rand = New-Object System.Drawing.Pen($d.Kleur, 1)
            $raster = New-Object System.Drawing.Pen($script:kTintBlauw, 1)
            for ($r = 1; $r -lt 4; $r++) { $yy = $boven + [int]($gh * $r / 4); $g.DrawLine($raster, 1, $yy, $w - 2, $yy) }
            $n = $d.Waarden.Count
            if ($n -ge 2) {
                $max = [double]$d.Max
                if ($max -le 0) { $max = 1 }
                $punten = New-Object System.Collections.Generic.List[System.Drawing.PointF]
                $stap = ($w - 2) / 59.0
                $begin = 60 - $n
                for ($i = 0; $i -lt $n; $i++) {
                    $v = [Math]::Min(1.0, [Math]::Max(0.0, $d.Waarden[$i] / $max))
                    $punten.Add((New-Object System.Drawing.PointF([single](1 + ($begin + $i) * $stap), [single]($boven + $gh - $v * ($gh - 2)))))
                }
                $vlak = New-Object System.Collections.Generic.List[System.Drawing.PointF]
                $vlak.AddRange($punten)
                $vlak.Add((New-Object System.Drawing.PointF($punten[$punten.Count - 1].X, [single]($boven + $gh))))
                $vlak.Add((New-Object System.Drawing.PointF($punten[0].X, [single]($boven + $gh))))
                $kwast = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(45, $d.Kleur))
                $g.FillPolygon($kwast, $vlak.ToArray())
                $lijn = New-Object System.Drawing.Pen($d.Kleur, [single](1.5 * $script:schaal))
                $g.DrawLines($lijn, $punten.ToArray())
                $kwast.Dispose(); $lijn.Dispose()
            }
            $g.DrawRectangle($rand, 0, $boven, $w - 1, $gh)
            $rand.Dispose(); $raster.Dispose()
        } catch { }
    })
    # Klikken op een grafiek verbergt de grafieken
    $p.Cursor = [System.Windows.Forms.Cursors]::Hand
    $p.add_Click({ Set-Grafieken $false })
    $kop.Controls.Add($p)
    $script:grafieken += $p
}
$script:tipsGraf = New-Object System.Windows.Forms.ToolTip
foreach ($p in $script:grafieken) { $script:tipsGraf.SetToolTip($p, "Klik om de grafieken te verbergen.") }

# Grafieken tonen: een vast pictogram rechtsboven (een klein grafiekje), alleen zichtbaar als de
# grafieken verborgen zijn. Verbergen gaat door op een grafiek te klikken.
$script:grafLink = New-GladPaneel
$script:grafLink.Size = New-Object System.Drawing.Size((S 46), (S 34))
$script:grafLink.BackColor = $script:kWit
$script:grafLink.Cursor = [System.Windows.Forms.Cursors]::Hand
$script:grafLink.Tag = @{ Over = $false }
$script:grafLink.add_MouseEnter({ $script:grafLink.Tag.Over = $true; $script:grafLink.Invalidate() })
$script:grafLink.add_MouseLeave({ $script:grafLink.Tag.Over = $false; $script:grafLink.Invalidate() })
$script:grafLink.add_Paint({
    param($afz, $e)
    try {
        $g = $e.Graphics
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $w = $afz.ClientSize.Width; $h = $afz.ClientSize.Height
        $over = $afz.Tag.Over
        $vlak = New-Object System.Drawing.SolidBrush($(if ($over) { $script:kTintBlauw } else { $script:kWit }))
        $g.FillRectangle($vlak, 0, 0, $w, $h)
        $rand = New-Object System.Drawing.Pen($(if ($over) { $script:kOranje } else { $script:kDonkerblauw }), [single](1.5 * $script:schaal))
        $g.DrawRectangle($rand, 1, 1, $w - 3, $h - 3)
        # Een lijn die op en neer gaat, zoals in Taakbeheer
        $f = [Math]::Min($w, $h) / 34.0
        $pt = @(@(6, 24), @(13, 17), @(18, 21), @(24, 10), @(30, 15), @(38, 7))
        $punten = [System.Drawing.PointF[]]@($pt | ForEach-Object { New-Object System.Drawing.PointF([single]($_[0] * $w / 46.0), [single]($_[1] * $h / 34.0)) })
        $vulPunten = New-Object System.Collections.Generic.List[System.Drawing.PointF]
        $vulPunten.AddRange($punten)
        $vulPunten.Add((New-Object System.Drawing.PointF($punten[-1].X, [single]($h - 5))))
        $vulPunten.Add((New-Object System.Drawing.PointF($punten[0].X, [single]($h - 5))))
        $kwast = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(60, $script:kOranje))
        $g.FillPolygon($kwast, $vulPunten.ToArray())
        $lijn = New-Object System.Drawing.Pen($script:kOranje, [single](2.2 * $f))
        $lijn.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
        $g.DrawLines($lijn, $punten)
        $vlak.Dispose(); $rand.Dispose(); $kwast.Dispose(); $lijn.Dispose()
    } catch { }
})
$script:grafLink.add_Click({ Set-Grafieken $true })
$kop.Controls.Add($script:grafLink)
$script:tipsGraf.SetToolTip($script:grafLink, 'Prestatiegrafieken tonen (processor, geheugen, schijf en netwerk)')
$script:tipsGraf.SetToolTip($script:logoPaneel, 'bitfit.vitall.nu openen')

function Set-Grafieken([bool]$Aan) {
    $script:instellingen.Grafieken = $Aan
    foreach ($p in $script:grafieken) { $p.Visible = $Aan }
    # De link staat alleen rechtsboven als de grafieken verborgen zijn; verbergen gaat door op een grafiek te klikken
    $script:grafLink.Visible = -not $Aan
    $script:grafPauze = $false
    $script:netVorig = Get-NetwerkBytes; $script:netTijd = Get-Date
    Set-KopIndeling
}

function Set-KopIndeling {
    $w = $script:kop.ClientSize.Width
    $h = $script:kop.ClientSize.Height
    $tb = S 104; $th = S 64; $tus = S 8; $rechts = S 22
    $x = $w - $rechts - 4 * $tb - 3 * $tus
    for ($i = 0; $i -lt 4; $i++) {
        $script:grafieken[$i].SetBounds(($x + $i * ($tb + $tus)), [int](($h - $th) / 2), $tb, $th)
    }
    # Tekst dicht bij het logo: het paneel zo breed als het getekende logo
    $logoB = $(if ($script:logoBeeld) { [int]($script:logoPaneel.ClientSize.Height * 0.56 * $script:logoBeeld.Width / $script:logoBeeld.Height) + 2 } else { S 150 })
    $script:logoPaneel.Width = [Math]::Min((S 170), $logoB)
    $links = $script:logoPaneel.Right + (S 26)
    $linkX = $w - $rechts - $script:grafLink.Width
    $script:grafLink.Location = New-Object System.Drawing.Point($linkX, (S 12))
    $eind = $(if ($script:instellingen.Grafieken) { $x - (S 16) } else { $linkX - (S 16) })
    $breed = [Math]::Max((S 120), $eind - $links)
    for ($i = 0; $i -lt 4; $i++) { $script:hwLabels[$i].SetBounds($links, ((S 8) + $i * (S 20)), $breed, (S 20)) }
}
$kop.add_Resize({ Set-KopIndeling })

# ------------------------------------------------------------------ hardware en prestaties meten
$script:pcSchijf = $null
$script:pcCpu = $null
$script:infoKlaar = $false

function Get-SchijfActief {
    if (-not $script:infoKlaar) { return $null }
    if ($script:pcSchijf) {
        try { return [Math]::Max(0.0, [Math]::Min(100.0, 100.0 - $script:pcSchijf.NextValue())) } catch { $script:pcSchijf = $null }
    }
    try {
        $d = Get-CimInstance Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Filter "Name='_Total'" -ErrorAction Stop
        return [Math]::Max(0.0, [Math]::Min(100.0, 100.0 - [double]$d.PercentIdleTime))
    } catch { return 0.0 }
}

function Get-NetwerkBytes {
    $som = [double]0
    foreach ($n in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($n.OperationalStatus -ne 'Up') { continue }
        if ([string]$n.NetworkInterfaceType -in 'Loopback', 'Tunnel') { continue }
        try { $s = $n.GetIPStatistics(); $som += [double]$s.BytesReceived + [double]$s.BytesSent } catch { }
    }
    return $som
}

function Get-CpuProcent {
    if (-not $script:infoKlaar) { return $null }
    if ($script:pcCpu) {
        try { return [Math]::Max(0.0, [Math]::Min(100.0, [double]$script:pcCpu.NextValue())) } catch { $script:pcCpu = $null }
    }
    try {
        $c = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction Stop
        return [double]$c.PercentProcessorTime
    } catch { return 0.0 }
}

$script:computerInfo = $null
try { $script:computerInfo = New-Object Microsoft.VisualBasic.Devices.ComputerInfo } catch { }
function Get-Geheugen {
    # [procent in gebruik, GB in gebruik, GB totaal]
    try {
        $tot = [double]$script:computerInfo.TotalPhysicalMemory
        $vrij = [double]$script:computerInfo.AvailablePhysicalMemory
        if ($tot -le 0) { throw 'geen' }
    } catch {
        $os = Get-CimInstance Win32_OperatingSystem
        $tot = [double]$os.TotalVisibleMemorySize * 1KB
        $vrij = [double]$os.FreePhysicalMemory * 1KB
    }
    return @((($tot - $vrij) / $tot * 100), (($tot - $vrij) / 1GB), ($tot / 1GB))
}

$script:netVorig = Get-NetwerkBytes
$script:netTijd = Get-Date

$script:rsInfo = $null
$script:infoTaak = $null
$script:blokInfo = {
    # Hardware verandert zelden: alleen lezen als er geen recente opgeslagen versie is (of op verzoek)
    $hw = $(if ($args[3]) { $null } else { Get-HardwareInfo })
    $live = $null
    try {
        $di = New-Object IO.DriveInfo $env:SystemDrive
        $boot = (Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime
        $live = [pscustomobject]@{ Vrij = (Format-Grootte $di.AvailableFreeSpace); Dagen = [Math]::Floor(((Get-Date) - $boot).TotalDays) }
    } catch { }
    $taak = Update-WekelijkseTaak
    $taakAan = $null
    try { $taakAan = ([string](Get-ScheduledTask -TaskName 'BitFit - software bijwerken (wekelijks)' -ErrorAction Stop).State -ne 'Disabled') } catch { }
    $pcCpu = $null; $pcSchijf = $null
    try { $pcCpu = New-Object System.Diagnostics.PerformanceCounter('Processor', '% Processor Time', '_Total'); [void]$pcCpu.NextValue() } catch { $pcCpu = $null }
    try { $pcSchijf = New-Object System.Diagnostics.PerformanceCounter('PhysicalDisk', '% Idle Time', '_Total'); [void]$pcSchijf.NextValue() } catch { $pcSchijf = $null }
    [pscustomobject]@{ Hw = $hw; Live = $live; Taak = $taak; TaakAan = $taakAan; PcCpu = $pcCpu; PcSchijf = $pcSchijf }
}
# Opgeslagen hardware-info (hoogstens 7 dagen oud) meteen tonen, met de vrije ruimte en de tijd
# sinds het opstarten van nu
function Get-HwCache {
    try {
        $c = @($script:instellingen['HwCache'])
        $d = [datetime]::Parse([string]$script:instellingen['HwDatum'], [Globalization.CultureInfo]::InvariantCulture)
        if ($c.Count -eq 4 -and $c[0] -and [int]$script:instellingen['HwOpmaak'] -ge 2 -and $d -gt (Get-Date).AddDays(-7)) { return $c }
    } catch { }
    return $null
}
function Set-HwLabels([string[]]$Regels, $Live) {
    # Een kopie: anders verandert de opgeslagen hardware-info mee. Snelheden die 2.35 erin zette, gaan eruit.
    $r = [string[]]@($Regels | ForEach-Object { [string]$_ -replace '(, [\d.,]+ MB/s)+(, traag)?\)', ')' })
    if ($Live -and $r.Count -eq 4) {
        $r[3] = [regex]::Replace([string]$r[3], 'aan sinds \d+ dag\(en\)', ('aan sinds ' + $Live.Dagen + ' dag(en)'))
    }
    # Past een regel niet, dan eindigt hij op '...' en toont Windows de hele tekst als je erop wijst
    for ($i = 0; $i -lt 4; $i++) { $script:hwLabels[$i].Text = [string]$r[$i] }
    $script:hwInfo = $r
}
function Start-Info([switch]$Vers) {
    if ($script:infoTaak) { return }
    $cache = $(if ($Vers) { $null } else { Get-HwCache })
    if ($cache) { Set-HwLabels $cache $null }
    elseif ($Vers) { $script:hwLabels[0].Text = 'Hardware opnieuw bekijken...' }
    $script:rsInfo = New-Werkruimte
    $code = "`$script:map = `$args[0]; `$script:psExe = `$args[1]; `$script:logBestand = `$args[2]`n" +
        (Get-FunctieCode @('Get-HardwareInfo', 'Format-Grootte', 'Update-WekelijkseTaak', 'Write-Log')) + "`n" + $script:blokInfo.ToString()
    $script:infoTaak = Start-InWerkruimte $script:rsInfo ([scriptblock]::Create($code)) @($script:map, $script:psExe, $script:logBestand, [bool]$cache)
}

function Test-Info {
    if (-not $script:infoTaak -or -not $script:infoTaak.Handle.IsCompleted) { return }
    $r = Receive-Werkruimte $script:infoTaak
    $script:infoTaak = $null
    $info = $(if ($r.Uit.Count) { $r.Uit[0] } else { $null })
    if ($info) {
        if ($info.Hw -and $info.Hw[1]) {
            Set-HwLabels @($info.Hw) $null
            $script:instellingen['HwCache'] = @($info.Hw); $script:instellingen['HwDatum'] = (Get-Date).ToString('s'); $script:instellingen['HwOpmaak'] = 2; Save-Instellingen
            Write-Log "Hardware: $($info.Hw -join ' | ')"
        } else {
            $c = Get-HwCache
            if ($c) { Set-HwLabels $c $info.Live }
        }
        $script:taakTekst = [string]$info.Taak
        if ($null -ne $info.TaakAan) {
            $script:weekVinkLaden = $true
            $script:weekVink.Checked = [bool]$info.TaakAan
            $script:weekVink.Enabled = $true
            $script:weekVinkLaden = $false
        } else {
            $script:tipsZij.SetToolTip($script:weekVink, "De geplande taak kon niet worden gelezen of aangemaakt: $($script:taakTekst)")
        }
        $script:pcCpu = $info.PcCpu
        $script:pcSchijf = $info.PcSchijf
        $bw = $script:modBijwerken
        if ($bw.Gescand -and $bw.Info -notlike '*Wekelijks*') { $bw.Info = "$($bw.Info) $($script:taakTekst)"; if (-not $bw.Scannen) { $bw.InfoLabel.Text = $bw.Info } }
    } else {
        $script:hwLabels[0].Text = 'Hardware kon niet worden gelezen.'
        Write-Log "Hardware lezen: $($r.Fout)"
    }
    $script:infoKlaar = $true
    try { $script:rsInfo.Dispose() } catch { }
    Write-Opstart 'hardware-info'
}

function Add-Meting($Paneel, [double]$Waarde, [string]$Tekst) {
    $d = $Paneel.Tag
    $d.Waarden.Add($Waarde)
    while ($d.Waarden.Count -gt 60) { $d.Waarden.RemoveAt(0) }
    $d.Tekst = $Tekst
    $Paneel.Invalidate()
}

function Update-Prestaties {
    if (-not $script:instellingen.Grafieken) { return }
    # De grafieken lopen altijd door, ook als BitFit bezig is
    if ($script:grafPauze) {
        $script:grafPauze = $false
        $script:netVorig = Get-NetwerkBytes; $script:netTijd = Get-Date
    }
    $cpu = Get-CpuProcent
    if ($null -ne $cpu) { Add-Meting $script:grafieken[0] $cpu ('{0:N0}%' -f $cpu) }
    $mem = Get-Geheugen
    Add-Meting $script:grafieken[1] $mem[0] ('{0:N0}%' -f $mem[0])
    $sch = Get-SchijfActief
    if ($null -ne $sch) { Add-Meting $script:grafieken[2] $sch ('{0:N0}%' -f $sch) }
    $nu = Get-Date
    $bytes = Get-NetwerkBytes
    $sec = [Math]::Max(0.2, ($nu - $script:netTijd).TotalSeconds)
    $mbit = [Math]::Max(0.0, ($bytes - $script:netVorig) * 8 / 1e6 / $sec)
    $script:netVorig = $bytes; $script:netTijd = $nu
    $netDat = $script:grafieken[3].Tag
    $hoogste = 1.0
    foreach ($v in $netDat.Waarden) { if ($v -gt $hoogste) { $hoogste = $v } }
    if ($mbit -gt $hoogste) { $hoogste = $mbit }
    $netDat.Max = $hoogste * 1.15
    Add-Meting $script:grafieken[3] $mbit $(if ($mbit -ge 10) { '{0:N0} Mb/s' -f $mbit } else { '{0:N1} Mb/s' -f $mbit })
}

# ------------------------------------------------------------------ linkerbalk met de drie onderdelen
$zij = New-Object System.Windows.Forms.Panel
$zij.Dock = 'Left'
$zij.Width = 236
$zij.BackColor = $script:kDonkerblauw

$zijOnder = New-Object System.Windows.Forms.Panel
$zijOnder.Dock = 'Bottom'
$zijOnder.Height = 230
$zijOnder.BackColor = $script:kDonkerblauw
$zijOnder.Padding = New-Object System.Windows.Forms.Padding(20, 8, 12, 10)

function New-ZijLink([string]$Tekst, [scriptblock]$Klik) {
    $l = New-Object System.Windows.Forms.LinkLabel
    $l.Text = $Tekst
    $l.Dock = 'Top'
    $l.Height = 22
    $l.LinkColor = $script:kWit
    $l.ActiveLinkColor = $script:kOranje
    $l.VisitedLinkColor = $script:kWit
    $l.LinkBehavior = 'HoverUnderline'
    $l.add_LinkClicked($Klik)
    return $l
}
# Versie met een klein VitAll IT-logo ernaast. Het logo is gemaakt voor een lichte
# achtergrond en mag niet anders gekleurd worden; daarom een klein wit vlakje.
$versieRij = New-Object System.Windows.Forms.Panel
$versieRij.Dock = 'Bottom'
$versieRij.Height = 28
$versieLabel = New-Object System.Windows.Forms.Label
$versieLabel.Text = "BitFit $script:versieNaam  ·  $script:versieDatum"
$versieLabel.Dock = 'Fill'
$versieLabel.TextAlign = 'MiddleLeft'
$versieLabel.ForeColor = $script:kMint
$versieLabel.Font = $script:fKlein
$vitallPad = Join-Path $script:map 'vitall-it-logo.png'
if (Test-Path -LiteralPath $vitallPad) {
    $vitallVlak = New-Object System.Windows.Forms.Panel
    $vitallVlak.Dock = 'Right'
    $vitallVlak.Width = 62
    $vitallVlak.BackColor = $script:kWit
    $vitallVlak.Padding = New-Object System.Windows.Forms.Padding(4, 3, 4, 3)
    $vitallLogo = New-Object System.Windows.Forms.PictureBox
    $vitallLogo.Dock = 'Fill'
    $vitallLogo.SizeMode = 'Zoom'
    $vitallLogo.BackColor = $script:kWit
    try { $vitallLogo.Image = Get-Beeld $vitallPad } catch { }
    $vitallVlak.Controls.Add($vitallLogo)
    $versieRij.Controls.Add($vitallVlak)
} else {
    $versieLabel.Text = "BitFit $script:versieNaam  ·  VitAll IT"
}
$versieRij.Controls.Add($versieLabel)
$versieLabel.BringToFront()
$zijOnder.Controls.Add($versieRij)

$alleenBestaand = New-Object System.Windows.Forms.Label
$alleenBestaand.Text = 'BitFit onderhoudt je pc met wat er al op staat: Windows Update, Microsoft Store en winget. Zonder extra software te installeren.'
$alleenBestaand.Dock = 'Top'
$alleenBestaand.Height = 80
$alleenBestaand.ForeColor = $script:kMint
$alleenBestaand.Font = $script:fKlein
$script:tipsZij = New-Object System.Windows.Forms.ToolTip
$script:tipsZij.AutoPopDelay = 20000
$script:tipsZij.SetToolTip($alleenBestaand, "BitFit is onderhoud voor je pc: bijwerken, opruimen en versnellen in één venster.`r`nHet gebruikt de hulpmiddelen die Windows zelf al heeft (winget, Microsoft Store, Windows Update, PowerShell).`r`nDaardoor draait er niets extra's op de achtergrond dat de pc trager maakt, en werkt het zoals Windows het bedoeld heeft.`r`nAlleen BitFit zelf haalt nieuwe versies op van github.com/vitall-it/BitFit, en plaatst ze alleen als de digitale handtekening van VitAll IT klopt.")

# Wekelijks vanzelf bijwerken (geplande taak, standaard aan)
$script:weekVink = New-Object System.Windows.Forms.CheckBox
$script:weekVink.Text = 'Elke zondag 12:00 automatisch software bijwerken'
$script:weekVink.Dock = 'Top'
$script:weekVink.Height = 40
$script:weekVink.CheckAlign = 'TopLeft'
$script:weekVink.TextAlign = 'TopLeft'
$script:weekVink.ForeColor = $script:kWit
$script:weekVink.Font = $script:fKlein
$script:weekVink.Checked = $true
$script:weekVink.Enabled = $false
$script:weekVinkLaden = $true
$script:tipsZij.SetToolTip($script:weekVink, "BitFit werkt dan elke zondag om 12:00 op de achtergrond je software bij (winget, Microsoft Store en Windows Update), ook als BitFit niet open staat.`r`nStaat de pc dan uit, dan gebeurt het bij de eerstvolgende keer aanzetten.`r`nAlleen bijwerken: verwijderen en versnellen vragen keuzes van jou en gaan nooit vanzelf.")
$script:weekVink.add_CheckedChanged({
    if ($script:weekVinkLaden) { return }
    Invoke-Veilig { Set-WekelijksAan $script:weekVink.Checked }
})
function Set-WekelijksAan([bool]$Aan) {
    $taakNaam = 'BitFit - software bijwerken (wekelijks)'
    $script:form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try {
        $taak = Get-ScheduledTask -TaskName $taakNaam -ErrorAction SilentlyContinue
        if ($Aan) {
            if ($taak) { Enable-ScheduledTask -InputObject $taak -ErrorAction Stop | Out-Null }
            $script:taakTekst = Update-WekelijkseTaak
            Write-Log 'Wekelijks bijwerken aangezet.'
        } else {
            if ($taak) { Disable-ScheduledTask -InputObject $taak -ErrorAction Stop | Out-Null }
            $script:taakTekst = 'Wekelijks bijwerken staat uit.'
            Write-Log 'Wekelijks bijwerken uitgezet.'
        }
    } catch {
        Write-Log "Wekelijks bijwerken aan/uit: $($_.Exception.Message)"
        Show-Melding "Dat lukte niet: $($_.Exception.Message)" 'Warning'
        $script:weekVinkLaden = $true
        $script:weekVink.Checked = -not $Aan
        $script:weekVinkLaden = $false
    } finally {
        $script:form.Cursor = [System.Windows.Forms.Cursors]::Default
    }
    $bw = $script:modBijwerken
    if ($bw.Gescand) {
        $bw.Info = (($bw.Info -replace '\s*Wekelijk.*$', '') + ' ' + $script:taakTekst).Trim()
        if (-not $bw.Scannen -and $bw.InfoLabel) { $bw.InfoLabel.Text = $bw.Info }
    }
}

# Twee links: het laatste rapport, en de rest onder 'Meer'
$linkRij = New-Object System.Windows.Forms.Panel
$linkRij.Dock = 'Top'
$linkRij.Height = 24
$script:meerMenu = New-Object System.Windows.Forms.ContextMenuStrip
$script:meerMenu.Font = $script:fNormaal
[void]$script:meerMenu.Items.Add('Logboek openen', $null, { Start-Process notepad.exe -ArgumentList ('"{0}"' -f $script:logBestand) })
[void]$script:meerMenu.Items.Add('Map met logboeken en rapporten', $null, { Start-Process explorer.exe -ArgumentList ('"{0}"' -f $script:werkMap) })
[void]$script:meerMenu.Items.Add('Herstelpunten', $null, { Invoke-Veilig { Show-Herstelpunten } })
$script:snelStartItem = New-Object System.Windows.Forms.ToolStripMenuItem 'Starten zonder UAC-vraag'
$script:snelStartItem.add_Click({ Invoke-Veilig {
    $nieuw = -not ($script:instellingen['SnelStart'] -ne $false)
    $script:instellingen['SnelStart'] = $nieuw; Save-Instellingen
    Update-SnelStart
    Show-Melding $(if ($nieuw) { 'BitFit start voortaan zonder UAC-vraag (via de geplande taak "BitFit - starten").' } else { 'BitFit vraagt bij het starten weer om toestemming (UAC).' })
} })
[void]$script:meerMenu.Items.Add($script:snelStartItem)
$script:meerMenu.add_Opening({ $script:snelStartItem.Checked = ($script:instellingen['SnelStart'] -ne $false) })
[void]$script:meerMenu.Items.Add('Wat is er nieuw', $null, { try { Start-Process 'https://github.com/vitall-it/BitFit/blob/main/WIJZIGINGEN.md' } catch { } })
[void]$script:meerMenu.Items.Add('Zoeken naar nieuwe versie', $null, {
    Invoke-Veilig {
        if (-not (Test-UpdateMogelijk)) { Show-Melding 'Deze versie van BitFit is niet via GitHub geïnstalleerd en werkt zichzelf daarom niet bij.'; return }
        $script:updateHandmatig = $true
        Start-UpdateZoeken
    }
})

# Versiestatus boven de versieregel: lichtblauw = nieuwste versie, oranje link = nieuwe versie staat klaar
$script:versieStatus = New-Object System.Windows.Forms.Label
$script:versieStatus.Dock = 'Bottom'
$script:versieStatus.Height = 22
$script:versieStatus.TextAlign = 'MiddleLeft'
$script:versieStatus.Font = $script:fKlein
$script:versieStatus.ForeColor = $script:kMint
$script:versieStatus.Text = ''
$script:versieStatus.Visible = $false   # BitFit kijkt zelf op de achtergrond; alleen een nieuwe versie wordt gemeld (oranje)
$script:updateLink = New-ZijLink 'Nieuwe versie staat klaar: herstarten' { Invoke-Veilig { Start-BitFitOpnieuw } }
$script:updateLink.Dock = 'Bottom'
$script:updateLink.Height = 36
$script:updateLink.Font = $script:fVet
$script:updateLink.LinkColor = $script:kOranje
$script:updateLink.Visible = $false
$script:meerLink = New-ZijLink 'Meer ▾' { $script:meerMenu.Show($script:meerLink, (New-Object System.Drawing.Point(0, $script:meerLink.Height))) }
$script:meerLink.Dock = 'Left'
$script:meerLink.AutoSize = $true
$rapLink = New-ZijLink 'Laatste rapport' {
    $r = Get-ChildItem -LiteralPath (Join-Path $script:werkMap 'rapporten') -Filter '*.html' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($r) { Start-Process $r.FullName } else { Show-Melding 'Er is nog geen rapport. Dat komt er na de eerste keer uitvoeren.' }
}
$rapLink.Dock = 'Left'
$rapLink.AutoSize = $true
$rapLink.Padding = New-Object System.Windows.Forms.Padding(0, 0, 14, 0)
$linkRij.Controls.Add($script:meerLink)
$linkRij.Controls.Add($rapLink)

# Suggestie of probleem: opent een nieuwe e-mail aan VitAll IT in het eigen mailprogramma
$script:beheerAdres = 'beheer@vitall.nu'
function Open-Suggestie {
    $winTekst = ''
    try {
        $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
        $winTekst = '{0} {1} (build {2})' -f ([string]$cv.ProductName -replace 'Windows 10', $(if ([int]$cv.CurrentBuildNumber -ge 22000) { 'Windows 11' } else { 'Windows 10' })), $cv.DisplayVersion, $cv.CurrentBuildNumber
    } catch { }
    $onderwerp = "BitFit $script:versieNaam: suggestie of vraag"
    $tekst = "Mijn suggestie of vraag:`r`n`r`n`r`n`r`n---`r`nBitFit $script:versieNaam (intern $script:versie)`r`n$winTekst"
    $uri = 'mailto:{0}?subject={1}&body={2}' -f $script:beheerAdres, [uri]::EscapeDataString($onderwerp), [uri]::EscapeDataString($tekst)
    Write-Log 'Suggestie: nieuwe e-mail geopend.'
    try {
        # Via Verkenner, zodat het mailprogramma als de gewone gebruiker start (BitFit zelf draait als beheerder)
        Start-Process explorer.exe -ArgumentList ('"{0}"' -f $uri) -ErrorAction Stop
    } catch {
        try { Start-Process $uri -ErrorAction Stop } catch {
            try { Set-Clipboard -Value $script:beheerAdres } catch { }
            Show-Melding "Er is geen mailprogramma ingesteld. Het adres $($script:beheerAdres) staat op het klembord: plak het in je e-mail."
        }
    }
}
$sugLink = New-ZijLink 'Suggestie of vraag? Mail VitAll IT' { Invoke-Veilig { Open-Suggestie } }
$sugLink.Font = $script:fKlein
$sugLink.LinkColor = $script:kLichtblauw
$script:tipsZij.SetToolTip($sugLink, "Opent een nieuwe e-mail aan $($script:beheerAdres) in je eigen mailprogramma, met de versie van BitFit en Windows erin.`r`nEr wordt niets automatisch verstuurd.")
$zijOnder.Controls.Add($sugLink)
$zijOnder.Controls.Add($linkRij)
$zijOnder.Controls.Add($script:weekVink)
$zijOnder.Controls.Add($alleenBestaand)
$zijOnder.Controls.Add($script:versieStatus)
$zijOnder.Controls.Add($script:updateLink)
$versieRij.SendToBack()   # de versieregel helemaal onderaan; de oranje melding erboven

# Herstelpunten staan niet in een gewone map: Windows bewaart ze in een beveiligde systeemmap.
# Daarom een overzicht, met de mogelijkheid Systeemherstel te openen.
function Show-Herstelpunten {
    $script:form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    $punten = @()
    try { $punten = @(Get-ComputerRestorePoint -ErrorAction Stop | Sort-Object SequenceNumber -Descending) } catch { }
    $script:form.Cursor = [System.Windows.Forms.Cursors]::Default
    if ($punten.Count -eq 0) {
        $lijst = 'Er zijn geen herstelpunten, of Systeembeveiliging staat uit.'
    } else {
        $lijst = ($punten | Select-Object -First 15 | ForEach-Object {
            $punt = $_
            $wanneer = $(try { '{0:dd-MM-yyyy HH:mm}' -f $punt.ConvertToDateTime($punt.CreationTime) } catch { [string]$punt.CreationTime })
            '{0}    {1}' -f $wanneer, $punt.Description
        }) -join "`r`n"
        if ($punten.Count -gt 15) { $lijst += "`r`n... en nog $($punten.Count - 15) oudere" }
    }
    $tekst = "Herstelpunten op deze pc (nieuwste bovenaan):`r`n`r`n$lijst`r`n`r`n" +
        "Herstelpunten staan niet in een gewone map: Windows bewaart ze in een beveiligde systeemmap. Je gebruikt ze via Systeemherstel.`r`n`r`n" +
        "Systeemherstel nu openen? Er verandert pas iets als je daar zelf een herstelpunt kiest en bevestigt."
    if (Show-Vraag $tekst) { Start-Process -FilePath "$env:windir\System32\rstrui.exe" }
}

# Pictogram voor Hardware versnellen: een chip met een pijl omhoog, zelf getekend
function New-ChipPictogram([int]$Maat) {
    $b = New-Object System.Drawing.Bitmap($Maat, $Maat)
    $g = [System.Drawing.Graphics]::FromImage($b)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $f = $Maat / 32.0
    $pin = New-Object System.Drawing.Pen($script:kMint, [single](2 * $f))
    foreach ($i in 0..3) {
        $p = [single]((8 + $i * 5.3) * $f)
        $g.DrawLine($pin, $p, [single](2 * $f), $p, [single](7 * $f))
        $g.DrawLine($pin, $p, [single](25 * $f), $p, [single](30 * $f))
        $g.DrawLine($pin, [single](2 * $f), $p, [single](7 * $f), $p)
        $g.DrawLine($pin, [single](25 * $f), $p, [single](30 * $f), $p)
    }
    $kw = New-Object System.Drawing.SolidBrush($script:kMint)
    $g.FillRectangle($kw, [single](6 * $f), [single](6 * $f), [single](20 * $f), [single](20 * $f))
    $oranje = New-Object System.Drawing.SolidBrush($script:kOranje)
    $pijl = [System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF([single](16 * $f), [single](9 * $f))),
        (New-Object System.Drawing.PointF([single](22.5 * $f), [single](16 * $f))),
        (New-Object System.Drawing.PointF([single](18.5 * $f), [single](16 * $f))),
        (New-Object System.Drawing.PointF([single](18.5 * $f), [single](23 * $f))),
        (New-Object System.Drawing.PointF([single](13.5 * $f), [single](23 * $f))),
        (New-Object System.Drawing.PointF([single](13.5 * $f), [single](16 * $f))),
        (New-Object System.Drawing.PointF([single](9.5 * $f), [single](16 * $f))))
    $g.FillPolygon($oranje, $pijl)
    $pin.Dispose(); $kw.Dispose(); $oranje.Dispose(); $g.Dispose()
    return $b
}

function Get-ModulePictogram([string]$Naam, [string]$Bron, [int]$Maat) {
    if ($Naam -eq 'Hardware versnellen') { try { return (New-ChipPictogram $Maat) } catch { return $null } }
    if ($Naam -eq 'Keuringsrapport') { try { return (New-RapportPictogram $Maat) } catch { return $null } }
    # 1. de oude snelkoppeling, als die er is (zoals op de laptop)
    foreach ($lnk in @((Join-Path $script:map "oude-snelkoppelingen\$Naam.lnk"), (Join-Path ([Environment]::GetFolderPath('Desktop')) "$Naam.lnk"))) {
        if (-not (Test-Path -LiteralPath $lnk)) { continue }
        try {
            $ic = [System.Drawing.Icon]::ExtractAssociatedIcon($lnk)
            if ($ic) { $b = $ic.ToBitmap(); $ic.Dispose(); return $b }
        } catch { }
    }
    # 2. hetzelfde Windows-pictogram, via een tijdelijke snelkoppeling (werkt op elke pc)
    if ($Bron) {
        $tmp = Join-Path $env:TEMP ('bitfit-pictogram-{0}.lnk' -f ([guid]::NewGuid().ToString('N').Substring(0, 8)))
        try {
            $sc = (New-Object -ComObject WScript.Shell).CreateShortcut($tmp)
            $sc.TargetPath = "$env:SystemRoot\explorer.exe"
            $sc.IconLocation = [Environment]::ExpandEnvironmentVariables($Bron)
            $sc.Save()
            $ic = [System.Drawing.Icon]::ExtractAssociatedIcon($tmp)
            if ($ic) { $b = $ic.ToBitmap(); $ic.Dispose(); return $b }
        } catch {
        } finally {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
    }
    return $null
}

$script:actieveModule = $null
function Show-Module($Module) {
    if (-not $Module -or -not $Module.Paneel) { return }
    if ($script:actieveModule -eq $Module) { return }
    $script:actieveModule = $Module
    # Windows versnellen en Hardware versnellen pas bekijken als je ze opent: dat houdt het opstarten snel
    if ($Module.Sleutel -in 'versnellen', 'hardware' -and -not $Module.Gescand -and -not $Module.Scannen) {
        $script:versnelAuto = $true
        if ($Module.InfoLabel) { $Module.InfoLabel.Text = $(if ($Module.Extra['Voorlopig']) { 'Uitslag van {0:dd-MM HH:mm}; BitFit kijkt opnieuw...' -f $Module.Extra['Voorlopig'] } else { 'Bezig met bekijken...' }) }
        $script:voorafNa = $null
        Start-VersnelVoorwerk
    }
    foreach ($mod in $script:modules) { $mod.Paneel.Visible = ($mod -eq $Module) }
    $Module.Paneel.BringToFront()
    foreach ($mod in $script:modules) { if ($mod.ZijItem) { $mod.ZijItem.Invalidate() } }
}

$script:zijItems = @()
foreach ($mod in $script:modules) {
    $item = New-GladPaneel
    $item.Dock = 'Top'
    $item.Height = 74
    $item.Cursor = [System.Windows.Forms.Cursors]::Hand
    $item.Tag = $mod
    $mod.ZijItem = $item
    $mod.Pictogram = Get-ModulePictogram $mod.Snelkoppeling $mod.PictogramBron (S 32)
    $item.add_Paint({
        param($afz, $e)
        try {
            $m = $afz.Tag
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $actief = ($script:actieveModule -eq $m)
            $achter = $(if ($actief) { $script:kZijActief } elseif ($m.Hover) { $script:kZijHover } else { $script:kDonkerblauw })
            $g.Clear($achter)
            $h = $afz.ClientSize.Height
            if ($actief) { $g.FillRectangle($script:oranjeKwast, 0, 0, (S 5), $h) }
            $maat = S 32
            $px = S 20; $py = [int](($h - $maat) / 2)
            if ($m.Pictogram) {
                $g.DrawImage($m.Pictogram, $px, $py, $maat, $maat)
            } else {
                $kw = New-Object System.Drawing.SolidBrush($script:kMint)
                $g.FillRectangle($kw, $px, $py, $maat, $maat); $kw.Dispose()
                [System.Windows.Forms.TextRenderer]::DrawText($g, [string]$m.Nr, $script:fGroot, (New-Object System.Drawing.Rectangle($px, $py, $maat, $maat)), $script:kDonkerblauw,
                    ([System.Windows.Forms.TextFormatFlags]::HorizontalCenter -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter))
            }
            $tx = $px + $maat + (S 14)
            [System.Windows.Forms.TextRenderer]::DrawText($g, $(if ($m.Nr) { '{0}. {1}' -f $m.Nr, $m.Naam } else { $m.Naam }), $script:fTegel, (New-Object System.Drawing.Point($tx, (S 17))), $script:kWit, $achter)
            $status = Get-ZijStatus $m
            $kleur = $(if ($status -like 'Bezig*') { $script:kOranje } else { $script:kMint })
            [System.Windows.Forms.TextRenderer]::DrawText($g, $status, $script:fNormaal, (New-Object System.Drawing.Point(($tx + 1), (S 40))), $kleur, $achter)
        } catch { }
    })
    $item.add_Click({ param($afz, $e) Show-Module $afz.Tag })
    $item.add_MouseEnter({ param($afz, $e) $afz.Tag.Hover = $true; $afz.Invalidate() })
    $item.add_MouseLeave({ param($afz, $e) $afz.Tag.Hover = $false; $afz.Invalidate() })
    $script:zijItems += $item
}
$zijRuimte = New-Object System.Windows.Forms.Panel
$zijRuimte.Dock = 'Top'
$zijRuimte.Height = 14
$zijRuimte.BackColor = $script:kDonkerblauw
# Dock Top: wat het laatst wordt toegevoegd, komt bovenaan
$zij.Controls.Add($zijOnder)
for ($i = $script:zijItems.Count - 1; $i -ge 0; $i--) { $zij.Controls.Add($script:zijItems[$i]) }
$zij.Controls.Add($zijRuimte)

# ------------------------------------------------------------------ rechts: de onderdelen
$inhoud = New-Object System.Windows.Forms.Panel
$inhoud.Dock = 'Fill'
$inhoud.BackColor = $script:kWit

$moduleHouder = New-Object System.Windows.Forms.Panel
$moduleHouder.Dock = 'Fill'
$moduleHouder.Padding = New-Object System.Windows.Forms.Padding(22, 10, 22, 6)
$moduleHouder.BackColor = $script:kWit

$script:tips = New-Object System.Windows.Forms.ToolTip
function New-VernieuwKnop($M, [scriptblock]$Klik, [string]$Tip) {
    $k = New-GladPaneel
    $k.Size = New-Object System.Drawing.Size(34, 34)
    $k.Dock = 'Top'
    $k.Cursor = [System.Windows.Forms.Cursors]::Hand
    $k.Tag = @{ Module = $M; Hover = $false; Klik = $Klik }
    $script:tips.SetToolTip($k, $Tip)
    $k.add_Paint({
        param($afz, $e)
        try {
            $d = $afz.Tag; $m = $d.Module
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $w = [single]$afz.ClientSize.Width; $h = [single]$afz.ClientSize.Height
            $kan = -not $script:bezig -and -not $m.Scannen
            $g.Clear($(if ($d.Hover -and $kan) { $script:kTintBlauw } else { $script:kWit }))
            $rand = New-Object System.Drawing.Pen($(if ($kan -or $m.Scannen) { $script:kDonkerblauw } else { $script:kUit }), 1)
            $g.DrawRectangle($rand, 0, 0, [int]$w - 1, [int]$h - 1)
            $kleur = $(if ($m.Scannen) { $script:kOranje } elseif ($kan) { $script:kDonkerblauw } else { $script:kUit })
            $hoek = $(if ($m.Scannen) { [single](($script:klok.Elapsed.TotalSeconds * 300) % 360) } else { [single]0 })
            $g.TranslateTransform($w / 2, $h / 2)
            $g.RotateTransform($hoek)
            $r = [single]($w * 0.27)
            $dik = [single][Math]::Max(2.0, $w * 0.075)
            $pen = New-Object System.Drawing.Pen($kleur, $dik)
            $kwast = New-Object System.Drawing.SolidBrush($kleur)
            $pijl = [single]($w * 0.13)
            foreach ($begin in 25, 205) {
                $g.DrawArc($pen, -$r, -$r, 2 * $r, 2 * $r, [single]$begin, [single]125)
                $a = ($begin + 125) * [Math]::PI / 180
                $px = $r * [Math]::Cos($a); $py = $r * [Math]::Sin($a)
                $tx = -[Math]::Sin($a); $ty = [Math]::Cos($a)      # richting van de pijl (met de klok mee)
                $nx = [Math]::Cos($a); $ny = [Math]::Sin($a)       # loodrecht daarop
                $punten = [System.Drawing.PointF[]]@(
                    (New-Object System.Drawing.PointF([single]($px + $tx * $pijl), [single]($py + $ty * $pijl))),
                    (New-Object System.Drawing.PointF([single]($px + $nx * $pijl * 0.85), [single]($py + $ny * $pijl * 0.85))),
                    (New-Object System.Drawing.PointF([single]($px - $nx * $pijl * 0.85), [single]($py - $ny * $pijl * 0.85))))
                $g.FillPolygon($kwast, $punten)
            }
            $g.ResetTransform()
            $pen.Dispose(); $kwast.Dispose(); $rand.Dispose()
        } catch { }
    })
    $k.add_MouseEnter({ param($afz, $e) $afz.Tag.Hover = $true; $afz.Invalidate() })
    $k.add_MouseLeave({ param($afz, $e) $afz.Tag.Hover = $false; $afz.Invalidate() })
    $k.add_Click({
        param($afz, $e)
        $d = $afz.Tag
        if ($script:bezig -or $d.Module.Scannen) { return }
        $blok = $d.Klik
        Invoke-Veilig $blok
    })
    $M.VernieuwKnop = $k
    return $k
}

function New-ModulePaneel($M, [object[]]$Balk, [object[]]$Onder, [scriptblock]$Vernieuw = $null, [string]$VernieuwTekst = 'Vernieuwen') {
    $p = New-Object System.Windows.Forms.Panel
    $p.Dock = 'Fill'
    $p.Visible = $false
    $p.BackColor = $script:kWit
    $M.Paneel = $p

    # kop
    $kp = New-Object System.Windows.Forms.Panel
    $kp.Dock = 'Top'
    $t = New-Object System.Windows.Forms.Label
    $t.Text = $M.Naam
    $t.Font = $script:fKop
    $t.ForeColor = $script:kDonkerblauw
    $t.Dock = 'Top'
    $t.Height = $t.PreferredHeight
    $u = New-Object System.Windows.Forms.Label
    $u.Text = $M.Uitleg
    $u.AutoEllipsis = $true
    $u.ForeColor = $script:kZacht
    $u.Dock = 'Top'
    $u.Height = $u.PreferredHeight + 2
    $M.InfoLabel = New-Object System.Windows.Forms.Label
    $M.InfoLabel.AutoEllipsis = $true
    $M.InfoLabel.ForeColor = $script:kGrijs
    $M.InfoLabel.Dock = 'Top'
    $M.InfoLabel.Height = $M.InfoLabel.PreferredHeight + 2
    $M.InfoLabel.Text = $(if ($M.Sleutel -in 'versnellen', 'hardware') { 'Wordt bekeken zodra je dit onderdeel opent (dat houdt het opstarten snel).' } else { 'Nog niet bekeken.' })
    # Dock Top: het laatst toegevoegde komt bovenaan
    $kp.Controls.AddRange(@($M.InfoLabel, $u, $t))
    $kp.Height = $t.Height + $u.Height + $M.InfoLabel.Height + 6

    # knoppenbalk, met rechts de vernieuwknop (boven de rechterkant van de tabel)
    $fb = New-Object System.Windows.Forms.FlowLayoutPanel
    $fb.Dock = 'Fill'
    $fb.Padding = New-Object System.Windows.Forms.Padding(0, 2, 0, 10)
    foreach ($c in $Balk) { [void]$fb.Controls.Add($c) }
    $balkHoogte = [Math]::Max($fb.GetPreferredSize((New-Object System.Drawing.Size(3000, 0))).Height, 46)
    $balkPaneel = New-Object System.Windows.Forms.Panel
    $balkPaneel.Dock = 'Top'
    $balkPaneel.Height = $balkHoogte
    $balkPaneel.Controls.Add($fb)
    if ($Vernieuw) {
        $vkHouder = New-Object System.Windows.Forms.Panel
        $vkHouder.Dock = 'Right'
        $vkHouder.Width = 40
        $vkHouder.Padding = New-Object System.Windows.Forms.Padding(6, 2, 0, 0)
        $vkHouder.Controls.Add((New-VernieuwKnop $M $Vernieuw $VernieuwTekst))
        $balkPaneel.Controls.Add($vkHouder)
    }
    $M.Knoppen = @($Balk | Where-Object { $_ -is [System.Windows.Forms.Button] })

    # lijst
    $lv = New-Object System.Windows.Forms.ListView
    $lv.Dock = 'Fill'
    $lv.View = 'Details'
    $lv.CheckBoxes = $true
    $lv.FullRowSelect = $true
    $lv.MultiSelect = $false
    $lv.HideSelection = $false
    $lv.ShowGroups = $true
    $lv.Font = $script:fLijst
    $lv.Tag = $M
    for ($k = 0; $k -lt $M.Kolommen.Count; $k++) { [void]$lv.Columns.Add($M.Kolommen[$k], (S $M.Breedtes[$k])) }
    $lv.add_ItemCheck({
        param($afz, $e)
        if ($script:programmatisch) { return }
        $taak = $afz.Items[$e.Index].Tag
        if ($script:uitvoeren) { $e.NewValue = $e.CurrentValue; return }
        if ($e.NewValue -eq [System.Windows.Forms.CheckState]::Checked -and (-not $taak.KanUitvoeren -or $taak.Status -eq 'Gedaan')) {
            $e.NewValue = $e.CurrentValue
        }
    })
    $lv.add_ItemChecked({
        param($afz, $e)
        if ($script:programmatisch) { return }
        $e.Item.Tag.Gekozen = $e.Item.Checked
        Update-Tellers
    })
    $lv.add_SelectedIndexChanged({
        param($afz, $e)
        if ($afz.SelectedItems.Count -gt 0) { Show-Details $afz.Tag $afz.SelectedItems[0].Tag } else { Show-Details $afz.Tag $null }
    })
    # Klikken op een adviesregel laat Windows het (verborgen) vinkje weer tekenen; meteen weer weghalen
    $lv.add_MouseUp({ param($afz, $e) Hide-AdviesVinkjes $afz.Tag })
    # Klik op een hoofdregel met subregels: open- of dichtklappen (pijltje ▸ / ▾)
    $lv.add_MouseClick({
        param($afz, $e)
        if (-not $afz.Tag.Extra['Inklappen']) { return }
        $hit = $afz.HitTest($e.Location)
        if ($hit.Item -and $hit.Item.Tag) { Invoke-Veilig { Switch-Inklap $afz.Tag $hit.Item.Tag } }
    })
    $lv.add_KeyUp({ param($afz, $e) Hide-AdviesVinkjes $afz.Tag })
    # Dubbelklikken op een adviesregel met een knop = op die knop drukken
    $lv.add_MouseDoubleClick({
        param($afz, $e)
        $hit = $afz.HitTest($e.Location)
        if (-not $hit.Item) { return }
        $taak = $hit.Item.Tag
        if ($taak.Openen -and -not $taak.KanUitvoeren) { Invoke-Veilig { & $taak.Openen $taak.Data } }
    })
    $lv.add_Resize({
        param($afz, $e)
        # De brede kolom (standaard de eerste) krijgt de ruimte die overblijft
        $bk = $(if ($afz.Tag.Extra['BreedKolom']) { [int]$afz.Tag.Extra['BreedKolom'] } else { 0 })
        $rest = $afz.ClientSize.Width - 4
        for ($k = 0; $k -lt $afz.Columns.Count; $k++) { if ($k -ne $bk) { $rest -= $afz.Columns[$k].Width } }
        if ($rest -gt (S 180)) { $afz.Columns[$bk].Width = $rest }
    })
    $M.Lv = $lv

    # uitleg onderin
    $det = New-Object System.Windows.Forms.Panel
    $det.Dock = 'Bottom'
    $det.Height = 100
    $det.Padding = New-Object System.Windows.Forms.Padding(0, 8, 0, 2)
    $det.BackColor = $script:kWit
    $M.DetTitel = New-Object System.Windows.Forms.Label
    $M.DetTitel.Dock = 'Top'
    $M.DetTitel.Height = 22
    $M.DetTitel.Font = $script:fVet
    $M.DetTitel.ForeColor = $script:kDonkerblauw
    $M.DetTitel.AutoEllipsis = $true
    $M.DetTekst = New-Object System.Windows.Forms.RichTextBox
    $M.DetTekst.Dock = 'Fill'
    $M.DetTekst.Multiline = $true
    $M.DetTekst.DetectUrls = $true
    $M.DetTekst.add_LinkClicked({ param($afz, $e) try { Start-Process $e.LinkText } catch { } })
    $M.DetTekst.ReadOnly = $true
    $M.DetTekst.BorderStyle = 'None'
    $M.DetTekst.BackColor = $script:kWit
    $M.DetTekst.ForeColor = $script:kZacht
    $M.DetTekst.ScrollBars = 'Vertical'
    $openP = New-Object System.Windows.Forms.Panel
    $openP.Dock = 'Right'
    $openP.Width = 190
    $openP.Padding = New-Object System.Windows.Forms.Padding(14, 0, 0, 0)
    $M.KnopOpenen = New-Knop 'Openen' $null
    $M.KnopOpenen.AutoSize = $false
    $M.KnopOpenen.Dock = 'Top'
    $M.KnopOpenen.Height = 32
    $M.KnopOpenen.Visible = $false
    $M.KnopOpenen.Tag = $M
    $M.KnopOpenen.add_Click({
        param($afz, $e)
        $mod = $afz.Tag
        Invoke-Veilig {
            if ($mod.Lv.SelectedItems.Count -gt 0) {
                $taak = $mod.Lv.SelectedItems[0].Tag
                if ($taak.Openen) { & $taak.Openen $taak.Data }
            }
        }
    })
    $openP.Controls.Add($M.KnopOpenen)
    $det.Controls.Add($M.DetTekst)
    $det.Controls.Add($openP)
    $det.Controls.Add($M.DetTitel)
    $M.DetPaneel = $det
    $M.OpenPaneel = $openP
    $M.DetTekst.BringToFront()

    $sch = New-Object System.Windows.Forms.Panel
    $sch.Dock = 'Bottom'
    $sch.Height = 1
    $sch.BackColor = $script:kLijn

    # onderbalk: opties en 'alleen dit onderdeel'
    $ob = New-Object System.Windows.Forms.Panel
    $ob.Dock = 'Bottom'
    $ob.Height = 42
    $ob.Padding = New-Object System.Windows.Forms.Padding(0, 6, 0, 4)
    $M.KnopUitvoeren = New-Knop 'Alleen dit onderdeel uitvoeren (0)' $null
    $M.KnopUitvoeren.Dock = 'Right'
    $M.KnopUitvoeren.Tag = $M
    $M.KnopUitvoeren.Enabled = $false
    $M.KnopUitvoeren.add_Click({ param($afz, $e) $mod = $afz.Tag; Invoke-Veilig { Request-Uitvoeren @($mod) } })
    $of = New-Object System.Windows.Forms.FlowLayoutPanel
    $of.Dock = 'Fill'
    $of.Padding = New-Object System.Windows.Forms.Padding(0, 4, 0, 0)
    foreach ($c in $Onder) { [void]$of.Controls.Add($c) }
    $ob.Controls.Add($of)
    $ob.Controls.Add($M.KnopUitvoeren)

    # volgorde: het laatst toegevoegde element komt het verst naar buiten
    $p.Controls.Add($lv)
    $p.Controls.Add($sch)
    $p.Controls.Add($det)
    $p.Controls.Add($ob)
    $p.Controls.Add($balkPaneel)
    $p.Controls.Add($kp)
    $lv.BringToFront()
    $p.Tag = $M
    $p.add_Resize({ param($afz, $e) Set-DetailsHoogte $afz.Tag })
    $p.add_VisibleChanged({ param($afz, $e) if ($afz.Visible) { Hide-AdviesVinkjes $afz.Tag; Set-DetailsHoogte $afz.Tag } })
    $moduleHouder.Controls.Add($p)
}

function New-Vinkje([string]$Tekst, [bool]$Aan, [scriptblock]$Wijzig) {
    $c = New-Object System.Windows.Forms.CheckBox
    $c.Text = $Tekst
    $c.Checked = $Aan
    $c.AutoSize = $true
    $c.ForeColor = $script:kZacht
    $c.Margin = New-Object System.Windows.Forms.Padding(0, 4, 18, 0)
    $c.add_CheckedChanged($Wijzig)
    return $c
}

# --- 0. Keuringsrapport (alleen uitslagen: geen vinkjes, niets uit te voeren)
New-ModulePaneel $script:modKeuring @(
    (New-Knop 'Gratis verbeteringen aanvinken' { Invoke-Veilig { Set-GratisVerbeteringen } })
) @() { Start-VersnelAnalyse } 'Opnieuw keuren'
$script:modKeuring.Lv.CheckBoxes = $false
$script:modKeuring.KnopUitvoeren.Visible = $false
$script:modKeuring.InfoLabel.Text = 'Het rapport vult zich zodra BitFit de onderdelen heeft bekeken.'

# --- 1. Software verwijderen
$lblZoek = New-Object System.Windows.Forms.Label
$lblZoek.Text = 'Zoeken:'
$lblZoek.AutoSize = $true
$lblZoek.Margin = New-Object System.Windows.Forms.Padding(0, 7, 4, 0)
$zoekVak = New-Object System.Windows.Forms.TextBox
$zoekVak.Width = 240
$zoekVak.Margin = New-Object System.Windows.Forms.Padding(0, 3, 14, 0)
$zoekVak.add_TextChanged({ param($afz, $e) $script:zoekTekst = $afz.Text.Trim(); Update-ModuleLijst $script:modVerwijderen })
$vinkStore = New-Vinkje 'Store-apps tonen' $true { param($afz, $e) $script:toonStore = $afz.Checked; Update-ModuleLijst $script:modVerwijderen }
$vinkStore.Margin = New-Object System.Windows.Forms.Padding(0, 6, 14, 0)
$script:vinkVerborgen = New-Vinkje 'Verborgen tonen' $false { param($afz, $e) $script:toonVerborgen = $afz.Checked; Update-ModuleLijst $script:modVerwijderen }
$script:vinkVerborgen.Margin = New-Object System.Windows.Forms.Padding(0, 6, 14, 0)
# Het vinkje toont hoeveel er verborgen is
$script:modVerwijderen.Extra['NaLijst'] = {
    $n = @($script:modVerwijderen.Taken | Where-Object { Test-Verborgen $_ }).Count
    $script:vinkVerborgen.Text = $(if ($n) { "Verborgen tonen ($n)" } else { 'Verborgen tonen' })
}
$script:lijstMenu = New-Object System.Windows.Forms.ContextMenuStrip
$script:lijstMenu.Font = $script:fNormaal
[void]$script:lijstMenu.Items.Add('Softwarelijst bewaren (voor een nieuwe Windows)...', $null, { Invoke-Veilig { Save-Softwarelijst } })
[void]$script:lijstMenu.Items.Add('Software terugzetten uit een lijst...', $null, { Invoke-Veilig { Restore-Softwarelijst } })
$script:lijstKnop = New-Knop ('Softwarelijst ' + [char]0x25BE) { $script:lijstMenu.Show($script:lijstKnop, (New-Object System.Drawing.Point(0, $script:lijstKnop.Height))) }
New-ModulePaneel $script:modVerwijderen @(
    $lblZoek, $zoekVak, $vinkStore, $script:vinkVerborgen,
    (New-Knop 'Niets aanvinken' { foreach ($t in $script:modVerwijderen.Taken) { Set-Gekozen $t $false }; Update-Tellers }),
    $script:lijstKnop
) @(
    (New-Vinkje 'Stil verwijderen waar mogelijk (zonder vragen van het verwijderprogramma)' $false { param($afz, $e) $script:stilVerwijderen = $afz.Checked })
) { Start-SoftwareScan } 'Lijst opnieuw inlezen'
# Rechtermuisknop in de lijst: verbergen of weer tonen
$script:verbergMenu = New-Object System.Windows.Forms.ContextMenuStrip
$script:verbergMenu.Font = $script:fNormaal
$script:verbergItem = $script:verbergMenu.Items.Add('Verbergen')
$script:verbergItem.add_Click({ Invoke-Veilig {
    $sel = @($script:modVerwijderen.Lv.SelectedItems | ForEach-Object { $_.Tag })
    if ($sel.Count) { Set-Verborgen $sel (-not ($sel | Where-Object { Test-Verborgen $_ })) }
} })
$script:verbergMenu.add_Opening({
    param($afz, $e)
    $sel = @($script:modVerwijderen.Lv.SelectedItems | ForEach-Object { $_.Tag })
    if (-not $sel.Count) { $e.Cancel = $true; return }
    $al = @($sel | Where-Object { Test-Verborgen $_ }).Count
    $auto = @($sel | Where-Object { [string]$_.Data.LetOp -match '^(runtime|onderdeel van Windows)' }).Count
    $script:verbergItem.Text = $(if ($al) { 'Niet meer verbergen' } else { 'Verbergen' })
    # Runtimes en Windows-onderdelen blijven altijd verborgen; die kun je niet 'terughalen'
    $script:verbergItem.Enabled = -not ($al -and $auto -eq $sel.Count)
})
$script:modVerwijderen.Lv.ContextMenuStrip = $script:verbergMenu
$script:modVerwijderen.Lv.add_ColumnClick({
    param($afz, $e)
    $velden = @('Naam', 'Uitgever', 'Versie', 'GrootteMB', 'Datum', 'LetOp')
    if ($e.Column -ge $velden.Count) { return }
    $veld = $velden[$e.Column]
    if ($script:swSorteerVeld -eq $veld) { $script:swSorteerAflopend = -not $script:swSorteerAflopend }
    else { $script:swSorteerVeld = $veld; $script:swSorteerAflopend = ($veld -in 'GrootteMB', 'Datum') }
    Update-ModuleLijst $script:modVerwijderen
})

# --- 2. Windows versnellen
New-ModulePaneel $script:modVersnellen @(
    (New-Knop 'Veilige keuzes aanvinken' {
        foreach ($t in $script:modVersnellen.Taken) {
            if ($t.KanUitvoeren -and $t.Status -ne 'Gedaan' -and $t.Data.Risico -in 'Geen', 'Laag' -and $t.Groep -notin 'Processen', 'Onderhoud') { Set-Gekozen $t $true }
        }
        Update-Tellers
    }),
    (New-Knop 'Niets aanvinken' { foreach ($t in $script:modVersnellen.Taken) { Set-Gekozen $t $false }; Update-Tellers }),
    (New-Knop 'Wijzigingen terugdraaien...' { Invoke-Veilig { Set-Bezig $true; try { Invoke-Herstel } finally { Set-Bezig $false } } })
) @() { Start-VersnelAnalyse } 'Opnieuw bekijken'

# --- 4. Hardware versnellen (alleen advies: geen vinkjes, niets uit te voeren)
New-ModulePaneel $script:modHardware @(
    (New-Knop 'Prijzen vergelijken' { Start-Process 'https://tweakers.net/pricewatch/' }),
    (New-Knop 'Hardware-info vernieuwen' { Invoke-Veilig { $script:instellingen['AccuDatum'] = $null; Save-Instellingen; Start-Info -Vers } })
) @() { Start-VersnelAnalyse } 'Opnieuw bekijken'
$script:modHardware.Lv.CheckBoxes = $false
# Klik op de kolomkop Snelheidswinst: sorteren op winst (nogmaals klikken = omdraaien). Klik op Wat: standaardvolgorde.
$script:modHardware.Lv.add_ColumnClick({
    param($afz, $e)
    if ($e.Column -eq 1) { $script:hwSorteer = $(if ($script:hwSorteer -eq 'winst-af') { 'winst-op' } else { 'winst-af' }) }
    elseif ($e.Column -eq 0) { $script:hwSorteer = '' }
    else { return }
    $kop = $script:modHardware.Lv.Columns
    $kop[1].Text = 'Snelheidswinst' + $(switch ($script:hwSorteer) { 'winst-af' { ' ' + [char]0x25BC } 'winst-op' { ' ' + [char]0x25B2 } default { '' } })
    Update-ModuleLijst $script:modHardware
})
$script:modHardware.KnopUitvoeren.Visible = $false

# --- 3. Software bijwerken
New-ModulePaneel $script:modBijwerken @(
    (New-Knop 'Alle updates aanvinken' {
        foreach ($t in $script:modBijwerken.Taken) { if ($t.Groep -in 'programmas', 'store', 'windows') { Set-Gekozen $t $true } }
        Update-Tellers
    }),
    (New-Knop 'Niets aanvinken' { foreach ($t in $script:modBijwerken.Taken) { Set-Gekozen $t $false }; Update-Tellers }),
    (New-Knop 'Windows Update openen' { Start-Process 'ms-settings:windowsupdate' })
) @() { Start-ZoekenUpdates } 'Opnieuw zoeken naar updates'

# ------------------------------------------------------------------ voortgangsblok onderaan
$vg = New-Object System.Windows.Forms.Panel
$vg.Dock = 'Bottom'
$vg.Height = 100
$vg.BackColor = $script:kTintMint
$script:vg = $vg

function New-Balk {
    $b = New-GladPaneel
    $b.Tag = @{ Waarde = 0.0; Bezig = $false }
    $b.add_Paint({
        param($afz, $e)
        try {
            $d = $afz.Tag
            $g = $e.Graphics
            $w = $afz.ClientSize.Width; $h = $afz.ClientSize.Height
            $g.Clear($script:kWit)
            $vul = New-Object System.Drawing.SolidBrush($script:kDonkerblauw)
            if ($d.Waarde -gt 0) { $g.FillRectangle($vul, 0, 0, [int]($w * [Math]::Min(1.0, $d.Waarde)), $h) }
            if ($d.Bezig) {
                $breed = [int]($w * 0.22)
                $pos = (($script:klok.Elapsed.TotalSeconds % 1.6) / 1.6) * ($w + $breed) - $breed
                $g.FillRectangle($script:oranjeKwast, [int]$pos, 0, $breed, $h)
            }
            $vul.Dispose()
        } catch { }
    })
    return $b
}

function New-VgLabel([System.Drawing.Font]$Font, $Kleur, [string]$Uitlijning = 'MiddleLeft') {
    $l = New-Object System.Windows.Forms.Label
    $l.AutoSize = $false
    $l.AutoEllipsis = $true
    $l.Font = $Font
    $l.ForeColor = $Kleur
    $l.TextAlign = $Uitlijning
    $l.BackColor = $script:kTintMint
    return $l
}
$script:lblActie      = New-VgLabel $script:fTegel $script:kDonkerblauw
$script:lblActieTijd  = New-VgLabel $script:fTegel $script:kDonkerblauw 'MiddleRight'
$script:lblFase       = New-VgLabel $script:fNormaal $script:kZacht
$script:balkActie     = New-Balk
$script:lblTotaal     = New-VgLabel $script:fNormaal $script:kTekst
$script:lblTotaalTijd = New-VgLabel $script:fNormaal $script:kTekst 'MiddleRight'
$script:balkTotaal    = New-Balk

$script:knopStart = New-Knop 'Alles starten (0)' { Invoke-Veilig { Request-Uitvoeren $script:modules } } -Primair
$script:knopStart.AutoSize = $false
$script:knopStart.Font = $script:fGroot
$script:knopStart.Enabled = $false
$script:knopStop = New-Knop 'Stoppen na deze actie' {
    $script:stopGevraagd = $true
    $script:knopStop.Enabled = $false
    $script:knopStop.Text = 'Stopt na deze actie...'
}
$script:knopStop.AutoSize = $false
$script:knopStop.Visible = $false
$script:vinkHerstel = New-Vinkje 'Eerst een herstelpunt maken' $true { param($afz, $e) $script:maakHerstelpunt = $afz.Checked }
$script:vinkHerstel.BackColor = $script:kTintMint

$vgLijn = New-Object System.Windows.Forms.Panel
$vgLijn.Dock = 'Top'
$vgLijn.Height = 1
$vgLijn.BackColor = $script:kMint
$vg.Controls.Add($vgLijn)
$vg.Controls.AddRange(@($script:lblActie, $script:lblActieTijd, $script:lblFase, $script:balkActie, $script:lblTotaal, $script:lblTotaalTijd, $script:balkTotaal, $script:knopStart, $script:knopStop, $script:vinkHerstel))

$vg.add_Resize({
    $w = $script:vg.ClientSize.Width
    $pad = S 22
    $kb = S 230; $kh = S 46
    $xr = $w - $pad - $kb
    $script:knopStart.SetBounds($xr, (S 12), $kb, $kh)
    $script:knopStop.SetBounds($xr, (S 12), $kb, $kh)
    $script:vinkHerstel.Location = New-Object System.Drawing.Point($xr, (S 64))
    $lw = [Math]::Max((S 200), $xr - $pad - (S 28))
    $tw = S 160
    $tw2 = [Math]::Min((S 330), [int]($lw / 2))   # doorlooptijd + 'nog ca. X min'
    $script:lblActie.SetBounds($pad, (S 8), ($lw - $tw), (S 22))
    $script:lblActieTijd.SetBounds(($pad + $lw - $tw), (S 8), $tw, (S 22))
    $script:lblFase.SetBounds($pad, (S 30), $lw, (S 18))
    $script:balkActie.SetBounds($pad, (S 50), $lw, (S 6))
    $script:lblTotaal.SetBounds($pad, (S 60), ($lw - $tw2), (S 20))
    $script:lblTotaalTijd.SetBounds(($pad + $lw - $tw2), (S 60), $tw2, (S 20))
    $script:balkTotaal.SetBounds($pad, (S 83), $lw, (S 6))
})

function Update-Voortgang {
    if (-not $script:lblActie) { return }
    $nu = Get-Date
    if ($script:uitvoeren) {
        $script:lblActie.Text = $(if ($script:actieTitel) { "Nu: $($script:actieTitel)" } else { 'Bezig...' })
        $script:lblActieTijd.Text = $(if ($script:actieStart) { 'Deze actie: ' + (Format-Duur ($nu - $script:actieStart)) } else { '' })
        $script:lblFase.Text = $script:faseTekst
        $script:balkActie.Tag.Bezig = $true
        $script:balkActie.Tag.Waarde = 0.0
        $tekst = 'Totaal: {0} van {1} klaar   ·   {2} gelukt   ·   {3} mislukt' -f $script:runKlaar, $script:runTotaal, $script:runOk, $script:runFout
        if ($script:stopGevraagd) { $tekst += '   ·   stopt na deze actie' }
        $script:lblTotaal.Text = $tekst
        $rest = $null; try { $rest = Get-RestSchatting } catch { }
        $script:lblTotaalTijd.Text = $(if ($script:runStart) { 'Doorlooptijd ' + (Format-Duur ($nu - $script:runStart)) + $(if ($null -ne $rest -and $script:runTotaal -gt 0 -and $script:runKlaar -lt $script:runTotaal) { '  ·  ' + (Format-Rest $rest) } else { '' }) } else { '' })
        $script:balkTotaal.Tag.Waarde = $(if ($script:runTotaal -gt 0) { $script:runKlaar / $script:runTotaal } else { 0.0 })
    } else {
        $scan = $script:scanModule
        if ($script:wachtendeStart) {
            $script:lblActie.Text = 'Start zodra BitFit klaar is met bekijken'
            $script:lblFase.Text = $(if ($scan -and $scan.InfoLabel) { "$($scan.Naam): $($scan.InfoLabel.Text)" } else { 'Even geduld...' })
        } elseif ($script:bezig) {
            $script:lblActie.Text = $(if ($scan) { "Nog bezig met bekijken: $($scan.Naam)" } else { 'Even bezig met bekijken...' })
            $script:lblFase.Text = $(if ($scan -and $scan.InfoLabel) { "$($scan.InfoLabel.Text)   ·   Je kunt al aanvinken en op Alles starten klikken; BitFit begint zodra dit klaar is." } else { $script:gekozenTekst })
        } else {
            $script:lblActie.Text = 'Klaar om te starten'
            $script:lblFase.Text = $script:gekozenTekst
        }
        $script:lblActieTijd.Text = ''
        $script:balkActie.Tag.Bezig = [bool]$script:bezig
        $script:balkActie.Tag.Waarde = 0.0
        $script:lblTotaal.Text = $script:vorigeRun
        $script:lblTotaalTijd.Text = ''
        $script:balkTotaal.Tag.Waarde = 0.0
    }
    $script:balkActie.Invalidate()
    $script:balkTotaal.Invalidate()
}

# ------------------------------------------------------------------ alles in het venster zetten
$inhoud.Controls.Add($moduleHouder)
$inhoud.Controls.Add($vg)
$moduleHouder.BringToFront()
$form.Controls.Add($inhoud)
$form.Controls.Add($zij)
$form.Controls.Add($kop)
$inhoud.BringToFront()

# ------------------------------------------------------------------ klokken
$script:animKlok = New-Object System.Windows.Forms.Timer
$script:animKlok.Interval = 30
$script:logoBezig = $true
$script:animKlok.add_Tick({
    # De stippen rusten het grootste deel van de tijd: dan hoeft er niets getekend te worden
    $tijd = $script:klok.Elapsed.TotalSeconds
    $springt = $false
    foreach ($i in 0, 1) {
        $fase = ((($tijd - 0.5 * $i) % 4.8) + 4.8) % 4.8 / 4.8
        if ($fase -ge 0.73 -and $fase -le 0.94) { $springt = $true }
    }
    if ($springt -or $script:logoBezig) { $script:logoPaneel.Invalidate() }
    $script:logoBezig = $springt
    if ($script:uitvoeren -or $script:bezig) { $script:balkActie.Invalidate() }
    foreach ($m in $script:modules) { if ($m.Scannen -and $m.VernieuwKnop) { $m.VernieuwKnop.Invalidate() } }
})
$script:secKlok = New-Object System.Windows.Forms.Timer
$script:secKlok.Interval = 1000
$script:secKlok.add_Tick({
    try { Update-Prestaties } catch { }
    try { Test-OnderdelenMeting } catch { }
    try {
        if ($script:opstartFase -eq 1 -and -not $script:infoTaak) {
            $script:opstartFase = 2
            Start-SoftwareScan
            Start-ZoekenUpdates
        } elseif ($script:opstartFase -eq 2 -and -not $script:modVerwijderen.Scannen -and -not $script:modBijwerken.Scannen) {
            $script:opstartFase = 0
            Start-UpdateZoeken
            try { Start-OnderdelenMeting } catch { }
            try { Update-SnelStart } catch { }
            $script:volgendeUpdateCheck = (Get-Date).AddMinutes(3)
        } elseif ($script:opstartFase -eq 0 -and $script:volgendeUpdateCheck -and (Get-Date) -ge $script:volgendeUpdateCheck) {
            # Zolang BitFit open staat elke 3 minuten kijken, stil op de achtergrond
            $script:volgendeUpdateCheck = (Get-Date).AddMinutes(3)
            if (-not $script:updateGeplaatst -and -not $script:uitvoeren) { $script:updateStil = $true; Start-UpdateZoeken }
        }
    } catch { $script:opstartFase = 0 }
    try { Test-UpdateZoeken } catch { }
    if ($script:wachtendeStart -and -not $script:bezig) {
        $wacht = $script:wachtendeStart
        $script:wachtendeStart = $null
        Update-Tellers
        Invoke-Veilig { Start-Uitvoeren $wacht }
    }
    try { Test-Info } catch { Write-Log "Hardware-info: $_" }
    try { Test-SoftwareScan } catch { Write-Log "Software inlezen: $_" }
    try { Test-ZoekenUpdates } catch { Write-Log "Zoeken naar updates: $_" }
    # Keuringsrapport bijwerken als een van de onderdelen is veranderd
    if ($script:keuringVuil -and -not $script:uitvoeren) { $script:keuringVuil = $false; try { Update-Keuring } catch { Write-Log "Keuringsrapport: $($_.Exception.Message)" } }
    # Windows versnellen en Hardware versnellen vooraf bekijken, als je ze nog niet hebt geopend:
    # 3 seconden nadat de softwarelijst en de hardware-info binnen zijn
    if (-not $script:voorafGepland -and -not $script:stil -and $script:opstartFase -ne 1 -and $script:infoKlaar -and
        $script:modVerwijderen.Gescand -and -not $script:modVerwijderen.Scannen) {
        $script:voorafGepland = $true
        $script:voorafNa = (Get-Date).AddSeconds(3)
    }
    # In rust vooraf bekijken (idee: klaar als je erop klikt). Niet als BitFit bezig is of je net iets start.
    if ($script:voorafNa -and (Get-Date) -ge $script:voorafNa -and -not $script:bezig -and -not $script:uitvoeren -and
        -not $script:modVerwijderen.Scannen -and -not $script:modVersnellen.Gescand -and -not $script:modVersnellen.Scannen) {
        $script:voorafNa = $null
        $script:versnelAuto = $true
        Write-Log 'Windows versnellen en Hardware versnellen: vooraf bekijken in rust.'
        Start-VersnelVoorwerk
    }
    # Windows versnellen meten zodra de lijst met software er is (dan zitten ze elkaar niet in de weg)
    if ($script:versnelAuto -and $script:opstartFase -ne 1 -and -not $script:bezig -and -not $script:modVerwijderen.Scannen) {
        $script:versnelAuto = $false
        Invoke-Veilig { Start-VersnelAnalyse }
    }
    Update-Voortgang
    foreach ($m in $script:modules) { if ($m.ZijItem) { $m.ZijItem.Invalidate() } }
})

$form.add_FormClosing({
    param($afz, $e)
    if ($script:bezig) {
        $wat = $(if ($script:uitvoeren -and $script:actieTitel) { $script:actieTitel } else { 'bekijken' })
        if (Show-Vraag "BitFit is nog bezig ($wat).`r`n`r`nToch afsluiten? Wat nu loopt, wordt afgebroken. Een programma dat half verwijderd of bijgewerkt is, kan daarna een herstelactie nodig hebben." 'Warning') {
            Write-Log "Afgesloten tijdens: $wat"
            [Environment]::Exit(0)
        }
        $e.Cancel = $true
    }
})

$form.add_Shown({
    if ($script:opstartScherm) { $script:opstartScherm.Sluiten = $true; $script:opstartScherm = $null; try { $script:form.Activate() } catch { } }
    Invoke-Veilig {
        $wa = [System.Windows.Forms.Screen]::FromControl($script:form).WorkingArea
        if ($script:form.Width -gt $wa.Width -or $script:form.Height -gt $wa.Height) { $script:form.WindowState = 'Maximized' }
        $script:form.Activate()
        Show-Module $(if ($script:startBijwerken) { $script:modBijwerken } else { $script:modKeuring })
        foreach ($mod in $script:modules) { Show-Details $mod $null }
        Update-Tellers
        $script:animKlok.Start()
        $script:secKlok.Start()
        Set-Grafieken $false
        Update-Scherm
        Write-Log "BitFit $script:versieNaam (intern $script:versie, $script:versieDatum) gestart op $env:COMPUTERNAME."
        if ($script:afgesloten.Count) { Write-Log "Ander BitFit-venster gesloten (proces $($script:afgesloten -join ', '))." }
        Write-Opstart 'venster zichtbaar'
        # Direct openen: de vorige uitslag van elk onderdeel meteen tonen; BitFit kijkt daarna opnieuw
        if (-not $script:stil) {
            Restore-SoftwareCache
            foreach ($mod in @($script:modBijwerken, $script:modVersnellen, $script:modHardware)) { [void](Restore-Momentopname $mod) }
            Write-Opstart 'vorige uitslag getoond'
        }
        # Opstarten: hardware-info, de softwarelijst en updates zoeken tegelijk (elk in een eigen werkruimte).
        # Tot 0.79 wachtten de laatste twee op de hardware-info; dat kostte 9 tot 10 seconden.
        # Daarna: nieuwe versie van BitFit zoeken; Windows versnellen vooraf zodra de softwarelijst er is.
        Start-Info
        Start-SoftwareScan
        Start-ZoekenUpdates
        $script:opstartFase = 2
        Remove-OudeLogboeken
        # Eenmalig: Windows laat programma's zichzelf niet aan Start vastmaken, dus een tip hoe je dat doet
        if (-not $script:instellingen['StartTip'] -and -not $script:stil) {
            $script:instellingen['StartTip'] = (Get-Date).ToString('s'); Save-Instellingen
            Show-Toast 'BitFit vastmaken aan Start' 'Open Start, typ BitFit, klik er met de rechtermuisknop op en kies Vastmaken aan Start. Of Vastmaken aan taakbalk.'
        }
    }
})

[void]$form.ShowDialog()
$script:animKlok.Stop()
$script:secKlok.Stop()
[Environment]::Exit(0)
'@
try {
    . ([scriptblock]::Create($script:bitfitCode))
} catch {
    if ($script:opstartScherm) { $script:opstartScherm.Sluiten = $true }
    try { [void][System.Windows.Forms.MessageBox]::Show("BitFit kon niet starten:`r`n`r`n$($_.Exception.Message)", 'BitFit') } catch { }
    exit 1
}

# Visq Loader
# Start:  irm https://raw.githubusercontent.com/cxxge/visq-releases/main/visq.ps1 | iex
# (Diese Datei wird bei jedem Release automatisch ins oeffentliche Repo cxxge/visq-releases kopiert.)
#
# Laedt die neueste Visq.exe aus den GitHub Releases, prueft die SHA-256-Pruefsumme
# und startet sie. Laeuft die PowerShell nicht als Admin, startet sich der Loader selbst
# in einer Admin-PowerShell neu (einmal UAC bestaetigen) - wie bei WinUtil.

& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'   # macht Invoke-WebRequest in PS 5.1 deutlich schneller

    $Repo      = 'cxxge/visq-releases'       # oeffentliches Release-Repo (Quellcode bleibt privat)
    $Asset     = 'Visq.exe'
    $LoaderUrl = "https://raw.githubusercontent.com/$Repo/main/visq.ps1"

    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)

    if (-not $isAdmin) {
        Write-Host ''
        Write-Host '  [*] Visq braucht Adminrechte - starte neu als Administrator (bitte UAC mit "Ja" bestaetigen) ...'
        $shell = (Get-Process -Id $PID).Path   # gleiche PowerShell (5.1 oder 7) wieder verwenden
        $cmd = "irm '$LoaderUrl' | iex"
        try {
            $psi = New-Object System.Diagnostics.ProcessStartInfo $shell
            $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -Command `"$cmd`""
            $psi.UseShellExecute = $true
            $psi.Verb = 'runas'
            [void][System.Diagnostics.Process]::Start($psi)
            Write-Host '  [+] Admin-Fenster geoeffnet - dieses Fenster kann geschlossen werden.' -ForegroundColor Green
        }
        catch {
            Write-Host '  [!] Ohne Adminrechte kann Visq nicht starten (UAC abgelehnt).' -ForegroundColor Yellow
            Write-Host '      Befehl erneut ausfuehren und mit "Ja" bestaetigen.' -ForegroundColor Yellow
        }
        return
    }

    Write-Host ''
    Write-Host '  __     ___               ' -ForegroundColor Cyan
    Write-Host '  \ \   / (_)___  __ _     ' -ForegroundColor Cyan
    Write-Host '   \ \ / /| / __|/ _` |    ' -ForegroundColor Cyan
    Write-Host '    \ V / | \__ \ (_| |    ' -ForegroundColor Cyan
    Write-Host '     \_/  |_|___/\__, |    ' -ForegroundColor Cyan
    Write-Host '                    |_|    ' -ForegroundColor Cyan
    Write-Host ''

    try {
        Write-Host '  [*] Suche neueste Version ...'
        $release = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -Headers @{ 'User-Agent' = 'VisqLoader' }
        $exe = $release.assets | Where-Object name -eq $Asset | Select-Object -First 1
        $sum = $release.assets | Where-Object name -eq "$Asset.sha256" | Select-Object -First 1
        if (-not $exe) { throw "Im Release $($release.tag_name) gibt es keine $Asset." }
        if (-not $sum) { throw "Im Release $($release.tag_name) fehlt $Asset.sha256 - Start abgebrochen." }

        $dir = Join-Path $env:TEMP 'Visq'
        New-Item -ItemType Directory -Force $dir | Out-Null
        $path = Join-Path $dir $Asset

        Write-Host "  [*] Lade $Asset $($release.tag_name) ..."
        Invoke-WebRequest $exe.browser_download_url -OutFile $path -UseBasicParsing

        $sumPath = "$path.sha256"
        Invoke-WebRequest $sum.browser_download_url -OutFile $sumPath -UseBasicParsing
        $expected = ((Get-Content $sumPath -Raw).Trim() -split '\s+')[0].ToLower()
        $actual = (Get-FileHash $path -Algorithm SHA256).Hash.ToLower()
        if ($expected -ne $actual) {
            Remove-Item $path -Force -ErrorAction SilentlyContinue
            throw 'Pruefsumme stimmt nicht - Datei wurde geloescht.'
        }
        Write-Host '  [+] Pruefsumme OK' -ForegroundColor Green

        Write-Host '  [*] Starte Visq ...'
        # Direkt ueber .NET statt Start-Process: so bleibt der Win32-Fehlercode erhalten.
        # Wir laufen schon als Admin, die EXE erbt die Rechte - keine zweite UAC-Abfrage.
        $psi = New-Object System.Diagnostics.ProcessStartInfo $path
        $psi.UseShellExecute = $true
        [void][System.Diagnostics.Process]::Start($psi)
        Write-Host '  [+] Visq laeuft. Dieses Fenster schliesst sich gleich.' -ForegroundColor Green
        Start-Sleep -Seconds 2
        return
    }
    catch {
        # Fehler aus Process.Start kommen als MethodInvocationException mit innerer Win32Exception.
        $code = $null
        $e = $_.Exception
        while ($e) {
            if ($e -is [System.ComponentModel.Win32Exception]) { $code = $e.NativeErrorCode; break }
            $e = $e.InnerException
        }
        if ($code -eq 1223) {
            Write-Host '  [!] Start abgebrochen: Die Adminabfrage (UAC) wurde mit "Nein" beantwortet.' -ForegroundColor Yellow
            Write-Host '      Einfach den Befehl erneut ausfuehren und mit "Ja" bestaetigen.' -ForegroundColor Yellow
        }
        elseif ($code -eq 225) {
            Write-Host '  [!] Windows Defender hat Visq.exe blockiert (Fehler 225).' -ForegroundColor Red
            Write-Host '      Unsignierte Tools werden manchmal faelschlich erkannt - siehe Windows-Sicherheit > Schutzverlauf.' -ForegroundColor Red
        }
        else {
            $msg = if ($e) { $e.Message } else { $_.Exception.Message }
            $suffix = if ($code) { " (Win32-Code $code)" } else { '' }
            Write-Host "  [!] Fehler: $msg$suffix" -ForegroundColor Red
        }
        # Das Admin-Fenster wurde vom Loader geoeffnet und wuerde sich sonst sofort schliessen.
        Write-Host ''
        Read-Host '  Enter druecken zum Schliessen' | Out-Null
    }
}

# Vyrex Loader
# Start:  irm https://raw.githubusercontent.com/cxxge/visq-releases/main/vyrex.ps1 | iex
# (Diese Datei wird bei jedem Release automatisch ins oeffentliche Repo cxxge/visq-releases kopiert.)
#
# Laedt die neueste Vyrex.exe aus den GitHub Releases, prueft die SHA-256-Pruefsumme
# und startet sie (Windows fragt per UAC nach Adminrechten).

& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'   # macht Invoke-WebRequest in PS 5.1 deutlich schneller

    $Repo  = 'cxxge/visq-releases'           # oeffentliches Release-Repo (Quellcode bleibt privat)
    $Asset = 'Vyrex.exe'

    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    Write-Host ''
    Write-Host '  __     __                   ' -ForegroundColor Magenta
    Write-Host '  \ \   / /   _ _ __ _____  __' -ForegroundColor Magenta
    Write-Host '   \ \ / / | | | ''__/ _ \ \/ /' -ForegroundColor Magenta
    Write-Host '    \ V /| |_| | | |  __/>  < ' -ForegroundColor Magenta
    Write-Host '     \_/  \__, |_|  \___/_/\_\' -ForegroundColor Magenta
    Write-Host '          |___/               ' -ForegroundColor Magenta
    Write-Host ''

    try {
        Write-Host '  [*] Suche neueste Version ...'
        $release = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -Headers @{ 'User-Agent' = 'VyrexLoader' }
        $exe = $release.assets | Where-Object name -eq $Asset | Select-Object -First 1
        $sum = $release.assets | Where-Object name -eq "$Asset.sha256" | Select-Object -First 1
        if (-not $exe) { throw "Im Release $($release.tag_name) gibt es keine $Asset." }
        if (-not $sum) { throw "Im Release $($release.tag_name) fehlt $Asset.sha256 - Start abgebrochen." }

        $dir = Join-Path $env:TEMP 'Vyrex'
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

        Write-Host '  [*] Starte Vyrex (bitte UAC bestaetigen) ...'
        Start-Process -FilePath $path -Verb RunAs
    }
    catch [System.InvalidOperationException] {
        Write-Host '  [!] Start abgebrochen (UAC abgelehnt).' -ForegroundColor Yellow
    }
    catch {
        Write-Host "  [!] Fehler: $($_.Exception.Message)" -ForegroundColor Red
    }
}

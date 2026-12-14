<#
.SYNOPSIS
    Crea una copia (di norma senza dati) di un'app QSEoW, da tenere a disposizione per il ripristino.

.DESCRIPTION
    Esegue a mano, non pensato per la schedulazione:
      1. risolve l'app di origine (ID oppure nome) con Qlik-CLI
      2. la esporta (-skipdata di default; con -ConDati include i dati)
      3. reimporta il .qvf (via upload HTTP) con il nome BKP_<nome>_<data>
      4. aggiunge in coda alla descrizione una nota di backup, senza perdere
         la descrizione eventualmente gia' presente nell'app
      5. opzionalmente applica un tag, pubblica la copia in uno stream e
         conserva il .qvf su disco

    Se -Stream non e' indicato, la copia resta non pubblicata nell'area di lavoro
    dell'utente che esegue lo script.

    Il file .qvf viene caricato dalla macchina che esegue lo script (Import-QlikApp -upload),
    quindi non serve che il percorso sia visibile al server Qlik Sense.

    Gli errori nei passaggi facoltativi (descrizione, tag, pubblicazione) generano
    un avviso ma non annullano la copia gia' creata.

.PARAMETER App
    ID (GUID) oppure nome esatto dell'app di origine.

.PARAMETER Server
    Hostname/FQDN del server Qlik Sense (nodo con Repository).

.PARAMETER Stream
    (Facoltativo) Nome dello stream in cui pubblicare la copia.
    Lo stream deve esistere e l'utente deve avere il diritto di pubblicarvi.

.PARAMETER CartellaQvf
    (Facoltativo) Cartella dove conservare anche il file .qvf esportato.
    Se omesso il .qvf e' temporaneo e viene cancellato.

.PARAMETER Tag
    (Facoltativo) Nome di un tag da applicare alla copia.
    Il tag deve gia' esistere in QMC (Tags); se non esiste viene mostrato un avviso
    e il tag non viene applicato. Se omesso, nessun tag viene applicato.

.PARAMETER ConDati
    Include i dati nell'export (attenzione allo spazio disponibile).

.PARAMETER TrustAllCerts
    Ignora gli errori di certificato. Usare solo se necessario.

.EXAMPLE
    .\QSEoW-App-Backup.ps1 -App "Vendite" -Server "qlik.cliente.local"

    Copia senza dati dell'app "Vendite", lasciata non pubblicata.

.EXAMPLE
    .\QSEoW-App-Backup.ps1 -App "Vendite" -Server "qlik.cliente.local" -Stream "Backup"

    Come sopra, ma la copia viene pubblicata nello stream "Backup".

.EXAMPLE
    .\QSEoW-App-Backup.ps1 -App "b1b98848-7813-40ca-9563-8585230c189a" -Server "qlik.cliente.local" -CartellaQvf "D:\BackupQvf" -Tag "COPIA_BACKUP"

    App indicata per ID, .qvf conservato in D:\BackupQvf, tag applicato (se esiste in QMC).

.NOTES
    Richiede il modulo Qlik-CLI e il diritto di esportazione sull'app di origine,
    oltre al diritto di creare app (e pubblicare, se si usa -Stream).
    I nomi dei parametri di alcuni cmdlet possono variare con la versione di Qlik-CLI:
    verificare con Get-Command <cmdlet> -Syntax. Testato con Qlik-CLI 1.23.1.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)] [string]$App,
    [Parameter(Mandatory = $true)] [string]$Server,
    [string]$Stream,
    [string]$CartellaQvf,
    [string]$Tag,
    [switch]$ConDati,
    [switch]$TrustAllCerts
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

if (-not (Get-Module -ListAvailable -Name Qlik-Cli)) {
    throw "Modulo Qlik-Cli non trovato. Installarlo con: Install-Module -Name Qlik-Cli"
}
Import-Module Qlik-Cli

Write-Host "Connessione a $Server..." -ForegroundColor Cyan
$connectArgs = @{ ComputerName = $Server; UseDefaultCredentials = $true }
if ($TrustAllCerts) { $connectArgs.TrustAllCerts = $true }
Connect-Qlik @connectArgs | Out-Null

# --- 1. Risoluzione dell'app di origine (ID o nome) ---
$guidRegex = '^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$'
if ($App -match $guidRegex) {
    $trovate = @(Get-QlikApp -filter "id eq $App")
}
else {
    $nomeEsc = $App.Replace("'", "''")
    $trovate = @(Get-QlikApp -filter "name eq '$nomeEsc' and published eq true")
    if ($trovate.Count -eq 0) {
        # nessuna app pubblicata con quel nome: provo anche tra quelle non pubblicate
        $trovate = @(Get-QlikApp -filter "name eq '$nomeEsc'")
    }
}

if ($trovate.Count -eq 0) { throw "Nessuna app trovata per '$App'." }
if ($trovate.Count -gt 1) {
    $elenco = ($trovate | ForEach-Object { "  - $($_.name) [$($_.id)] stream: $($_.stream.name)" }) -join "`n"
    throw "Piu' app corrispondono a '$App'. Rilanciare con l'ID:`n$elenco"
}
$origine = $trovate[0]
Write-Host "App di origine: $($origine.name) [$($origine.id)]" -ForegroundColor Gray

# --- 2. Export ---
$timestamp = Get-Date -Format "yyyyMMdd_HHmm"
$nomeSicuro = ($origine.name -replace '[\\/:*?"<>|]', '_')
$nomeCopia = "BKP_${nomeSicuro}_$timestamp"

if ($CartellaQvf) {
    New-Item -ItemType Directory -Force -Path $CartellaQvf | Out-Null
    $cartellaLavoro = $CartellaQvf
}
else {
    $cartellaLavoro = Join-Path $env:TEMP "QlikCopia_$([guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Force -Path $cartellaLavoro | Out-Null
}
$fileQvf = Join-Path $cartellaLavoro "$nomeCopia.qvf"

try {
    $modalita = if ($ConDati) { "con dati" } else { "senza dati" }
    Write-Host "Esportazione $modalita in $fileQvf ..." -ForegroundColor Cyan
    if ($ConDati) { Export-QlikApp -id $origine.id -filename $fileQvf | Out-Null }
    else          { Export-QlikApp -id $origine.id -filename $fileQvf -skipdata | Out-Null }

    if (-not (Test-Path $fileQvf) -or (Get-Item $fileQvf).Length -eq 0) {
        throw "Export non riuscito: file assente o vuoto ($fileQvf)."
    }

    # --- 3. Import come nuova app (upload HTTP: il file e' letto da questa macchina) ---
    Write-Host "Importazione come '$nomeCopia' ..." -ForegroundColor Cyan
    $copia = Import-QlikApp -file $fileQvf -name $nomeCopia -upload
    if (-not $copia -or -not $copia.id) { throw "Import non riuscito: nessun ID restituito." }
    Write-Host "Copia creata: $($copia.name) [$($copia.id)]" -ForegroundColor Green

    # --- 4. Operazioni facoltative: errori qui NON annullano la copia ---
    try {
        $notaBackup = "Copia di $($origine.name) [$($origine.id)] del $(Get-Date -Format 'dd/MM/yyyy HH:mm')"
        $propDescr = $origine.PSObject.Properties['description']
        $descrOriginale = if ($propDescr) { [string]$propDescr.Value } else { "" }
        $nuovaDescr = if ([string]::IsNullOrWhiteSpace($descrOriginale)) {
            $notaBackup
        } else {
            "$($descrOriginale.TrimEnd())`r`n`r`n--- $notaBackup"
        }

        $updArgs = @{ id = $copia.id; description = $nuovaDescr }
        if ($Tag) { $updArgs.tags = $Tag }
        Update-QlikApp @updArgs | Out-Null
        Write-Host "Descrizione$(if ($Tag) { " e tag '$Tag'" }) applicati." -ForegroundColor Gray
    }
    catch {
        Write-Warning "Aggiornamento non riuscito: $($_.Exception.Message)"
    }

    if ($Stream) {
        try {
            Publish-QlikApp -id $copia.id -stream $Stream | Out-Null
            Write-Host "Copia pubblicata nello stream '$Stream'." -ForegroundColor Green
        }
        catch {
            Write-Warning "Pubblicazione in '$Stream' non riuscita (la copia esiste, non pubblicata): $($_.Exception.Message)"
        }
    }

    Write-Host ""
    Write-Host "Origine : $($origine.name) [$($origine.id)]"
    Write-Host "Copia   : $($copia.name) [$($copia.id)]"
    if ($CartellaQvf) { Write-Host "QVF     : $fileQvf" }
}
finally {
    if (-not $CartellaQvf -and (Test-Path $cartellaLavoro)) {
        Remove-Item -Path $cartellaLavoro -Recurse -Force -ErrorAction SilentlyContinue
    }
}

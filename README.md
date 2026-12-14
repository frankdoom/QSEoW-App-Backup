# QSEoW-App-Backup

Script PowerShell che crea una **copia di backup** di un'app di **Qlik Sense Enterprise on Windows (QSEoW)** usando [Qlik-CLI](https://github.com/ahaydon/Qlik-Cli-Windows), da tenere a disposizione per il ripristino.

Pensato per l'esecuzione manuale (non per la schedulazione).

## Cosa fa

1. Risolve l'app di origine tramite ID (GUID) o nome esatto.
2. La esporta, di default **senza dati** (`-skipdata`).
3. Reimporta il `.qvf` come nuova app chiamata `BKP_<nome>_<yyyyMMdd_HHmm>`, tramite upload HTTP.
4. Aggiunge in coda alla descrizione una nota di backup, **mantenendo la descrizione già presente** nell'app.
5. Facoltativo: applica un tag, pubblica la copia in uno stream, conserva il `.qvf` su disco.

Gli errori nei passaggi facoltativi (descrizione, tag, pubblicazione) generano un avviso ma non annullano la copia già creata.

## Requisiti

- Windows PowerShell 5.1 (o superiore)
- Modulo Qlik-CLI (testato con 1.23.1):
  ```powershell
  Install-Module -Name Qlik-Cli
  ```
- Diritti sull'app di origine: **esportazione**. Sul server: **creazione app** e, se si usa `-Stream`, **pubblicazione** nello stream indicato.
- Accesso al Repository Service del server Qlik Sense con le credenziali dell'utente corrente.

## Utilizzo

```powershell
.\QSEoW-App-Backup.ps1 -App <nome|ID> -Server <hostname> [opzioni]
```

### Parametri

| Parametro | Obbligatorio | Descrizione |
|---|---|---|
| `-App` | sì | ID (GUID) oppure nome esatto dell'app di origine. Se più app hanno lo stesso nome, lo script le elenca e chiede di usare l'ID. |
| `-Server` | sì | Hostname/FQDN del server Qlik Sense (nodo con Repository). |
| `-Stream` | no | Stream in cui pubblicare la copia. Se omesso, la copia resta non pubblicata nell'area di lavoro dell'utente. |
| `-CartellaQvf` | no | Cartella in cui conservare il `.qvf` esportato. Se omesso, il file è temporaneo e viene cancellato. |
| `-Tag` | no | Tag da applicare alla copia. Deve già esistere in QMC; se non esiste viene mostrato un avviso. Se omesso, nessun tag. |
| `-ConDati` | no | Include i dati nell'export (attenzione allo spazio disponibile). |
| `-TrustAllCerts` | no | Ignora gli errori di certificato. Usare solo se necessario. |

### Esempi

Copia senza dati, non pubblicata:

```powershell
.\QSEoW-App-Backup.ps1 -App "Vendite" -Server "qlik.cliente.local"
```

Copia pubblicata nello stream `Backup`:

```powershell
.\QSEoW-App-Backup.ps1 -App "Vendite" -Server "qlik.cliente.local" -Stream "Backup"
```

App indicata per ID, `.qvf` conservato su disco e tag applicato:

```powershell
.\QSEoW-App-Backup.ps1 -App "b1b98848-7813-40ca-9563-8585230c189a" -Server "qlik.cliente.local" -CartellaQvf "D:\BackupQvf" -Tag "COPIA_BACKUP"
```

## Descrizione della copia

La nota aggiunta ha questa forma:

```
<descrizione originale dell'app, se presente>

--- Copia di <nome app> [<id app>] del 14/12/2026 20:54
```

Se l'app di origine non ha descrizione, resta solo la nota di backup.

## Risoluzione dei problemi

**`(400) Richiesta non valida` durante l'importazione**
Senza `-upload`, `Import-QlikApp` usa `/qrs/app/import`, che chiede al *server* di leggere il file da un percorso locale al server stesso. Se lo script è lanciato da un'altra macchina, il percorso non è valido. Lo script usa già `-upload`, che invia il file via HTTP come fa QMC.

**`Tag with name '...' not found`**
Il tag non esiste in QMC. Crealo da *Tags → Create new* oppure ometti `-Tag`.

**Pubblicazione non riuscita**
Verifica che il nome dello stream sia esatto (`Get-QlikStream | Select-Object name`) e che l'utente abbia il diritto di pubblicare in quello stream. La copia resta comunque disponibile, non pubblicata.

**Errori TLS / "The underlying connection was closed"**
Windows PowerShell 5.1 usa di default protocolli TLS vecchi. Lo script abilita TLS 1.2 all'avvio.

**Execution policy / script non firmato**
Lancia lo script da un percorso locale (non UNC) oppure:
```powershell
powershell.exe -ExecutionPolicy Bypass -File .\QSEoW-App-Backup.ps1 -App "Vendite" -Server "qlik.cliente.local"
```

**Parametri dei cmdlet diversi nella tua versione di Qlik-CLI**
Controlla con `Get-Command Import-QlikApp -Syntax` (e analoghi per `Export-QlikApp`, `Update-QlikApp`, `Publish-QlikApp`).

## Note

- L'export senza dati contiene struttura, script e oggetti dell'app, ma non i dati: dopo un ripristino serve un reload.
- Con `-ConDati` il `.qvf` può essere molto grande: verifica lo spazio disponibile nella cartella di lavoro.

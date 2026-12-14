# QSEoW App Backup

Script PowerShell per creare **copie di backup di applicazioni Qlik Sense Enterprise on Windows (QSEoW)** tramite **Qlik-CLI**.

Lo script esporta un'app esistente e la reimporta come nuova applicazione, senza modificare l'originale. Per impostazione predefinita la copia **non contiene i dati**; è possibile includerli esplicitamente.

> **Nota:** è uno strumento da eseguire manualmente, non progettato per la schedulazione. Non sostituisce una strategia completa di backup e disaster recovery di Qlik Sense.

## Funzionalità

- Individua l'app di origine tramite **GUID** oppure **nome esatto**.
- Se il nome corrisponde a più app, richiede di specificare il GUID.
- Esporta l'app in formato `.qvf`, **senza dati** per default (`-skipdata`).
- Reimporta il file come nuova app denominata `BKP_<nome_app>_<yyyyMMdd_HHmm>`.
- Tenta di applicare il tag `COPIA_BACKUP` (personalizzabile) e una descrizione con i riferimenti all'originale.
- Può pubblicare la copia in uno stream indicato.
- Può conservare il file `.qvf` in una cartella scelta; altrimenti usa un file temporaneo che viene eliminato al termine.

## Requisiti

- Ambiente **Qlik Sense Enterprise on Windows** raggiungibile dal computer che esegue lo script.
- **Windows PowerShell** con il modulo **Qlik-Cli** installato.
- Credenziali Windows utilizzabili per la connessione al server (`-UseDefaultCredentials`).
- Permessi Qlik adeguati per leggere ed esportare l'app sorgente, importare una nuova app e, se richiesto, applicare metadati e pubblicare nello stream.
- Spazio disco sufficiente per il `.qvf`, soprattutto se si utilizza `-ConDati`.

Installazione del modulo (se necessario):

```powershell
Install-Module -Name Qlik-Cli
```

> **Compatibilità:** i parametri dei cmdlet Qlik-CLI possono cambiare tra versioni. Verificare quelli disponibili con `Get-Help Export-QlikApp -Parameter *` e gli analoghi comandi per `Import-QlikApp`, `Update-QlikApp` e `Publish-QlikApp`.

## Utilizzo

Aprire PowerShell nella cartella contenente lo script e avviarlo con i parametri desiderati.

### 1. Backup senza dati

```powershell
.\Copia-AppProduzione.ps1 -App "Vendite" -Server "qlik.cliente.local"
```

Crea una nuova app non pubblicata nell'area di lavoro dell'utente che esegue lo script. Il `.qvf` temporaneo viene eliminato.

### 2. Backup pubblicato in uno stream

```powershell
.\Copia-AppProduzione.ps1 -App "Vendite" -Server "qlik.cliente.local" -Stream "Backup"
```

### 3. Backup con conservazione del QVF

```powershell
.\Copia-AppProduzione.ps1 -App "b1b98848-7813-40ca-9563-8585230c189a" -Server "qlik.cliente.local" -CartellaQvf "D:\BackupQvf"
```

### 4. Backup comprensivo dei dati

```powershell
.\Copia-AppProduzione.ps1 -App "Vendite" -Server "qlik.cliente.local" -ConDati -CartellaQvf "D:\BackupQvf"
```

### 5. Tag personalizzato e certificati non attendibili

```powershell
.\Copia-AppProduzione.ps1 -App "Vendite" -Server "qlik.cliente.local" -Tag "BACKUP_MANUALE" -TrustAllCerts
```

**Sicurezza:** utilizzare `-TrustAllCerts` solo quando strettamente necessario, perché disabilita la verifica degli errori di certificato.

## Parametri

| Parametro | Obbligatorio | Default | Descrizione |
|---|---|---|---|
| `-App` | Sì | | GUID o nome esatto dell'app sorgente. |
| `-Server` | Sì | | Hostname/FQDN del nodo Qlik Sense con Repository. |
| `-Stream` | No | Non pubblicata | Nome dello stream in cui pubblicare la copia. |
| `-CartellaQvf` | No | Cartella temporanea | Percorso in cui conservare il `.qvf`. |
| `-Tag` | No | `COPIA_BACKUP` | Tag da applicare alla copia. |
| `-ConDati` | No | Disattivato | Include i dati nell'esportazione. |
| `-TrustAllCerts` | No | Disattivato | Ignora gli errori dei certificati TLS. |

## Comportamento e gestione degli errori

1. Lo script si connette al server con `Connect-Qlik` e le credenziali Windows correnti.
2. Cerca l'app per GUID oppure per nome. In caso di ricerca per nome, privilegia le app pubblicate; se non ne trova, cerca anche tra quelle non pubblicate.
3. Esporta l'app e verifica che il file esista e non sia vuoto.
4. Importa il `.qvf` come **nuova applicazione**, con un nuovo ID.
5. Prova ad applicare tag e descrizione e, se richiesto, a pubblicarla nello stream.
6. Se non è stata indicata `-CartellaQvf`, elimina la cartella temporanea anche in caso di errore.

**Importante:** eventuali errori nell'applicazione di tag/descrizione o nella pubblicazione producono un warning, ma **non annullano la copia già importata**. Se l'esportazione o l'importazione falliscono, invece, l'esecuzione si interrompe.

Il nome del backup utilizza un timestamp con precisione al minuto. Le copie generate nello stesso minuto possono avere lo stesso nome: verificare i risultati se si eseguono backup ravvicinati.

## Ripristino

La copia importata è già disponibile nell'ambiente Qlik Sense, nell'area di lavoro dell'utente o nello stream scelto. In alternativa, se è stato conservato il file `.qvf`, può essere reimportato in seguito.

- **Backup senza dati:** conserva il contenuto dell'app esportato senza il dataset caricato; per riottenere i dati è necessario poter eseguire un reload con connessioni e sorgenti disponibili.
- **Backup con dati:** include anche i dati presenti nell'app al momento dell'esportazione, con maggiore occupazione di spazio.

Il processo non garantisce il ripristino di tutte le dipendenze esterne all'app, come connessioni, sorgenti dati, autorizzazioni, stream o configurazioni del server.

## Avvertenze

- Eseguire prima una prova su un'app non critica.
- Controllare i permessi necessari e l'esistenza dello stream di destinazione.
- Non considerare un warning di pubblicazione come un fallimento dell'importazione: verificare la copia nell'area di lavoro.
- Se il `.qvf` contiene dati sensibili, conservarlo in un percorso protetto.
- Il codice PowerShell condiviso contiene righe separatrici come `--- 1. Risoluzione ... ---` e `--- 2. Export ---`: **devono essere convertite in commenti PowerShell** (per esempio `# --- 1. Risoluzione ... ---`) prima dell'esecuzione, altrimenti causano errori.

## Licenza

Consultare l'eventuale file `LICENSE` del repository per le condizioni d'uso.

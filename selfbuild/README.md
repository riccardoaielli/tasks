# Tasks.org per macOS: build personale

Questa cartella esiste solo nel branch `selfbuild` del fork
[`riccardoaielli/tasks`](https://github.com/riccardoaielli/tasks). Serve a compilare
in locale l'app desktop di [Tasks.org](https://github.com/tasks/tasks) (GPL-3.0)
per Apple Silicon, con la sincronizzazione CalDAV attiva senza abbonamento.

## Come funziona

- Upstream sblocca già le funzioni Pro nelle build di debug (`debugProFlow` in
  `kmp/src/commonMain/kotlin/org/tasks/billing/DebugPro.kt`). La patch
  [`unlock-pro.patch`](unlock-pro.patch) cambia **una riga** perché valga anche
  nella build release.
- La patch viene applicata **solo durante la build** e poi tolta. Il branch è
  quindi "upstream + cartella `selfbuild/`": gli aggiornamenti da upstream sono
  un semplice merge che non va mai in conflitto.
- Strumenti (JDK 25 Temurin, zig, librerie native SQLite) sono in
  `~/Library/Caches/tasks-selfbuild`: niente sudo né modifiche di sistema.
  Per rimuovere tutto basta cancellare quella cartella.

## Uso quotidiano

Aggiornare all'ultima release stabile, ricompilare e reinstallare in `/Applications`:

```bash
selfbuild/update.sh
```

Altre opzioni:

| Comando | Effetto |
| --- | --- |
| `selfbuild/update.sh 15.15.0-beta01` | un tag specifico (anche beta) |
| `selfbuild/update.sh --main` | ultimo codice di sviluppo (meno stabile) |
| `selfbuild/update.sh --no-push` | non aggiorna il fork su GitHub |
| `selfbuild/build.sh --install` | ricompila la versione attuale senza aggiornare |

Le nuove release sono elencate su <https://github.com/tasks/tasks/releases>.
I dati dell'app restano in `~/Library/Application Support/Tasks.org` e sono
conservati tra un aggiornamento e l'altro.

## Su un altro Mac

Due strade:

1. **Copia l'app**: porta `selfbuild/dist/Tasks.org-<versione>-macos-arm64.zip`
   sull'altro Mac, scompattalo e sposta `Tasks.org.app` in `/Applications`.
   Poiché l'app non è firmata da Apple, al primo avvio esegui:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Tasks.org.app
   ```

2. **Compila anche lì** (consigliato, così può aggiornarsi da solo):

   ```bash
   git clone -b selfbuild https://github.com/riccardoaielli/tasks.git ~/Documents/Progetti/tasks
   ```

   ```bash
   cd ~/Documents/Progetti/tasks && selfbuild/setup.sh && selfbuild/update.sh
   ```

   Requisiti: Xcode Command Line Tools e GitHub CLI (`gh`) loggata su
   github.com con l'account personale `riccardoaielli`.

## Sicurezza dell'account GitHub

`setup.sh` configura **solo in questo repo**:

- `user.email = riccardoluigi.aielli@mail.polimi.it` (la config globale aziendale
  non viene usata);
- credenziali per github.com solo tramite `gh` con utente `riccardoaielli`
  (ignorando Git Credential Manager);
- `upstream` (tasks/tasks) con push disabilitato;
- un hook `pre-push` che blocca push verso remote diversi dal fork o con commit
  firmati da un'email diversa da quella personale.

`update.sh` verifica inoltre che `gh` sia loggato come `riccardoaielli` prima
di qualsiasi push.

## Se la patch non si applica più

Succede solo se upstream modifica `DebugPro.kt`. `build.sh` si ferma con le
istruzioni: basta fare in modo che il ramo `else` restituisca `flowOf(true)` e
rigenerare la patch con `git diff > selfbuild/unlock-pro.patch`.

## Nota

Tasks.org è sviluppato da una sola persona: se l'app ti è utile, valuta
comunque di sostenerla quando ti è possibile.

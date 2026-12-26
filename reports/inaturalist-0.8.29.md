# ITALIC Go 0.8.29+44 — integrazione iNaturalist

Versione locale, senza commit o push. Il numero 0.8.29 evita di sovrascrivere i pacchetti 0.8.28 già presenti in `dist/native-0.8.28`.

## Mappatura

| Dato ITALIC Go | Destinazione iNaturalist |
|---|---|
| Nome e livello | `species_guess`, `taxon_id` solo dopo ricerca esplicita di corrispondenza esatta e univoca di nome e rango attivi; livello e ID ITALIC in descrizione |
| Data/ora | `observed_on_string` con offset o UTC; prima data osservata esplicita, poi data plot se associato |
| Coordinate | `latitude`, `longitude` (WGS84), solo con consenso; `geoprivacy` privata predefinita |
| Incertezza | `positional_accuracy` intero arrotondato per eccesso per non sottostimare; valore originale in descrizione |
| Quota | Descrizione: quota s.l.m., quota GPS, riferimento e accuratezza se disponibili; nessuna quota inventata |
| Substrato, note, nome plot | Descrizione con consenso esplicito, poiché pubblica anche quando posizione privata; filtro riconoscimento coordinate, non garanzia di anonimizzazione del testo libero |
| Determinatore e metodo | Descrizione con i dati disponibili; nessuna identificazione comunitaria sovrascritta |
| Plot | ID, data, superficie in m², substrato e note se autorizzati; recupero `plotId`/`sourcePlotId`, precedenza ai dati propri del campione |
| Foto | Foto selezionate in ordine, ricodificate senza EXIF, checkpoint UUID e hash individuali, stessa osservazione remota |
| Inventario plot | Rimane locale/ZIP: non crea osservazioni fittizie per taxa solo elencati |

Le note e i dati di plot sono conservati come descrizione pubblica, non come Observation Fields arbitrari: i campi aggiuntivi sono definiti dagli utenti e non sono stati scelti ID di campo senza una verifica semantica. Il file originale e l'archivio locale non vengono cancellati.

## Funzionamento

Aprire una scheda osservazione → **Invia a iNaturalist**; oppure aprire un plot → **Invia osservazioni del plot a iNaturalist**. Collegare l'account, selezionare le osservazioni da inviare, verificare la corrispondenza tassonomica facoltativa, scegliere coordinate/privacy, note e foto. Controllare l'anteprima e confermare ogni invio. La selezione multipla presenta una conferma individuale; gli invii non sono automatici in background.

Il giornale locale `italicapp_inaturalist` mantiene lo schema DB 1; i nuovi attributi sono campi dei record esistenti (hash foto, checkpoint, opzioni, data completamento, hash descrizione). Nessuna migrazione distruttiva. Il controllo finale rilegge l'osservazione autenticata, verificando proprietario/UUID, foto e dati attesi. Un risultato non corrispondente resta incompleto con link remoto. Un invio ambiguo viene riconciliato, mai ricreato ciecamente. Un checkpoint incompleto creato prima di 0.8.29 con payload diverso viene bloccato per non creare duplicati.

L'aggiornamento della **sola descrizione** usa `PUT /observations/{id}` con `ignore_photos: true` e controllo hash della descrizione remota prima e dopo. Non cambia foto o identificazioni; conflitti, modifiche dei dati nativi e record storici senza baseline verificata richiedono apertura della scheda sul sito. Non è una sincronizzazione bidirezionale. Le note libere possono comunque rivelare un luogo (es. toponimi), quindi sono disattivate per impostazione iniziale e l'utente deve verificare quanto pubblica. Lo stesso vale per dettagli riconoscibili nelle foto e metadati altimetrici.

## OAuth e verifica API

Riutilizzati OAuth PKCE, callback `it.italic.italicapp:/oauthredirect`, archivio sicuro e token JWT. Occorre un client ID pubblico realmente registrato e impostato tramite `--dart-define=INATURALIST_CLIENT_ID=...` o variabile del repository. Nessun segreto client. La registrazione effettiva non è verificata in questa sessione.

Fonti consultate il 26/12/2026:
- https://www.inaturalist.org/pages/api+reference
- https://www.inaturalist.org/pages/api+recommended+practices
- https://api.inaturalist.org/v1/swagger.json (schema `PutObservation`, `Observation`, `ObservationPhoto`; `ignore_photos` obbligatorio per non eliminare immagini)
- https://help.inaturalist.org/en/support/solutions/articles/151000178357-how-to-use-observation-fields

Lo schema v1 di scrittura espone esplicitamente nome/taxon/descrizione, ma è meno dettagliato della risposta per i metadati geografici: questi utilizzano le chiavi del servizio preesistente, con verifica finale remota. L'effettivo comportamento del server deve essere verificato con l'account di prova.

## Verifiche locali

Aggiunti test HTTP mock per tre foto con errore intermedio, aggiornamento descrizione e conflitto remoto, plot di origine con data propria, incertezza manuale, lookup ambiguo e dati assenti. Estesi i mock per l'accertamento della risposta remota. Formattazione Dart eseguita e `git diff --check` senza segnalazioni sui file modificati. Flutter analyze/build APK/build iOS bloccati nella cache SDK esterna alla workspace (`Operation not permitted` su `engine.stamp` e `engine.realm`); tentativi alternativi di analisi e test non hanno restituito un risultato conclusivo. Nessuna pubblicazione reale e nessun nuovo APK/IPA verificato; i pacchetti 0.8.28 restano intatti. Non considerare la release pronta per distribuzione prima di test/build su un ambiente Flutter scrivibile e verifica OAuth end-to-end.

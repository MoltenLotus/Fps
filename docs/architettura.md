# Architettura

```
tastiera/pad ─ PlayerInput ─ PlayerCmd ─┬─ GameClient (predizione) ─ GameView, Hud
                                        │        ▲ aggiornamenti
                                        ▼        │
                              Transport ─ GameServer (decide)
                                        └── PlayerSim.step() usato da entrambi
```

| Cartella | Contenuto |
|---|---|
| `config/` | `GameConfig`: unico file con i valori [REG] |
| `sim/` | `PlayerSim.step(stato, comando)`, stato, comando, mondo fisico, comandi registrati |
| `arena/` | `ArenaData` (geometria come dati) e `ArenaView` (disegno) |
| `net/` | messaggi binari, trasporti in memoria ed ENet, rete disturbata simulata |
| `game/` | `GameServer`, `GameClient`, `Session` (solo, ospita, entra) |
| `client/` | applicazione, menu, HUD, input, telecamera, sagome |
| `tests/` | suite, processi di prova, intermediario UDP, schermate |

## Simulazione
- Un passo dura 1/60 s. `PlayerSim` non conserva nulla tra un passo e l'altro: tutto sta in `PlayerState`. Si può quindi rieseguire più volte nello stesso fotogramma.
- Le collisioni usano `PhysicsServer3D.body_test_motion` (Jolt) in uno spazio fisico proprio con sola geometria statica. I giocatori non si urtano.
- Velocità e quota si integrano in modo esatto, quindi altezze e tempi coincidono con le formule dei requisiti.
- Scivolata: una pressione in volo si prenota in `PlayerState` (`slide_held` finché il tasto resta premuto, `slide_buffer` per un tocco) e si consuma al primo passo a terra. `sprint_flight` ricorda se il volo è partito in sprint, `land_grace` tiene aperta la finestra dopo l'atterraggio.
- Sprint del pad: L3 lo accende e basta; `PlayerInput` lo spegne quando la direzione non è più in avanti, controllandola a ogni evento e non solo a ogni passo. La simulazione vede sempre un comando tenuto, come Shift.
- L'oscillazione in sprint sta solo in `GameView`, sommata alla telecamera dopo tutto il resto.
- Jetpack: l'accensione scala subito il 10% e copre i primi 0,1 s di spinta; il pieno dura 1,0 s in tutto.

## Rete
- **Client verso server**: solo comandi di 7 byte (pulsanti, movimento, sguardo) con numero di sequenza. Ogni pacchetto ripete gli ultimi 8: per perderne uno devono sparire 8 pacchetti di fila.
- **Server**: esegue un comando per passo, con una coda di 2 contro le variazioni di latenza. Chi invia di più non va più veloce. Per ogni giocatore conta di quanti passi il suo tempo è indietro dal primo comando eseguito: fino a 15 (250 ms) si recuperano; oltre, il server esegue i passi mancanti con comandi rilasciati e scarta i comandi che arrivano dopo per quei passi. Un tasto rimasto premuto non vale come nuova pressione quando i comandi riprendono.
- **Recupero dopo uno scatto**: il server comunica a ogni giocatore di quanti passi è indietro. Se il ritardo dura mezzo secondo il client esegue e invia un passo in più ogni 10, senza superare quel ritardo, finché si azzera; la telecamera distribuisce lo spostamento in più sui fotogrammi seguenti. Un client truccato non ci guadagna: il server esegue comunque al massimo i passi di cui il giocatore è indietro.
- **Server verso client**: 30 volte al secondo lo stato completo del proprio giocatore e una vista ridotta degli altri.
- **Riconciliazione**: il client confronta lo stato ricevuto con quello previsto per lo stesso comando. Se differiscono riparte da quello del server e riesegue i comandi in sospeso.
- **Remoti**: interpolati 100 ms nel passato.
- **Difese**: lunghezza e contenuto di ogni messaggio verificati, solo interi nei comandi, nessun oggetto deserializzato, espulsione dopo 2 s di abuso.
- "Gioca da solo" usa lo stesso server con un trasporto in memoria: nessuna porta aperta.

`Protocol.VERSION` va aumentata a ogni modifica dei messaggi, di `PlayerState` o delle regole di movimento.

## Come estendere
- **Bot**: basta un `GameClient` collegato con `MemoryLink.connect_client()` e una funzione che produce `PlayerCmd`. `tests/support/mixed_driver.gd` è un esempio.
- **Armi**: nuovi bit in `PlayerCmd.buttons`; lo stato dell'arma va in `PlayerState`, il colpo si decide in `GameServer`. Per la compensazione della latenza servirà conservare le posizioni recenti dei giocatori sul server.
- **Mappe**: un altro elenco di pezzi come `ArenaData.pieces()`.

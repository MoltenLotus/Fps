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
| `config/` | valori [REG]: `GameConfig` (movimento, vita, partita, rete) e `WeaponDef` in `weapons.gd` (una riga per arma) |
| `sim/` | `PlayerSim.step(stato, comando)`, `ClimbSim` (scavalcare e arrampicarsi), `WeaponSim` (arma), `Shot` (colpo e dispersione), `HitZones`, stato, comando, mondo fisico, comandi registrati |
| `arena/` | `ArenaData` (geometria come dati), `ArenaRoutes` (percorsi dei bot come dati) e `ArenaView` (disegno) |
| `net/` | messaggi binari, trasporti in memoria ed ENet, rete disturbata simulata |
| `game/` | `GameServer`, `Combat` (compensazione e colpi), `GameClient`, `Session` (solo, ospita, entra) |
| `bots/` | `BotBrain` (decide), `BotView` (percepisce), `BotNav`, `BotFight`, `BotAim`, `BotSkill`; vivono solo sul server |
| `client/` | applicazione, menu, HUD, input, telecamera, sagome, modelli delle armi, effetti, suoni |
| `client/modelli/` | modelli e texture già pronti: il fucile d'assalto |
| `art/` | script Blender che generano `client/modelli/`; Godot non li vede e non entrano nell'eseguibile |
| `tests/` | suite, processi di prova, intermediario UDP, schermate |

## Simulazione
- Un passo dura 1/60 s. `PlayerSim` non conserva nulla tra un passo e l'altro: tutto sta in `PlayerState`. Si può quindi rieseguire più volte nello stesso fotogramma.
- Le collisioni usano `PhysicsServer3D.body_test_motion` (Jolt) in uno spazio fisico proprio con sola geometria statica. I giocatori non si urtano.
- Velocità e quota si integrano in modo esatto, quindi altezze e tempi coincidono con le formule dei requisiti.
- Scivolata: una pressione in volo si prenota in `PlayerState` (`slide_held` finché il tasto resta premuto, `slide_buffer` per un tocco) e si consuma al primo passo a terra. `sprint_flight` ricorda se il volo è partito in sprint, `land_grace` tiene aperta la finestra dopo l'atterraggio.
- **Manovre** (`ClimbSim`): `find()` cerca il bordo davanti e restituisce un `Plan` o null, `begin()` lo copia in `PlayerState`, `next()` dice dove devono stare i piedi alla fine del passo; a muovere il corpo, con gli urti, è `PlayerSim._climb_step()`. Il percorso è una retta fino allo spigolo, una curva che lo aggira e un tratto in piano; si ricalcola a ogni passo da dove si è, a velocità costante.
  - `climb` dice quale manovra è in corso (`VAULT` scavalcare, `UP` arrampicarsi); `mode` intanto resta `AIR`. `climb_lock` vale finché il salto resta premuto: una pressione, una manovra. `impact` ricorda per 0,2 s la velocità persa nell'ultimo urto: è quella che conta come velocità d'ingresso.
  - Da terra si cerca solo nel passo in cui si salta, prima del salto. In volo a ogni passo con il salto tenuto, dopo il salto dal muro; chi si allontana dalla parete non si aggrappa. Se lo stesso passo porterebbe su un muro, vince la corsa.
  - In volo il primo controllo è un raggio sopra la portata: davanti a una parete alta basta quello.
  - Presa di 0,75 m e caduta massima di 6 m/s tengono insuperabile il vuoto da 28 m: cambiandole va rilanciata `manovre:vuoto`.
- Sprint del pad: L3 lo accende e basta; `PlayerInput` lo spegne quando la direzione non è più in avanti, controllandola a ogni evento e non solo a ogni passo. La simulazione vede sempre un comando tenuto, come Shift.
- L'oscillazione in sprint sta solo in `GameView`, sommata alla telecamera dopo tutto il resto.
- Jetpack: l'accensione scala subito il 10% e copre i primi 0,1 s di spinta; il pieno dura 1,0 s in tutto.

## Rete
- **Client verso server**: solo comandi di 10 byte (pulsanti e arma richiesta, movimento, sguardo, istante mostrato) con numero di sequenza. Ogni pacchetto ripete gli ultimi 8: per perderne uno devono sparire 8 pacchetti di fila.
- **Server**: esegue un comando per passo, con una coda di 2 contro le variazioni di latenza. Chi invia di più non va più veloce. Per ogni giocatore conta di quanti passi il suo tempo è indietro dal primo comando eseguito: fino a 15 (250 ms) si recuperano; oltre, il server esegue i passi mancanti con comandi rilasciati e scarta i comandi che arrivano dopo per quei passi. Un tasto rimasto premuto non vale come nuova pressione quando i comandi riprendono.
- **Recupero dopo uno scatto**: il server comunica a ogni giocatore di quanti passi è indietro. Se il ritardo dura mezzo secondo il client esegue e invia un passo in più ogni 10, senza superare quel ritardo, finché si azzera; la telecamera distribuisce lo spostamento in più sui fotogrammi seguenti. Un client truccato non ci guadagna: il server esegue comunque al massimo i passi di cui il giocatore è indietro.
- **Server verso client**: 30 volte al secondo lo stato completo del proprio giocatore, vita e protezione, una vista ridotta degli altri, fase, tempo e classifica (326 byte con 8 partecipanti). Gli eventi viaggiano a parte, affidabili.
- **Riconciliazione**: il client confronta lo stato ricevuto con quello previsto per lo stesso comando. Se differiscono riparte da quello del server e riesegue i comandi in sospeso.
- **Remoti**: interpolati 100 ms nel passato. Le manovre stanno nei 19 byte di prima: il quarto valore del lato del muro vuol dire "manovra", e i 2 bit dello stato dicono quale.
- **Difese**: lunghezza e contenuto di ogni messaggio verificati, solo interi nei comandi, nessun oggetto deserializzato, espulsione dopo 2 s di abuso.
- "Gioca da solo" usa lo stesso server con un trasporto in memoria: nessuna porta aperta.

`Protocol.VERSION` va aumentata a ogni modifica dei messaggi, di `PlayerState` o delle regole di movimento e di sparo.

## Armi
- `WeaponDef.ROWS` è l'elenco delle armi: una riga in più basta (massimo 8). `GameConfig.weapons` è la tabella in uso; il server la manda all'ingresso, con nome, `model` e `sound`, e il client la accetta solo se ogni valore sta nei limiti di `WeaponDef.FIELDS`. Chi disegna usa modello e suoni predefiniti se la chiave è vuota o sconosciuta.
- `PlayerSim.step()` chiama `WeaponSim.begin()` (tempi, cambio, sprint sospeso), muove il giocatore, poi `WeaponSim.finish()` fa partire il colpo dal punto raggiunto. Dopo il passo `sim.shot` contiene il colpo, o null, e `sim.dry` lo scatto a vuoto.
- Lo stato dell'arma è in `PlayerState`: `weapon`, `ammo(cfg)`, `reload` e `draw` (passi mancanti), `aim`, `recoil` (gradi: x verso sinistra, y in alto). `used` conta i colpi già sparati, così zero vuol dire caricatori pieni; `cool` ha un'attesa per arma, quindi cambiare arma e tornare non salta la cadenza.
- `WeaponSim.spread(stato, cfg)` dà l'apertura reale in gradi (mirino), `WeaponSim.aim_amount()` la mira da 0 a 1 (zoom). La visuale deve sommare `recoil` allo sguardo solo nel disegno: `yaw + recoil.x`, `pitch + recoil.y`, limitato a ±89°. Nei comandi va lo sguardo senza rinculo.
- `Shot.direction(pallino)` è ripetibile: dipende da giocatore, arma, numero del colpo e pallino.
- `HitZones.head(basso, cfg)` e `chest()` danno i centri delle zone dai piedi, `hit()` l'incrocio con un raggio; `RemoteView.low()` dice se il corpo è basso.
- Durante una manovra (`WeaponSim.hands_busy`) non si spara e non si mira, ma ricarica, cambio, cadenza e rinculo proseguono. La pressione dello sparo resta prenotata e il colpo parte al primo passo dopo la fine.
- Dall'uscita dallo sprint prima si alza l'arma e poi avanza la mira. L'arma si sceglie con `PlayerCmd.weapon` = indice + 1 per un passo; 0 = nessuna richiesta.

## Partita
- Partecipanti = umani + bot, tutti in `GameServer.players`. Umani dagli identificativi bassi, bot da quelli alti; il numero nel nome si conta a parte ("Giocatore 1", "Bot 1").
- Ordine di un passo del server: tempi di vita e ricomparse, messaggi, posti dei bot, decisioni di tutti i bot, movimento e spari, colpi e danni tutti insieme, fase della partita, invio.
- Fasi (`Protocol.Phase`): `TRAINING` con un solo partecipante, `PLAYING`, `OVER` (classifica). L'arrivo del secondo partecipante apre una partita nuova: punteggi a zero e tutti ricompaiono.
- In `PlayerState` ci sono solo `dead` e `frozen`: la simulazione ignora i comandi. Vita, protezione e attesa di ricomparsa stanno in `Protocol.Vitals`, fuori dallo stato predetto: un danno non fa rieseguire i comandi in sospeso.

## Compensazione
- `PlayerCmd.shown` è l'istante del server mostrato, in ottavi di passo su 16 bit. Lo riempie `GameClient` da `client.shown`, scritto da `GameView` a ogni fotogramma con l'istante usato per le sagome; senza disegno vale `render_tick()`.
- `Combat` conserva le pose degli ultimi 300 ms agli stessi passi degli aggiornamenti e le interpola come il client. L'istante si limita: mai futuro, mai più vecchio di `REWIND_MAX`, mai prima di uno già dichiarato. Chi ora è morto o protetto, o è ricomparso dopo quell'istante, non si colpisce. I bot sparano sulle posizioni attuali.

## Bot
- `GameServer.new(trasporti, bot, difficoltà, seme)`, `Session.solo(bot, difficoltà, seme)`, `Session.hosting(porta, bot, difficoltà, seme)`. Nelle sessioni il seme 0 ne sceglie uno a caso.
- A ogni passo il server chiama `BotBrain.think(vista) -> PlayerCmd` per tutti i bot, prima di muovere qualcuno, ed esegue il comando con la stessa simulazione. Niente `GameClient`, rete o predizione.
- `BotBrain.create(difficoltà, seme)` è il punto in cui nascono i cervelli; le prove possono sostituirlo con `server.brain_factory`. Il caso si prende solo da `rng`.
- **Confine della lealtà**: il cervello riceve solo la `BotView`. Pubblici: passo, stato proprio, vita propria, valori di gioco, geometria. `_server`, `_on_shot()`, `_on_damage()` e `_on_respawn()` sono riservati alla vista, che deve trasformarli in ciò che si vede o si sente davvero.
- **Percezione** (`BotView`): `contacts` contiene i nemici in vista o ricordati, fermi all'ultima posizione vista; `noise` lo sparo sentito, con errore; `hurt_from` la direzione dell'ultimo danno. Ogni nemico si cerca un passo su tre, a turno, con al massimo due raggi: il costo si distribuisce e una vista può arrivare 2 passi dopo, mai prima. Chi resta nascosto oltre mezzo secondo va riconosciuto da capo, con tutta la reazione.
- **Decisione** (`BotBrain`): combatte chi ha notato, altrimenti va dove ha perso un nemico o sentito uno sparo, altrimenti gira l'arena. Il giro preferisce i passaggi speciali non ancora fatti e riprende dopo scontri e morti; se uno è vicino lo si usa anche sotto tiro.
- **Spostamenti** (`BotNav`): strada più breve su `ArenaRoutes`, con costi un po' casuali, poi una piccola manovra per tipo di tratto (salto, jetpack, scivolata, muro, ostacolo). Chi sale con il jetpack e si aggrappa al bordo finisce il tratto a piedi. Un passaggio fallito pesa di più per 30 s. `stuck()` gira a ogni passo, anche in combattimento: chi resta in poco più di un metro per 1-2 s scatta verso la direzione più libera.
- **Combattimento** (`BotFight`): convenienza di ogni arma da `WeaponDef` (danno, cadenza, cono, distanza comoda), quindi una quarta arma funziona da sola; movimento laterale, salti, spinte e scivolate a intervalli irregolari; raffiche con pause. Lo sparo si preme solo quando l'arma può sparare: una pressione prenotata potrebbe partire a nemico già sparito.
- **Mira** (`BotAim`): rotazione con velocità e accelerazione limitate, bersaglio seguito con ritardo, errore che vaga lentamente. Il mirino può essere fuori senza che il bot lo sappia: spara quando crede di essere a segno.
- **Bravura** (`BotSkill.ROWS`): una riga per difficoltà. `error` è tarato sulle percentuali di R27; va ritoccato se cambiano dispersione, rinculo o movimento, e lo dice la suite `bot`. Coraggio e gusti sulle armi variano da bot a bot.
- Numero e difficoltà si scelgono in `Menu` (`_bot_choices`), restano in `Settings` e arrivano a `App.play_solo()` e `host_game()`; senza argomenti quelle due funzioni non aggiungono bot.
- `tests/support/duel.gd` mette in campo partecipanti comandati dalla prova con questo stesso aggancio.

## Eventi per il client
Ogni segnale di `GameClient` esce una volta sola.

| Segnale | Quando |
|---|---|
| `fired(Shot)` | proprio colpo, nello stesso passo; mai ripetuto dalle riconciliazioni. I colpi partiti sul server appena ricomparsi, prima che il client lo sapesse, escono subito dopo `respawned` |
| `dry_fired` | sparo premuto mentre si ricarica |
| `remote_fired(Shot)` | colpo altrui, quando la sagoma mostrata arriva a quell'istante; `hits` dice quali pallini hanno ferito |
| `hit_confirmed(Protocol.Hit)` | proprio colpo a segno: vittima, danno, testa, mortale |
| `damaged(Protocol.Damage)` | danno subito, con la posizione di chi ha sparato |
| `killed(Protocol.Kill)` | ogni uccisione, a tutti; `killer` 0 = caduta |
| `match_changed(Protocol.MatchChange)` | cambio di fase, con i vincitori a fine partita |
| `respawned` | propria ricomparsa |

- Da leggere a ogni fotogramma: `state`, `vitals` (`hp`, `protection`, `respawn_in`), `phase`, `time_left` (passi), `scores` (già in ordine di classifica), `display_name(id)`.
- `trace(colpo)` dà per ogni pallino il punto d'arrivo e se è parete, giocatore o nulla: serve a traccianti e impatti.
- `RemoteView` porta anche `weapon`, `dead`, `protected`, `aiming`, `reloading`, `switching`. Una ricomparsa altrui si riconosce da `teleports` che cambia.
- Sul server gli eventi si accumulano e partono con l'aggiornamento, in un solo messaggio affidabile per client.

## Comandi, mira e HUD
- `PlayerInput` traduce ogni dispositivo in azioni con lo stesso percorso: pressioni e rilasci tra due passi non si perdono. Sparo, mira, ricarica e classifica (`GAME_ONLY`) contano solo se premuti con `enabled` vero: chi chiude un menu non spara. Le richieste relative (rotella, Triangolo) partono dall'ultima arma chiesta.
- Levetta destra, in ordine: zona morta, curva (`Settings.response()`), sensibilità, zoom, mira assistita. `raw_stick()` dà la posizione letta (riquadro del menu), `stick()` quella già senza zona morta (tutto il resto).
- `AimAssist` lavora a ogni fotogramma sulle posizioni mostrate e restituisce un fattore per la levetta (`slow`) e una rotazione da sommare allo sguardo (`extra`); `PlayerInput` li applica prima di creare il comando. Simulazione e rete non lo conoscono. Divide il fotogramma in parti di 1/240 s, altrimenti a 30 al secondo una levetta veloce salterebbe la zona. Senza bersagli `slow` vale esattamente 1 ed `extra` zero.
- Rallentamento e inseguimento sono tarati insieme: la loro somma vicina a 1 fa sì che chi segue un bersaglio con la levetta non resti indietro. Dopo aver toccato i valori `ASSIST_*` va rilanciata `mira:efficacia`, che usa `tests/support/pad_player.gd`, un giocatore simulato con ritardo ed errori che non sa quale livello è attivo.
- La mira assistita richiede che il pad sia l'ultimo dispositivo usato. Il mouse conta solo oltre 12 pixel netti in 0,15 s (`_note_mouse()`): molti programmi per il pad e i touchpad mandano piccoli movimenti continui.
- La schermata "Controller" (`Menu.show_controller()`) scarta gli eventi delle levette su ogni voce; `StickView` disegna il riquadro. Le voci nuove hanno chiavi nuove nel file: quelle vecchie si leggono solo se mancano.
- `Hud` legge la partita e disegna i pannelli; `HudAim` (dietro) mirino, reticolo, colpi a segno e archi dei danni; `Scoreboard` (davanti) la classifica. L'apertura del mirino usa il campo visivo della telecamera attiva, quindi segue lo zoom di `GameView`. Il reticolo vale per ogni arma con zoom da 2 in su, il mirino a cerchio per quelle con più pallini.
- La pausa in solitaria (`App.solo_paused()`) non chiama più `Session.tick()` e disattiva `GameView`: effetti e suoni figli di quel nodo si fermano con lui.
- Il volume è quello del bus Master (`Settings.apply_volume()`): chi crea suoni non deve applicarlo una seconda volta.

## Grafica e suoni
Solo disegno: `GameView` scrive nel client soltanto `client.shown`.

- `GameView` tiene telecamera (zoom, rinculo, visuale da morti), sagome, `ViewWeapon`, `Effects` e `GameAudio`, e collega gli eventi del client.
- `WeaponModels` costruisce i modelli con `MeshKit`, uno dopo l'altro, all'ingresso in partita. Lo stesso modello serve in prima persona e in mano alle sagome. `Model` porta i punti d'uso: volata, linea di mira, appoggio della mano.
- **Fucile d'assalto**: `WeaponModels` lo legge da `client/modelli/fucile_assalto.glb`, che contiene corpo, caricatore, otturatore, versione leggera e punti d'uso. Se manca un pezzo o una texture avvisa nel registro e usa quello costruito dal codice. `WeaponModels.old_rifle` sceglie il vecchio; dopo averlo cambiato `GameView.refresh_models()` sostituisce le maglie, senza toccare stato e animazioni. Lo fa `App.choose_rifle()`.
- Il materiale del fucile è un `ORMMaterial3D` senza filtro anisotropico: con quel filtro il disegno software rallentava di oltre il 50%, senza resta sotto la soglia del 15% (R50, `tests/misura_fucile.gd`).
- `Settings.apply_fps_limit()` accende o spegne la sincronia verticale.
- `ViewWeapon` disegna arma e braccia con profondità ridotta e campo visivo proprio, così non attraversano le pareti. In mira allinea `sight` al centro. Del cannocchiale disegna solo il bordo nero: il reticolo spetta all'HUD.
- Durante una manovra `ViewWeapon` abbassa l'arma e porta la mano sinistra sul bordo vero (`ClimbSim.ledge()`); le sagome hanno due pose, con il bordo trovato da `GameView`. La telecamera non aggiunge nulla: rallenta soltanto il rialzarsi, perché il corpo sale già.
- `RemoteAvatar` piega le ossa di `BodyModel` partendo dal centro di `HitZones.head()`: la testa disegnata segue sempre la zona colpita.
- `Effects` usa posti fissi (32 segni, 48 traccianti, 12 lampi): il nuovo prende il posto del più vecchio.
- `SoundSynth` calcola tutti i suoni all'avvio, uno dopo l'altro in un solo thread: in GDScript 4.8 la stessa funzione, se ha operandi non tipizzati, non può essere eseguita per la prima volta da più thread insieme. Uscendo dalla partita il calcolo si interrompe e riprende alla successiva. `GameAudio` ha 24 voci, 9 riservate ai propri suoni; escono dal bus "Effetti", limitato a -1 dB, verso Master. Se la simulazione è ferma da oltre 0,25 s i suoni si sospendono.
- Il suono di una manovra parte una volta sola: se una correzione la interrompe e la riprende verso lo stesso arrivo non si ripete.
- Schermate: `tests/shots_armi.gd` (gruppo `manovre` per le due manovre, `fucile` e `prima assalto` per il fucile d'assalto).

## Come estendere
- **Mappe**: un altro elenco di pezzi come `ArenaData.pieces()`, più punti e passaggi in `ArenaRoutes`: i tratti a piedi tra punti alla stessa quota si ricavano dalla geometria, i passaggi speciali si elencano. `bot:passaggi` prova che ognuno riesca.
- **Modelli d'arma**: una funzione in `WeaponModels.BUILDERS` con la chiave di `model`. Da file, come il fucile d'assalto: `art/disegno_assalto.py` descrive i pezzi in tre versioni ("alto" da cuocere, "gioco", "leggero"), `art/tinte.py` i materiali, `art/fucile_assalto.py` cuoce ed esporta. Le misure sono in millimetri con gli assi del gioco: canna verso -Z, Y in alto, origine in cima all'impugnatura. Le impostazioni di importazione contano: la mappa delle normali va segnata come tale e le texture compresse per la scheda video; lo controlla la suite `fucile`. **Suoni**: una voce in `SoundSynth`, volume e precedenza in `GameAudio`.

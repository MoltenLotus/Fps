# Progetto FPS

Sparatutto in prima persona con jetpack e corsa sui muri: tutti contro tutti in un'arena di prova, da soli contro i bot o in rete, fino a 8 partecipanti. Nome provvisorio. Requisiti in `docs/requisiti-parte-1.md`, `docs/requisiti-parte-2.md`, `docs/requisiti-parte-3.md` e `docs/requisiti-parte-4.md`, struttura del codice in `docs/architettura.md`.

## Avviare
- **Windows**: apri `build/windows/ProgettoFPS.exe` (si crea con `./build_windows.sh`). Il file non è firmato, quindi Windows può mostrare un avviso al primo avvio.
- **Dall'editor**: apri la cartella con Godot 4.8 e premi F5.

## Comandi
| Azione | Tastiera e mouse | Pad |
|---|---|---|
| Muoversi, guardare | W A S D, mouse | levetta sinistra, levetta destra |
| Sprint | Shift sinistro (tenere) | L3 (basta un tocco; ripremendo resta attivo) |
| Salto; vicino a un ostacolo: scavalca o arrampica; in aria, ripremuto e tenuto: jetpack; sul muro: salto dal muro | Spazio | A / Croce |
| Abbassarsi (senza sprint) | Ctrl sinistro (tenere) | B / Cerchio (tenere) |
| Scivolare (in sprint, o in aria dopo uno sprint) | Ctrl sinistro (basta un tocco) | B / Cerchio (basta un tocco) |
| Sparare | tasto sinistro | RT / R2 |
| Mirare (tenere) | tasto destro | LT / L2 |
| Ricaricare | R | X / Quadrato |
| Cambiare arma | 1, 2, 3 o rotella | Y / Triangolo (arma successiva) |
| Classifica (tenere) | Tab | View / Create o touchpad |
| Pausa | Esc | Menu / Options |

La versione del gioco è in basso nel menu principale; sta scritta solo in `project.godot` e va aumentata a ogni consegna.

In alto a destra compaiono i fotogrammi al secondo (FPS), al massimo quelli del monitor; si spengono da **Impostazioni**, voce "Mostra FPS". Con "Limite FPS: nessuno" il gioco disegna quanti fotogrammi riesce: serve per misurare, l'immagine può spezzarsi.

Il **fucile d'assalto** ha un modello nuovo. Da **Impostazioni**, anche in pausa, si passa dal nuovo al vecchio e viceversa: cambia subito, solo sul proprio schermo. Per confrontare il costo: limite FPS "nessuno", fermi nello stesso punto, 10 secondi per fucile, a riposo e in mira.

La scivolata richiede lo sprint: attivalo, poi premi Cerchio. Premendolo durante un salto partito in sprint, si scivola all'atterraggio. Alla fine lo sprint riprende da solo; con il pad dura finché si avanza: finisce lasciando la levetta o tenendola tutta di lato per più di un quarto di secondo, oppure subito andando indietro, e per ripartire si ripreme L3. L3 vale anche se premuto un attimo prima di spingere la levetta in avanti.

In sprint la visuale oscilla appena, per distinguere la corsa veloce dal passo normale: si spegne da **Impostazioni**, voce "Oscillazione in corsa".

Per superare un ostacolo spingi verso di esso e premi il salto: quelli bassi e sottili si **scavalcano** senza perdere velocità, sugli altri, fino a 1,9 m, ci si **arrampica**. Funziona anche in volo, tenendo il salto, se il bordo è appena sopra i piedi. Per meno di mezzo secondo non si spara e non si mira; una pressione dello sparo fatta nel frattempo parte appena finito. Una pressione vale una manovra: per la successiva si rilascia e si ripreme. Lontano dagli ostacoli, o senza spingere, il salto resta quello di sempre.

La corsa sui muri parte da sola: salta accanto a una parete tenendo premuto avanti. Le pareti pensate per correrci sono verde acqua.

In mira la sensibilità si divide per l'ingrandimento. Da **Impostazioni** si regola anche il **volume** (0 = muto).

## Controller
**Impostazioni**, voce **Controller**, dal menu o dalla pausa. Le modifiche valgono subito.

| Voce | A che serve |
|---|---|
| Mira assistita | Spenta, Leggera o Normale (predefinita) |
| Sensibilità orizzontale e verticale | velocità della visuale; quella verticale è già ridotta al 70% |
| Sensibilità in mira | si aggiunge alla riduzione dovuta all'ingrandimento |
| Curva di risposta | Standard: fine al centro. Lineare: diretta. Dinamica: pronta all'inizio, fine a metà corsa |
| Zona morta sinistra e destra | quanto la levetta può muoversi senza effetto |

Accanto si vedono le due levette dal vivo: se una, lasciata, risulta "si muove", ha deriva e va alzata la sua zona morta. In questa schermata ci si sposta con la croce direzionale, così provare le levette non cambia nulla.

La **mira assistita** agisce solo vicino a un nemico in vista: la levetta destra rallenta, la visuale segue in parte il suo spostamento e, nel livello Normale, premendo L2 si avvicina un poco al busto. Non spara, non agisce attraverso i muri e a fondo corsa vince sempre la levetta. Si spegne con un tasto della tastiera o un movimento deciso del mouse e torna dopo mezzo secondo usando il pad.

## La partita
**Gioca da solo** e **Ospita** chiedono quanti bot (da 0 a 7) e la difficoltà; la scelta resta salvata. Vince chi arriva a 20 uccisioni, o chi ne ha di più dopo 10 minuti; a parità contano le morti. Poi 10 secondi di classifica e si ricomincia. Senza avversari è un allenamento, senza tempo.

Si hanno sempre tutte le armi, con caricatori infiniti. La vita si rigenera dopo 4 secondi senza danni. Da morti si ricompare dopo 3 secondi, protetti per 1,5 secondi o fino al primo sparo. La pausa ferma la partita solo in solitaria: in rete si continua a poter essere colpiti.

L'apertura del mirino è la dispersione reale dei colpi. I segni di colpo cambiano forma: quattro tratti per il corpo, tratti lunghi con un rombo per la testa, una X piena tra squadrette per l'uccisione. Gli archi attorno al mirino indicano da dove arrivano i danni.

## Giocare in rete
1. Chi ospita sceglie **Ospita**, comunica uno degli indirizzi mostrati, sceglie i bot e preme **Avvia partita**. Se Windows chiede il permesso per la rete, va accettato.
2. Gli altri scelgono **Entra**, scrivono l'indirizzo e confermano.

Da case diverse può servire aprire la porta **UDP 24567** sul router di chi ospita e dare agli altri l'indirizzo pubblico; con alcuni operatori non basta. Se chi ospita esce, la partita finisce. Tutti devono avere la stessa versione, scritta in fondo al menu principale: dalla 6, con le manovre sugli ostacoli, quelle precedenti non si collegano più.

Limiti noti:
- Si usano solo indirizzi IPv4.
- Se il gioco di chi ospita resta bloccato per più di 4,5 s, gli altri tornano al menu con "Connessione persa". Su Windows potrebbe succedere trascinando a lungo la finestra dell'host: non è stato ancora provato su un PC reale. Il limite non si può alzare molto, perché un host caduto va riconosciuto entro 5 s.
- Dopo uno scatto il gioco recupera da solo il tempo perso, un passo ogni 10. Se un PC non regge a lungo 60 passi al secondo il recupero non basta: oltre 250 ms di ritardo il server prosegue da solo con i comandi rilasciati.

## Prove
```
./build_windows.sh        # prima: una prova controlla il pacchetto
./run_tests.sh            # tutte: circa 9 minuti
./run_tests.sh rapida     # senza le due prove di rete lunghe: circa 3 minuti
./run_tests.sh movimento  # una o più suite; "movimento:r5" filtra per nome
```
Codice di uscita: 0 se tutto passa, 1 se qualcosa fallisce, 3 se qualche prova non si è potuta eseguire (compare come `SALTATA` e l'esito è `INCOMPLETO`). Suite: `movimento`, `scivolata` (dal tasto alla rete), `arena`, `manovre` (scavalcare e arrampicarsi), `manovre_rete` (le stesse in rete, nel disegno e nei suoni), `comandi`, `mira` (mira assistita, con la prova di efficacia), `hud`, `interfaccia`, `rete` (tempo simulato), `processi` (processi separati), `fucile` (il modello nuovo del fucile d'assalto), `prestazioni`, `qualita` (R15, 5 minuti reali), `resistenza` (200 ms e 5%, 1 minuto). La prova del pacchetto estrae i dati dall'eseguibile e li fa girare con il motore Linux di distribuzione (`linux_release.x86_64`, nei modelli di esportazione di Godot); se manca, o se l'eseguibile è assente o più vecchio dei sorgenti, risulta non eseguita. Servono Linux, `xvfb-run` (il contatore FPS si prova in una finestra vera) e Godot 4.8, indicato con la variabile `GODOT` se non è nel PATH.

Schermate per il controllo visivo:
```
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 -s tests/shots.gd -- /tmp/shots      # aggiungere "hud" per il solo HUD, "menu" per i soli menu
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 -s tests/shots_armi.gd -- /tmp/armi fucile prima assalto   # il fucile d'assalto; altre parole in cima al file
```

Costo del fucile nuovo rispetto al vecchio, a macchina scarica (circa un minuto e mezzo; conta solo il confronto, non i millisecondi):
```
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --audio-driver Dummy -s tests/misura_fucile.gd
```

Il numero di versione sta solo in `project.godot` (`config/version`): il menu lo legge da lì.

## Rifare il modello del fucile
Modello e texture sono già in `client/modelli/`: Blender serve solo per cambiarli. Con Python e il modulo `bpy` (Blender 5.3):
```
python art/fucile_assalto.py /tmp/lavoro                  # modello e texture a 2048, circa 15 minuti senza scheda grafica
python art/fucile_assalto.py /tmp/lavoro --solo-colori    # solo i colori di art/tinte.py, pochi secondi
```
I dati intermedi restano nella cartella indicata, che va tenuta fuori dal progetto.

## Regolare le sensazioni di gioco
Tutti i valori (velocità, salto, jetpack, muri, rete, sensibilità) stanno in `config/game_config.gd`. In rete valgono quelli di chi ospita. Dopo una modifica vanno rilanciate le prove: alcune verificano proprio quei numeri.

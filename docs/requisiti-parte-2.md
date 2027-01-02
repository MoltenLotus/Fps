# Requisiti, parte 2: armi, vita e bot
## 1. Scopo
La parte 1 ha dato il movimento in un'arena condivisa. La parte 2 la trasforma in una **partita vera**: tre armi, danni, morte e ricomparsa, punteggio e avversari controllati dal computer, da soli o in rete.
È finita quando si gioca una partita completa da soli contro i bot e tra due PC Windows con i bot, tutti i test (vecchi e nuovi) passano e il committente approva la sensazione delle armi.

Decisioni già prese: tre armi nella prima versione; budget zero; nomi, modelli e suoni originali; aspetto adulto, né infantile né a cubetti.

**Convenzioni**: quelle della parte 1 ([REG], tolleranze, "latenza" andata e ritorno). Inoltre:
- 1 passo = 1/60 s. Le durate si arrotondano al passo più vicino.
- "Tempo per uccidere" = dal primo colpo a quello mortale, tutti a segno, su un bersaglio con vita piena.
- "In volo" = in aria, col jetpack, sul muro o in scivolata. "In movimento" = a terra, oltre 1 m/s, non in scivolata.

**Cosa cambia della parte 1.** Tutto il resto resta valido. Scatto e scivolata sono in revisione altrove: qui valgono le loro regole più recenti e nessun numero dipende dalla durata della scivolata o da come si accende lo scatto.

| Parte 1 | Modifica |
|---|---|
| R2 | anche sparare e mirare sospendono lo sprint a terra (R20); in mira a terra si va a 3,5 m/s |
| R8 | la scelta del punto di partenza segue R23; chi cade sotto -10 m conta una morte, ma ricompare sempre entro 1 s |
| R9 | nuovi comandi, zone morte regolabili e curva della levetta destra (R29) |
| R10 | "Gioca da solo" e "Ospita" chiedono i bot (R26); nuove impostazioni e schermata "Controller" (R33); le sensibilità del pad passano lì; versione visibile nel menu principale; la pausa in solitaria ferma tutto |
| R11 | HUD esteso (R31); il punto centrale diventa un mirino |
| R13 | la versione di rete sale di uno rispetto a quella in uso al momento dell'unione; un bot non occupa mai il posto di un umano |
| R14 | il client invia anche arma richiesta e istante mostrato (R24); la sagoma mostra l'arma e segue i volumi di R21 |
| R15 | i limiti valgono anche sparando; lo spostamento dovuto a una ricomparsa non è una correzione |
| R16 | gli stessi limiti, ora con armi e 7 bot (R34) |
| R17 | i comandi registrati cambiano formato: le registrazioni della parte 1 si convertono o si rigenerano |
| 7, Fuori ambito | armi, danni, vita, bot, punteggi e suoni essenziali entrano; il resto è al punto 9 |

## 2. Armi
**R18. Tre armi come dati**: ognuno le ha tutte e tre, con munizioni di riserva infinite. Si comincia con il fucile d'assalto; dopo una morte si conserva l'ultima arma usata, con tutti i caricatori pieni.

| Valore [REG] | Fucile d'assalto | Fucile a pompa | Fucile di precisione |
|---|---|---|---|
| Uso | medio raggio, automatico | vicino, un colpo per pressione | lontano, un colpo per pressione |
| Danno al corpo | 20 | 8 pallini da 15 | 80 |
| Danno alla testa | ×1,5 | ×1 | ×2 |
| Calo con la distanza (lineare) | da 20 a 15 tra 20 e 45 m | da 15 a 5 per pallino tra 6 e 16 m | nessuno |
| Cadenza | 1 colpo ogni 0,10 s (6 passi) | ogni 0,80 s (48 passi) | ogni 1,20 s (72 passi) |
| Caricatore | 30 | 6 | 5 |
| Ricarica completa | 2,0 s | 2,4 s | 2,6 s |
| Dispersione da fermo / in movimento / in volo | 1,0° / 1,6° / 2,2° | 3,0° / 3,0° / 3,5° | 3,0° / 4,0° / 5,0° |
| Dispersione in mira, a terra / in volo | 0,2° / 0,6° | 2,5° / 3,0° | 0° / 0,4° |
| Rinculo per colpo, verso l'alto | 0,35° (più al massimo 0,15° di lato) | 3,0° | 4,0° |
| Ritorno del rinculo | 12°/s | 10°/s | 8°/s |
| Tempo di mira | 0,20 s | 0,20 s | 0,35 s |
| Zoom | 1,3× | 1,1× | 4× |
| Alzare l'arma uscendo dallo sprint | 0,15 s | 0,15 s | 0,25 s |
| Tempo per impugnarla | 0,40 s | 0,40 s | 0,50 s |

- La dispersione è il semiangolo del cono; per il fucile a pompa è il cono dei pallini. Portata massima 100 m. Colpi istantanei, senza caduta; geometria e confini li fermano, i giocatori no: un colpo ferisce solo il primo giocatore che incontra.
- Il danno, dopo calo e testa, si arrotonda all'intero più vicino (la metà verso l'alto).
- Lo zoom divide la tangente di metà campo visivo: il fucile di precisione passa da 100° a circa 33° in orizzontale.
- **Quarta arma**: basta una nuova riga di dati, con modello e suoni indicati nella riga (se mancano, si usano quelli predefiniti). Un test ne aggiunge una senza toccare altro codice e verifica simulazione, rete, HUD, cambio arma e bot. Limite del formato: 8 armi.
- I valori delle armi del server si impongono ai client all'ingresso; valori assurdi si rifiutano con un messaggio.

**R19. Tempi per uccidere attesi** (vita 100, senza rigenerazione)

| Arma | Al corpo | Alla testa |
|---|---|---|
| Fucile d'assalto, fino a 20 m | 5 colpi, 0,40 s | 4 colpi, 0,30 s |
| Fucile d'assalto, da 45 m | 7 colpi, 0,60 s | 5 colpi, 0,40 s |
| Fucile a pompa, fino a 6 m, a terra | 1 colpo (bastano 7 pallini su 8) | uguale |
| Fucile a pompa, a 10 m | almeno 2 colpi, 0,80 s | uguale |
| Fucile di precisione, a ogni distanza | 2 colpi, 1,20 s | 1 colpo, immediato |

Il risultato "1 colpo" del fucile a pompa vale mirando al centro del busto (1,0 m dai piedi) di un bersaglio in piedi; in volo fino a 5 m.

**R20. Sparare muovendosi**
- Si spara e si mira in ogni stato: a terra, abbassati, in aria, col jetpack, in scivolata e sul muro. In volo né lo sparo né la mira cambiano traiettoria, velocità, durata o carburante.
- **In sprint a terra** sparo e mira hanno la precedenza: si torna alla corsa normale, l'arma si alza (tabella) e poi parte il colpo. Un tocco breve non va perso: il colpo parte comunque.
- Il comando di scatto resta acceso. Rilasciati sparo e mira, dopo 0,2 s [REG] lo sprint riprende da solo se si avanza ancora.
- Il ritardo di alzata vale solo uscendo dallo sprint a terra. In salto, scivolata e sul muro si spara subito, e un tasto già tenuto all'atterraggio non lo fa ripartire. Ricaricare non toglie lo sprint.
- In mira a terra: 3,5 m/s [REG], o la velocità da abbassato se minore. La dispersione di mira vale solo a mira completata; prima vale quella normale.

**R21. Regole di sparo**
- In ogni passo prima si muove il giocatore, poi si calcola il colpo, dagli occhi e lungo lo sguardo più rinculo e dispersione. Lo sguardo finale resta entro ±89°.
- Una pressione fino a 0,1 s prima che l'arma sia pronta vale appena lo è [REG]. Tenere premuto ripete solo con l'arma automatica.
- **Dispersione ripetibile**: la direzione di ogni colpo e pallino dipende solo da giocatore, arma, numero progressivo del colpo e numero del pallino. Client e server ottengono la stessa entro 0,01°. Su 10.000 colpi nessuno esce dal cono, e la media dista dal centro meno del 5% del semiangolo.
- **Rinculo**: fa parte della simulazione, come il carburante. Si accumula fino a 3,5° (4,0° per il fucile di precisione), inizia a tornare 0,12 s dopo l'ultimo colpo e si vede nella telecamera [REG].
- **Ricarica**: con il tasto, se il caricatore non è pieno, o da sola quando è vuoto. Le munizioni arrivano tutte alla fine. Cambio arma e morte la annullano senza dare munizioni. Ricaricando si esce dalla mira (zoom, sensibilità e velocità comprese); se il tasto resta tenuto si rientra a ricarica finita.
- **Cambio arma**: disponibile sempre, tranne da morti; durante il cambio non si spara. Più richieste ravvicinate: vale l'ultima. Le munizioni di ogni arma si conservano.
- **Zone colpibili** [REG]: corpo = capsula di raggio 0,32 m dai piedi fino a 1,45 m; testa = sfera di raggio 0,17 m centrata a 1,62 m. Da abbassati o in scivolata: corpo fino a 0,66 m, testa centrata a 0,83 m. Se un colpo le attraversa entrambe vale la testa.
- **Si colpisce ciò che si vede**: in ogni posa il centro della testa disegnata dista al massimo 0,10 m da quello della zona colpibile. Le pose attuali vanno adattate: da corsa e da abbassati oggi non rispettano questo limite.

## 3. Vita e partita
**R22. Vita e danni**
- Vita 100. Dopo **4,0 s** senza subire danni si rigenera di 60 punti al secondo: da 1 a 100 in 1,65 s [REG]. Un nuovo danno ferma la rigenerazione.
- La vita resta tra 0 e 100, sempre intera. Nessun danno da caduta, a sé stessi o da urto.
- I danni dello stesso passo si applicano tutti insieme alla fine: due giocatori possono uccidersi a vicenda. L'uccisione va a chi ha tolto più vita in quel passo; a parità, all'identificativo più basso.

**R23. Morte e ricomparsa**
- A vita 0 si muore: niente comandi, danni o collisione con i colpi. La sagoma cade e svanisce in 1 s, senza sangue.
- Si ricompare da soli dopo **3,0 s** [REG], fermi, con vita, carburante e munizioni pieni.
- Alla ricomparsa lo sguardo si volge verso il centro dell'arena, come al primo ingresso.
- **Scelta del punto**: si scartano quelli con un nemico vivo entro 10 m [REG]; tra i rimasti si preferiscono quelli che nessun nemico vivo vede; tra questi vince il più lontano dal nemico più vicino. Se tutti sono entro 10 m, vince il più lontano. Vale anche per chi entra.
- **Protezione**: 1,5 s senza subire danni [REG]. Finisce al primo colpo sparato. È visibile agli altri e a chi la possiede.

**R24. Compensazione della latenza**: chi spara colpisce ciò che vede sul proprio schermo.
- Il client invia solo pulsanti, movimento, sguardo, arma richiesta e **istante del server mostrato** (precisione almeno 1/8 di passo). Mai colpi, bersagli, danni, vita o munizioni: se li dichiara, si ignorano.
- Il server riporta gli altri giocatori alla posizione e alla posa di quell'istante, al massimo **300 ms** prima [REG]. Un istante futuro, più vecchio o precedente a uno già dichiarato si riporta nei limiti.
- Con latenza fino a circa 130 ms si mira dritto sul bersaglio. Oltre, bisogna anticiparlo.
- Conseguenza accettata: si può essere colpiti fino a 300 ms dopo essersi riparati.
- Non si colpisce chi ora è morto o protetto, né la posizione che aveva prima di ricomparire. Muri e piattaforme sono fissi: nessun colpo li attraversa.
- **Verifica**: nelle condizioni di R15, mirando al centro del busto mostrato di bersagli in corsa a 7,5 m/s, almeno il **95%** dei colpi a segno sul client lo è anche sul server.
- Vale anche per chi ospita e in solitaria: anche lì gli altri sono mostrati con 100 ms di ritardo.

**R25. Predizione locale e regole di partita**
- Suono, lampo, rinculo, tracciante e munizioni rispondono entro 1 passo dal colpo. Il segnale di colpo a segno e le uccisioni compaiono solo con la conferma del server.
- A parità di comando elaborato, senza morti o ricomparse nel mezzo, munizioni, arma, ricarica e numero del colpo coincidono tra client e server in tutti i passi. Una correzione non fa risentire o rivedere colpi già mostrati.
- **Tutti contro tutti**: vince chi arriva a **20 uccisioni**; altrimenti si chiude dopo **10 minuti** [REG]. A parità, anche nello stesso passo: meno morti, poi pari merito.
- Alla fine 10 s di classifica, senza spari, movimento o altre uccisioni; poi nuova partita da sola: punteggi a zero e tutti ricompaiono [REG].
- Con un solo partecipante è allenamento: niente tempo né fine. Quando arriva il secondo (umano o bot) comincia una partita nuova; se si resta in uno si torna all'allenamento.
- Chi entra a partita iniziata parte da 0 uccisioni e 0 morti. Chi esce sparisce dalla classifica; le uccisioni degli altri restano.
- Nomi automatici, senza dati personali: "Giocatore N" e "Bot N"; per sé stessi "Tu".

## 4. Bot
**R26. Numero e difficoltà**
- Prima di "Gioca da solo" e di "Ospita" si scelgono bot da **0 a 7** e difficoltà facile, normale o difficile. Predefiniti: 3, normale [REG]; la scelta resta salvata. Tutto con il solo pad.
- Partecipanti totali al massimo 8: i bot presenti sono il minore tra il numero scelto e 8 meno gli umani. Se entra un umano a partita piena, esce subito il bot con meno uccisioni (a parità, l'identificativo più alto) e l'umano ne prende il posto. Quando un umano esce, il bot torna entro 5 s.
- "Partita piena" compare solo con 8 umani. Chi si collega non sceglie i bot: decide chi ospita.

**R27. Bot leali**
- Producono gli stessi comandi dei giocatori ed eseguono la stessa simulazione: stesse velocità, armi, dispersione, rinculo, carburante, vita e tempi. I loro colpi usano le posizioni attuali, senza compensazione.
- **Vedono** solo entro 110° davanti a sé e con linea libera dagli occhi alla testa o al busto. **Sentono** uno sparo entro 25 m, con un errore di posizione di almeno 3 m, e sanno da che direzione sono colpiti. Ricordano l'ultima posizione vista per 3 s [REG]. Non conoscono vita, munizioni o carburante altrui.
- **Prova di lealtà**: con gli stessi semi, spostare un nemico mai visto né sentito non cambia nemmeno un comando del bot.
- Mirano al busto; scelgono l'arma in base alla distanza e ricaricano al riparo o fuori dal combattimento.

| Difficoltà [REG] | Reazione dalla prima vista | Rotazione massima | Colpi a segno* |
|---|---|---|---|
| Facile | 0,60 s | 180°/s | 15% (±5 punti) |
| Normale | 0,35 s | 300°/s | 30% (±5 punti) |
| Difficile | 0,20 s | 450°/s | 45% (±5 punti) |

\* Fucile d'assalto, bersaglio a 15 m che si sposta di lato a 5 m/s invertendo ogni secondo; almeno 2.000 colpi, semi fissi. Nessun colpo parte mai prima del tempo di reazione.

**R28. Movimento dei bot**: usano salti, jetpack, muri e scivolate per spostarsi e combattere.
- In 10 minuti simulati con 7 bot: ognuno accende il jetpack almeno 5 volte e scivola almeno 3; in tutto almeno 10 corse sui muri. Insieme visitano suolo, piattaforma media, corridoio e passaggio basso entro 3 minuti.
- **Non si incastrano**: da vivi, senza nemici in vista, mai più di 3 s entro un cerchio di 1 m; in ogni caso mai più di 6 s. Nessuna uscita dall'arena.
- Sempre in 10 minuti a difficoltà normale: almeno 20 uccisioni in tutto e almeno 2 bot diversi che ne fanno.
- Lo stesso seme dà la stessa partita, passo per passo (R17). I percorsi utili sono dati dell'arena, non regole scritte nel bot.

## 5. Comandi, HUD, immagini e suoni
**R29. Nuovi comandi**: nessuno di quelli della parte 1 cambia posto.

| Azione | Tastiera e mouse | Pad Xbox / PlayStation |
|---|---|---|
| Sparare | tasto sinistro | RT / R2 |
| Mirare (tenere) | tasto destro | LT / L2 |
| Ricaricare | R | X / Quadrato |
| Cambiare arma | 1, 2, 3 o rotella | Y / Triangolo (arma successiva) |
| Classifica (tenere) | Tab | View / Create o touchpad |

- Grilletti: premuti oltre 0,35, rilasciati sotto 0,25 [REG], quindi un solo colpo per tirata. Un tocco più breve di un passo non va perso.
- In mira la sensibilità di mouse e pad si divide per lo zoom; quella del pad si moltiplica anche per "Sensibilità in mira".
- **Zona morta** separata per levetta sinistra e destra, da 0,02 a 0,50 a passi di 0,01, predefinita **0,15** [REG]. È circolare. Con `r` = inclinazione letta e `z` = zona morta: `x = 0` se `r ≤ z`, altrimenti `x = min((r − z) / (1 − z), 1)`. La direzione non cambia. Vale per ogni uso della levetta in gioco: movimento, sprint, sguardo, mira assistita.
- **Curva di risposta**, solo levetta destra (la sinistra resta lineare, come oggi). Si applica a `x`, dopo la zona morta [REG]:

| Curva | Formula | x = 0,25 / 0,50 / 0,75 | Carattere |
|---|---|---|---|
| Standard (predefinita) | `x²` | 0,063 / 0,250 / 0,563 | quella di oggi: fine al centro |
| Lineare | `x` | 0,250 / 0,500 / 0,750 | diretta |
| Dinamica | `0,6x + 0,4·(4(x − 0,5)³ + 0,5)` | 0,325 / 0,500 / 0,675 | pronta all'inizio, fine a metà corsa |

- Tutte valgono 0 in 0 e 1 in 1 e non calano mai (±0,001 sui valori in tabella).
- **Velocità di rotazione del pad**: orizzontale = 90°/s × sensibilità orizzontale × curva; verticale = 90°/s × 0,7 × sensibilità verticale × curva. Con i predefiniti (2,0 e 2,0): 180°/s e 126°/s a fondo corsa. A parità di tempo la rotazione è la stessa a 30, 60 e 144 fotogrammi al secondo (±2%).
- Perdita del fuoco, pausa e scollegamento del pad rilasciano anche questi comandi. Il clic o il tasto che chiude un menu non fa sparare.

**R30. Mira assistita, solo pad.** Quella della versione 5 non si notava: ora è a livelli, "Spenta", "Leggera" e "**Normale**" (predefinita, di forza paragonabile a quella nota di Call of Duty). Si sente **appena ci si sposta con la levetta sinistra, con o senza L2**: L2 aggiunge solo il richiamo. Tutti i numeri sono [REG].

| Levette in uso | Cosa agisce |
|---|---|
| Nessuna | niente, tranne il richiamo premendo L2 e, per 0,15 s, l'aggancio che si spegne |
| Solo destra | rallentamento e inseguimento |
| Solo sinistra | **aggancio**: inseguimento forte e correzione, zona ampia |
| Entrambe | rallentamento e aggancio, che lascia spazio alla mano |

- **Bersagli**: solo nemici mostrati, vivi, non protetti, con busto o testa in linea libera dagli occhi, entro 40 m × zoom attuale (massimo 100 m). Se una condizione cade, ogni effetto cessa nello stesso fotogramma. Mai attraverso i muri, mai sparo automatico.
- **Zona di rallentamento, inseguimento della sola destra e richiamo**: si misura dal mirino al punto più vicino dell'asse del corpo. `a` = semilarghezza apparente = arcotangente(0,32 m / distanza): 3,7° a 5 m, 1,2° a 15 m, 0,5° a 40 m. L'effetto è pieno entro `a` e cala con gradualità fino a zero al bordo `R`:

| Valore | Senza mira | In mira |
|---|---|---|
| Bordo `R` | 2,5 × `a`, tra 2,5° e 10° | 1,8 × `a`, tra 2,0° / zoom e 8° |
| Rallentamento pieno, Normale: la levetta destra gira al | 35% | 35% |
| Rallentamento pieno, Leggera | 60% | 65% |
| Inseguimento pieno con la sola destra, Normale | 70%, max 75°/s | 70%, max 75°/s |
| Inseguimento pieno con la sola destra, Leggera | 45%, max 40°/s | 40%, max 40°/s |

- `R` non è mai minore di `a`. Tra i due stati i valori seguono l'avanzamento della mira, senza salti; lo zoom conta anche col cannocchiale.
- **Rallentamento**: riduce la velocità della levetta destra, dopo curva e sensibilità.
- **Inseguimento**: aggiunge alla visuale la percentuale indicata dello spostamento angolare del bersaglio, dovuto al moto suo e del giocatore. Solo se una levetta è oltre la propria zona morta. Ricomparse e cambi di posa non contano come spostamento.
- **Aggancio con la levetta sinistra**: quando la sinistra è oltre la propria zona morta, questi valori sostituiscono l'inseguimento della tabella sopra. Sono **gli stessi con e senza L2**:

| Valore | Normale | Leggera |
|---|---|---|
| Bordo della zona `S` | 4,5 × `a`, tra 5° e 14° (14° a 5 m, 8,2° a 10 m, 5,5° a 15 m, 5° da circa 16 m in poi) | 3 × `a`, tra 3,5° e 10° |
| Inseguimento, suo e proprio moto | 85%, max 160°/s | 65%, max 90°/s |
| Correzione verso il corpo: velocità per ogni grado di distanza | 3°/s | 2,5°/s |
| Correzione: velocità massima | **20°/s** | **12°/s** |

  - Effetto pieno fino a metà di `S`, poi cala con gradualità fino a zero al bordo. Con uno zoom oltre 1,3 `S` si divide per (zoom / 1,3); non è mai minore di `R`. Il rallentamento resta nella sua zona `R`: la zona ampia non rende pesante la levetta destra.
  - **Correzione**: continua finché ci si sposta, anche con bersaglio fermo. In orizzontale va verso l'asse del busto (R19) e si annulla entro mezza semilarghezza (`a` / 2), così non inchioda il mirino al centro; in verticale porta solo alla fascia tra centro del busto e centro della testa, e chi mira alla testa non viene tirato giù. La velocità cala avvicinandosi: nessuno scatto e nessuna oscillazione.
  - **Direzione della levetta sinistra**: correzione intera di lato, **40%** solo avanti o indietro, in proporzione nelle diagonali. L'inseguimento del moto del **nemico** è uguale in ogni direzione; quello del **proprio** moto è intero di lato e nullo solo avanti o indietro, altrimenti il percorso si piegherebbe verso il nemico. Camminando dritti verso un nemico a 12 m e 1 m di lato si gira di non più di 7,5° e si devia di non più di 1,1 m. Conta la levetta, non lo spostamento: vale anche spingendo contro un ostacolo o in volo.
  - Entra in 0,10 s da quando si muove la levetta e da ogni cambio di bersaglio, anche quando lo stesso nemico ricompare da dietro un riparo o dopo la morte. Lasciata la levetta **si spegne entro 0,15 s**, calando con gradualità negli ultimi 0,10 s: così resta attivo nel destra-sinistra rapido, quando la levetta passa per il centro, e la visuale non si blocca di colpo. Oltre quel tempo, nessuna rotazione.
  - **Con anche la destra in uso**: tra 0 e 30% della sua corsa (`x`) l'inseguimento passa da 85% a 70% (Leggera da 65% a 45%) e la correzione si dimezza, perché segue già la mano. **La parte contraria alla levetta destra**, di inseguimento e correzione, cede tra il 5% e il 18% della sua corsa e oltre è nulla: nemico a 5 m che corre a 5 m/s da una parte, levetta al 30-50% (prima della zona morta) dall'altra, la visuale non torna indietro più di 0,5°. Tra 75% e 90% la correzione svanisce del tutto.
- **Richiamo**, solo Normale: premendo L2 con il mirino entro `R` "senza mira", la visuale va verso il centro del busto (R19) per al massimo **0,15 s** e **45°/s**, coprendo al massimo il **70%** della distanza iniziale. Una volta per pressione, non prima di 0,5 s dal precedente. Funziona anche a levette ferme. Nessun richiamo se la mira non può iniziare (ricarica, cambio arma, manovra di scavalcamento o arrampicata): se una di queste comincia a richiamo in corso lo interrompe, e finita non lo fa ripartire con L2 ancora tenuto. Lo interrompono L2 rilasciato, bersaglio perso o levetta destra spinta in verso opposto. Se ci si sta spostando si aggiunge all'aggancio; da solo non deve fare la differenza.
- **Bersaglio quasi in verticale**: inseguimento, correzione e richiamo calano da 60° di pendenza (dello sguardo o del bersaglio) e sono nulli da 75°; l'inseguimento non gira mai la visuale in orizzontale oltre il doppio del suo massimo [REG]. Una levetta che trema sul bordo della zona morta non dà scatti: l'effetto entra in 0,1 s.
- **La levetta vince sempre**: con la destra oltre il 90% della corsa (`x`) il rallentamento non scende sotto il 70% della velocità e l'inseguimento non si oppone mai alla levetta; il passaggio è graduale dal 75%. Con i valori predefiniti, dal centro di un bersaglio fermo a 15 m si esce di lato dalla zona entro 0,20 s, con ogni arma, in mira o no.
- **Bersaglio stabile**: si sceglie quello con distanza dal mirino minore in rapporto al proprio bordo (`S` con la sinistra in uso, altrimenti `R`). Si cambia solo se quello attuale non è più valido o se un altro resta sotto il 60% del suo rapporto per 0,10 s. Dopo un cambio inseguimento e correzione rientrano in 0,10 s. Tra due nemici vicini non si alterna e la visuale non salta dall'uno all'altro.
- A levette ferme, richiamo e spegnimento dell'aggancio (0,15 s) a parte, la mira non si muove. Con la sola destra in uso e bersaglio e giocatore fermi, nessuna rotazione aggiunta.
- Le rotazioni aggiunte sono le stesse a 30, 60 e 144 fotogrammi al secondo (±3% o ±0,15°). La correzione usa la posizione del bersaglio nell'istante calcolato, non quella di fine fotogramma: altrimenti a 30 al secondo aiuta di più.
- **Mouse e tastiera**: la spengono subito solo un tasto della tastiera o un movimento voluto del mouse, cioè uno spostamento netto di almeno **12 pixel in 0,15 s**. Movimenti minori, clic e rotella no: così rumore e touchpad appena sfiorato non contano. Torna dopo 0,5 s senza quei comandi e senza tasti della tastiera premuti, al primo pulsante o grilletto del pad o levetta oltre il maggiore tra la sua zona morta e 0,25.
- **In rete**: agisce sul client, sulle posizioni mostrate, e modifica lo sguardo prima di creare il comando. Al server arriva uno sguardo normale e R24 riporta i bersagli proprio a quelle posizioni. Danni, dispersione e versione di rete non cambiano.
- "Spenta", o senza bersagli validi nella zona: comandi identici a quelli senza questa funzione.

**Prova di efficacia**: un giocatore simulato imperfetto usa solo gli assi del pad: vede il bersaglio con 0,25 s di ritardo e ha un errore di mano casuale. Non sa quale livello è attivo; stessi semi e stessi parametri per tutti. Fucile d'assalto, bersaglio che si sposta di lato a 5 m/s invertendo ogni secondo, almeno 2.000 colpi per caso: (a) in mira a 15 m; (b) senza mira a 8 m. Ogni caso si prova con giocatore fermo (sola destra) e mentre va e viene di lato con la sinistra, invertendo ogni 0,7 s (entrambe).

| Misura | Esito richiesto [REG] |
|---|---|
| Taratura: colpi a segno con Spenta | tra 20% e 40% |
| Normale, in (a) e in (b), da fermo e in movimento | almeno **15 punti** in più di Spenta e almeno **1,4 volte** tanto; mai oltre il **75%** |
| Normale in movimento, rispetto a Normale da fermo | non peggiora (tolleranza 2 punti) |
| Leggera | tra Spenta e Normale, almeno 5 punti in più di Spenta |
| Fuori dalla zona (`S`, o `R` con la sinistra ferma), levetta destra ferma | la visuale non ruota |
| Fucile di precisione in mira a 30 m, fucile a pompa a 6 m, da fermo e in movimento | Normale non peggiora i colpi a segno rispetto a Spenta |
| 30, 60 e 144 fotogrammi al secondo | colpi a segno entro ±5 punti |

**Prova di spostamento**, la richiesta del committente: **levetta destra sempre ferma**. Il giocatore va e viene di lato con la sola sinistra invertendo ogni secondo, a 5 e a 7,5 m/s; nemico fermo oppure che va e viene a 5 m/s invertendo ogni 0,7 s; distanze 5, 10, 15 e 25 m; mirino che parte a 0°, 2° e 4° dal centro del busto; con L2 (tenuto, mira completa) e senza; 6 s per caso, senza sparare. Si misura la percentuale di tempo con il mirino su una zona colpibile. "Oggi" è la versione con il solo inseguimento al 70%.

| Misura, livello Normale | Oggi | Esito richiesto [REG] |
|---|---|---|
| 5 m/s, partenza 0° e 2°, senza L2: media | 39% | almeno **75%**, e mai oltre il 95% |
| Gli stessi, caso peggiore | 17% | almeno **60%** |
| 5 m/s, partenza 4°, con e senza L2: caso peggiore | 3% | almeno **50%** |
| 7,5 m/s, partenza 0° e 2°, con e senza L2: media | 28% | almeno **55%** |
| Differenza tra con e senza L2 | fino a 35 punti | media al massimo **5 punti**, singolo caso al massimo **15** |
| Leggera, 5 e 7,5 m/s, partenza 0° e 2°: media | - | almeno 25% e almeno 20 punti sotto Normale |
| 30, 60 e 144 fotogrammi al secondo: media | - | entro ±5 punti |

**Non mira da sola**

| Misura, livello Normale | Esito richiesto [REG] |
|---|---|
| Entrambe le levette ferme da almeno 0,15 s, senza L2, nemico che passa nel mirino | la visuale non ruota |
| Sinistra in uso, mirino a 6° da un nemico fermo a 15 m, giocatore tenuto fermo | la visuale non ruota |
| Lo stesso, mirino a 3° | dopo 1 s resta a meno di 1,2°; mai oltre 20°/s; spingendo solo avanti la velocità massima è il 30-60% di quella laterale |
| Casi (a) e (b) in movimento con levetta destra ferma: mirino rimesso sul busto, tenendo conto della propria posizione, ogni 2 s | colpi a segno al massimo **80%** |
| Lo stesso con precisione a 30 m e pompa a 6 m | al massimo **80%** |

**R31. HUD**, in italiano. Leggibile a 1280×720 e 1920×1080; nessun elemento copre il mirino, il contatore FPS o un altro elemento.
- **Mirino**: l'apertura segue la dispersione reale (±10%); in mira col fucile di precisione diventa un reticolo.
- **Vita** in basso a sinistra, numero e barra; sotto 35 i bordi dello schermo si scuriscono in rosso. **Arma e munizioni** in basso a destra ("24 / 30"), sopra la velocità; compaiono anche "Ricarica" e il suo avanzamento.
- **Tempo e punteggio** in alto al centro: tempo rimasto, uccisioni proprie e del primo tra gli altri.
- **Colpo a segno**: segno a X per 0,15 s, con forme diverse per corpo, testa e uccisione (non solo colore).
- **Direzione del danno**: arco attorno al mirino per 1 s, verso la posizione di chi ha sparato (±10°). Fino a 4 insieme.
- **Avvisi uccisioni** in alto a destra, sotto gli FPS: chi, arma, vittima, eventuale "testa". Al massimo 4 righe, 5 s ciascuna.
- **Classifica**: posizione, nome, uccisioni, morti; ordinata come in R25. Tenendo il tasto si continua a giocare.
- **Morte**: "Ucciso da … con …" e conto alla rovescia. La visuale resta sul posto, rivolta verso chi ha ucciso.

**R32. Armi visibili ed effetti**
- Tre modelli originali creati da noi, riconoscibili dalla forma, smussati e in tinte sobrie. In prima persona non attraversano le pareti; muovono sparo, ricarica, cambio e mira. Gli altri giocatori impugnano l'arma reale, orientata dove guardano.
- La mira completata allinea l'arma al centro dello schermo. Inclinazione sul muro e oscillazione in sprint (R7b) non spostano il punto colpito.
- **Effetti**: tracciante al massimo 0,1 s; lampo al massimo 0,05 s, mai a tutto schermo; impatto su parete e, diverso, su giocatore. Al massimo 32 segni sulle pareti, per 5 s; nessuna luce dinamica in più [REG]. Sono solo disegno: simulazione e rete non cambiano.

**R33. Suoni e impostazioni**
- Suoni generati dal nostro codice, nessun file o campione di terzi: sparo di ogni arma, ricarica, cambio, caricatore vuoto, colpo a segno, uccisione, danno subito, morte, ricomparsa, passi, salto, jetpack, scivolata, muro, fine partita. Niente musica.
- Quelli degli altri vengono dalla loro posizione e calano fino a zero a 50 m [REG]. Al massimo 24 insieme; i propri spari hanno la precedenza. Nessuna distorsione: picco sotto -1 dBFS per ogni suono.
- Impostazioni nuove: "Volume" (0-100%, predefinito 80%, 0 = muto) e pulsante "Controller". Effetto immediato e salvate; un file vecchio conserva gli altri valori e usa i predefiniti per le voci nuove.
- **Schermata "Controller"**, dentro Impostazioni, dal menu e dalla pausa. "Indietro" salva e torna a Impostazioni. Le voci del pad stanno solo qui:

| Voce | Valori [REG] | Predefinito |
|---|---|---|
| Mira assistita | Spenta, Leggera, Normale | Normale |
| Sensibilità orizzontale, Sensibilità verticale | 0,1-10, passo 0,1 | 2,0 e 2,0 |
| Sensibilità in mira | 0,10-2,00, passo 0,05 | 1,00 |
| Curva di risposta | Standard, Lineare, Dinamica | Standard |
| Zona morta sinistra, Zona morta destra | 0,02-0,50, passo 0,01 | 0,15 e 0,15 |

- **Riquadro delle levette**: per ciascuna un cerchio con la posizione letta, prima della zona morta, la zona morta in scala e il valore numerico a due decimali. Si aggiorna a ogni fotogramma, anche in pausa; un cambio della zona morta si vede subito. Il punto cambia aspetto quando esce dalla zona morta: a levetta lasciata, fuori vuol dire deriva. Senza pad: "Nessun pad collegato".
- In questa schermata si naviga con croce direzionale, Croce e Cerchio (o tastiera e mouse): le levette muovono solo il riquadro, così provarle non cambia voci o valori.
- **"Ripristina predefiniti"** riporta ai valori della tabella solo le voci di questa schermata, con effetto immediato.
- Tutto usabile con il solo pad; a 1280×720 e 1920×1080 testi e riquadro si leggono, senza sovrapposizioni, e la voce scelta è sempre visibile.
- **File vecchi**: aiuto alla mira vero → Normale, falso → Spenta, assente o non valido → Normale. La vecchia sensibilità del pad diventa sia orizzontale sia verticale; con in mira 1,00, curva Standard e zone morte 0,15 la rotazione senza mira assistita è identica a prima (±0,1%). Se ci sono voci nuove e vecchie valgono le nuove. Valori fuori scala si riportano nei limiti, quelli non validi al predefinito.
- **Versione nel menu principale**: in basso, "Versione X (rete N)", leggibile alle due risoluzioni. X è la versione del progetto, scritta in un solo punto e aumentata a ogni consegna; N è la versione di rete realmente usata.

## 6. Leggerezza e traffico
**R34. Entro i limiti di R15 e R16**
- **Server** con 8 partecipanti, 7 bot compresi e in combattimento per 5 minuti simulati: in media sotto **4 ms** per passo, ragionamento dei bot incluso, e sotto 8 ms nel 99% dei passi, sulla macchina di test. La stessa prova si ripete con 8 umani simulati che sparano sempre col fucile a pompa.
- **Riconciliazione**: subire danni non deve far rieseguire ogni volta tutti i comandi in sospeso.
- **Fotogrammi**: resta l'obiettivo di 60 al secondo su grafica integrata, con 7 bot; va confermato su un PC reale. Pacchetto sotto 200 MB, con al massimo 10 MB in più della parte 1. Memoria sotto 1 GB.
- **Traffico** con 8 partecipanti: sotto **256 kbit/s** per client in ciascuna direzione. Budget, con 44 byte di intestazioni stimati per pacchetto:

| Flusso | Contenuto massimo | Ritmo | Traffico |
|---|---|---|---|
| Comandi, verso il server | 86 byte: 6 + 8 comandi da 10 | 60 al secondo | 62 kbit/s |
| Aggiornamento, verso il client | 400 byte: stato proprio, 7 altri, partita e classifica | 30 al secondo | 107 kbit/s |
| Eventi: colpi, danni, uccisioni | 32 byte | in media fino a 40 al secondo | 24 kbit/s |

- Un aggiornamento sta sempre in un solo pacchetto. Gli eventi arrivano una volta sola anche con pacchetti persi. La vita degli altri non si invia mai.
- **Pulsanti**: oggi il comando ha 3 bit usati su 8. Servono 3 bit per sparo, mira e ricarica e 4 per l'arma richiesta: 10 in tutto, quindi 2 byte. Con altri 2 byte per l'istante mostrato il comando passa da 7 a 10 byte.

## 7. Casi limite da coprire
| Caso | Comportamento atteso |
|---|---|
| Client che spara oltre la cadenza o a caricatore vuoto | il server applica cadenza e munizioni nel tempo del giocatore: in ogni intervallo T mai più colpi di quelli possibili in T + 250 ms, più uno |
| Istante mostrato falso o che va all'indietro | riportato nei limiti di R24; nessun vantaggio oltre 300 ms |
| Arma inesistente, valori enormi o incompleti | richiesta ignorata; il resto segue R14 e i casi della parte 1 |
| Client modificato che mira da solo o annulla la dispersione | non rilevabile in questa versione: rischio accettato tra amici |
| Comandi assenti oltre 250 ms con sparo tenuto | l'arma smette di sparare; al ritorno il tasto ancora tenuto non vale come nuova pressione, l'arma automatica riprende |
| Colpo il cui comando arriva dopo la morte di chi spara | non parte |
| Sparo tenuto mentre si muore | dopo la ricomparsa bisogna ripremere |
| Bersaglio dietro lo spigolo, visibile solo in parte | decide la linea dagli occhi: se il mirino vede la zona colpibile, il colpo passa anche se la canna tocca il muro |
| Sparo tenuto e "abbassati" correndo a terra | lo sprint è sospeso, quindi ci si accovaccia; se la scivolata era già iniziata, continua e si spara |
| Salto in sprint, sparo tenuto in volo, "abbassati" | la scivolata all'atterraggio parte secondo R4 |
| Cambio arma in mira | si esce dalla mira; se il tasto resta tenuto si rientra a cambio finito |
| Due giocatori sovrapposti | il colpo ferisce il più vicino a chi spara; da dentro la zona colpibile altrui vale come colpo a distanza zero |
| Umano che entra mentre il bot da togliere è morto o combatte | il bot sparisce comunque; nessuna uccisione assegnata |
| Rumore del mouse (1-3 pixel avanti e indietro a ogni fotogramma) giocando col pad | la mira assistita resta attiva senza interruzioni |
| Strisciata ampia sul touchpad vista come mouse | vale come movimento voluto: assistenza spenta, torna dopo 0,5 s |
| Levetta con deriva oltre la zona morta | la visuale o il giocatore si muovono: il riquadro lo mostra e basta alzare la zona morta |
| Levetta con deriva mentre si gioca col mouse | sotto 0,25 non riaccende la mira assistita |
| Due nemici che si incrociano davanti al mirino, levetta sinistra in uso | al massimo un cambio di bersaglio per incrocio; la visuale non supera l'inseguimento del bersaglio più 20°/s |
| Deriva della levetta sinistra oltre la zona morta, destra ferma | l'aggancio agisce come se ci si spostasse: si alza la zona morta |
| Levetta sinistra lasciata mentre la correzione è in corso | la correzione svanisce entro 0,15 s, senza salti; il richiamo di L2 già iniziato finisce |
| Nemico molto vicino che passa di lato mentre ci si sposta | l'inseguimento si ferma a 160°/s: il mirino può perderlo, nessuno scatto per recuperarlo |
| Nemico che va dietro un muro mentre lo si segue | inseguimento, correzione, rallentamento e richiamo cessano nello stesso fotogramma |
| L2 premuto a raffica | un richiamo per pressione, mai più di 2 al secondo |
| Pad scollegato nella schermata "Controller" | compare "Nessun pad collegato"; i valori restano, si continua con tastiera e mouse |
| Pausa | in solitaria si fermano simulazione, bot, tempo e suoni; in rete si continua e si resta vulnerabili |
| PC lento (20 fotogrammi al secondo) | stessa cadenza e stessi danni; nessun colpo perso o doppio |
| Nessun dispositivo audio | il gioco parte e funziona, muto |

## 8. Chi verifica cosa
**In automatico**: tabelle di armi e tempi per uccidere, sparo in ogni stato, zone colpibili e pose (R18-R21); vita, ricomparsa e partita (R22-R25); colpi confermati con rete disturbata e abusi (R24, casi limite); lealtà, precisione, movimento e tempi dei bot (R26-R28); comandi, zone morte, curve, mira assistita con le prove di efficacia e di spostamento, rumore del mouse, HUD, schermata "Controller", file vecchi e versione, con input simulati (R29-R33); la prova di R24 si ripete con mira assistita Normale; contenuto dei suoni (R33); tempi, traffico e pacchetto (R34). Si ripetono tutti i test della parte 1.

**A occhio, da schermate**: forma delle armi, pose, effetti, HUD, schermata "Controller" e menu principale alle due risoluzioni.

**Su un PC Windows reale**: fluidità con 7 bot, grilletti e touchpad del pad, deriva reale delle levette, mira assistita con e senza programmi tipo DS4Windows, audio, partita tra due PC con bot.

**Solo il committente può giudicare**
- Se le tre armi danno sensazioni diverse e il ritmo ricorda il genere che ama.
- Se si muore troppo in fretta o troppo lentamente.
- Se la mira assistita Normale si sente chiaramente muovendo la sola levetta sinistra, con e senza L2, e ricorda Call of Duty, senza dare l'impressione di mirare da sola.
- Se curva, zone morte e sensibilità bastano a sentire proprio il pad.
- Se i bot normali sono una sfida e sembrano giocatori credibili.
- Se armi e suoni hanno un aspetto adulto e non danno fastidio dopo mezz'ora.

## 9. Fuori ambito
Altre armi, accessori, granate, corpo a corpo, abilità speciali, armi da raccogliere; scelta dell'equipaggiamento, livelli e sblocchi; squadre e altre modalità; nomi scelti dai giocatori, chat, statistiche salvate; replay della morte; colpi attraverso le pareti o con caduta; vibrazione del pad; rimappatura dei tasti; curva per la levetta sinistra, curve disegnate a mano, zona morta esterna e dei grilletti, profili per pad diversi; mira assistita per mouse, livelli oltre Normale o diversi per arma, forza imposta da chi ospita; musica, voci e modelli definitivi; mappe nuove; difese avanzate contro i programmi truccati. Restano fuori anche server dedicati, passaggio di host, ricerca partite, console, Linux e Mac.

## 10. Domande per il committente
Nessuna blocca i lavori: senza risposta si procede con il consiglio. Sono tutti valori facili da cambiare.

1. **Quanto in fretta si deve morire?** Consigliato: circa mezzo secondo di fuoco preciso con il fucile d'assalto, così resta il tempo di reagire con jetpack e scivolata.
2. **Il fucile di precisione deve uccidere con un colpo anche al corpo?** Consigliato: no, solo alla testa. In un'arena piccola, contro 7 avversari, un colpo secco al corpo sarebbe frustrante.
3. **Quanto dura una partita?** Consigliato: 20 uccisioni o 10 minuti.
4. **Dopo queste tre armi, che cosa viene prima: altre armi, squadre o una mappa vera?** Consigliato: una mappa vera, poi le altre armi, che si aggiungono come dati.

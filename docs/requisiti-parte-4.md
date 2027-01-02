# Requisiti, parte 4: il fucile d'assalto rifatto
## 1. Scopo
Il committente trova le armi "molto bruttine". La parte 4 ne rifà **una sola, il fucile d'assalto**, per decidere con una prova vera se lo stile piace e quanto costa prima di toccare le altre. È finita quando il fucile nuovo si vede nel gioco, in mano propria e altrui, tutti i test (vecchi e nuovi) passano, il costo è misurato e il committente può confrontare vecchio e nuovo sul suo PC.

- **Stile**: pulito e credibile, come un'arma vera ben tenuta. Non fotorealismo, mai giocattolo.
- **Decisioni già prese**: modello originale nostro, creato in Blender da script; nessuna licenza, marchio o arma reale copiata; il dettaglio fine sta nelle texture, su un modello leggero; niente riflessi o fumo simulati; mani e animazioni attuali conservate.
- **Convenzioni**: quelle delle parti precedenti ([REG], tolleranze). Inoltre "vecchio" = il fucile della versione 0.7.0, "nuovo" = quello di questa parte. "Scene di confronto" = le schermate di `tests/shots_armi.gd`, con stessa posizione, luce e istante per i due modelli.

**Cosa cambia delle parti precedenti.** Tutto il resto resta valido.

| Requisito | Modifica |
|---|---|
| R10, R33 | due voci nuove nelle impostazioni (R51) |
| R32 | il modello del fucile d'assalto è un file del progetto, non più costruito dal codice |
| R34 | pacchetto: al massimo 15 MB in più della 0.7.0 (R49); resta il limite di 200 MB |

## 2. Com'è oggi
Riferimento per i budget, misurato sulla 0.7.0: in prima persona **9.106 triangoli** (corpo 8.454, caricatore 404, otturatore 248) e 5 superfici; in mano agli altri 2.822 triangoli e 3 superfici; nessuna texture, solo tinte piatte.

Difetti visibili nelle schermate: metallo e plastica hanno quasi lo stesso grigio-blu; il castello è una lastra liscia; non c'è ombra negli incastri; i pezzi sembrano appoggiati l'uno all'altro; il caricatore e l'ottica sono scatole. In mira la base dell'ottica e la slitta riempiono il basso dello schermo.

## 3. Aspetto
**R45. Forma e materiali**
- Fucile d'assalto moderno, riconoscibile e distinto dalle altre armi. Si leggono come pezzi separati: castello, paramano, canna con freno di bocca, impugnatura, grilletto con ponticello, leve, finestra di espulsione, caricatore, calcio, ottica a punto rosso.
- **Tre materiali distinguibili** a colpo d'occhio: metallo scuro (riflesso stretto, spigoli appena consumati), plastica (opaca, grana fine), gomma su calcio e impugnatura (la più opaca). Girandosi, il riflesso cambia in modo diverso sui tre.
- **Dettagli**: viti, giunzioni, scanalature, zigrinature e piccoli segni d'uso, sobri. Nessuna scritta, logo o bandiera; nessun colore vivace, salvo il punto rosso.
- **Contorni**: in prima persona nessuno spigolo a taglio vivo e nessuna sfaccettatura evidente su canna e ottica, a 1280×720 e a 1920×1080.

**R46. Luci e ombre**
- Le ombre negli incastri e sotto i pezzi sono precalcolate e si vedono anche al sole, non solo in ombra.
- Nessuna luce nuova e nessuna modifica a sole, cielo e luce dell'arena: altre armi, mani e arena restano identiche. Il ritocco delle luci dell'arena, se servirà, è un lavoro a parte.
- L'arma si legge sia al sole sia in ombra: mai una macchia nera, mai bianco bruciato.
- In prima persona l'arma non proietta ombre, come oggi; in mano agli altri sì.

## 4. Comportamento
**R47. Prima persona**: stesse pose, tempi e mani di oggi.

| Momento | Che cosa si deve vedere |
|---|---|
| Riposo | arma in basso a destra; non copre il mirino né un'area di schermo maggiore del 10% in più di oggi |
| Mira | punto rosso al centro esatto; si vede attraverso l'ottica (R48) |
| Ricarica | il caricatore esce e rientra da solo, il pozzetto vuoto non mostra buchi; poi l'otturatore arretra |
| Sprint, scivolata, manovre, cambio | nessun lato mancante: ogni parte che entra nell'inquadratura è modellata |
| Sparo | l'otturatore si muove; lampo e tracciante partono dalla punta della canna |

- Parti separate: corpo, caricatore, otturatore. Restano l'effetto di protezione, l'arma che non attraversa le pareti e la misura che non cambia con lo zoom.
- **Punti d'uso** coerenti con il modello: volata, mira, appoggio sinistro, presa del caricatore, calcio. Le mani toccano l'arma: niente dita dentro il metallo o sospese in aria in modo più evidente di oggi.

**R48. Linea di mira libera**
- A mira completa, attraverso l'ottica, nel raggio di **50 pixel** dal centro (a 1280×720) si vede solo il punto rosso. È il margine di oggi.
- La finestra dell'ottica non è più piccola di oggi, la sua cornice non è più spessa e l'arma intera non copre più schermo di oggi. Nessun vetro scurisce o colora il bersaglio; mirino e colpo coincidono.

## 5. Leggerezza
**R49. Budget** [REG]

| Voce | Limite |
|---|---|
| Triangoli in prima persona, senza mani | **12.000** |
| Triangoli in mano agli altri | **4.000** (la prova esistente ne ammette meno di 5.000) |
| Superfici da disegnare, prima persona / altri | 5 / 3, come oggi |
| Texture | un solo gruppo (colore, normali, occlusione-ruvidità-metallo), al massimo 2048×2048, compresse e con mipmap |
| Memoria video delle texture | **16 MB**, una sola copia anche con 8 fucili in scena |
| Eseguibile Windows | al massimo **15 MB** in più della 0.7.0 |
| Avvio della partita | al massimo **0,3 s** in più della 0.7.0 sulla macchina di prova, a parità di condizioni |

- Tutto si carica prima di entrare in partita: nessuno scatto al primo cambio d'arma, al primo sparo o all'arrivo di un giocatore.
- **Mani altrui**: versione leggera dello stesso fucile, stessi materiali e proporzioni; un giocatore lontano resta riconoscibile e l'arma non sfarfalla.
- Modello, texture e script Blender che li genera stanno nel repository; script e sorgenti non entrano nell'eseguibile. Per giocare, provare ed esportare **non serve Blender**.

**R50. Costo in fotogrammi**
- **Qui** non c'è scheda grafica: si misura solo il confronto tra vecchio e nuovo con disegno software, e non si annunciano FPS. Scene: riposo, mira e sette avversari con il fucile d'assalto. Vecchio e nuovo alternati, almeno 200 fotogrammi ciascuno dopo il riscaldamento, a macchina scarica; si confronta la mediana.
- **Soglia**: fotogramma al massimo **15% più lento** [REG]. Prima si confronta il vecchio con sé stesso: se la differenza supera il 5% la misura non vale e si ripete. Il disegno software penalizza le texture più di una scheda vera, quindi la soglia è prudente.
- Oltre la soglia si semplifica, nell'ordine: texture a 1024, versione leggera, triangoli. Se non basta decide il responsabile, con i numeri.
- **Sul PC del committente** si pretende al massimo **0,5 ms in più** per fotogramma [REG] (per esempio da 200 a non meno di 181 FPS, da 100 a non meno di 95). Resta l'obiettivo di 60 FPS su grafica integrata (R16), da confermare su un PC reale.

**R51. Confronto nel gioco**: raccomandato, costa poco perché il vecchio fucile esiste già nel codice.
- **"Fucile d'assalto: nuovo / vecchio"** in Impostazioni, anche dalla pausa e con il solo pad. Predefinito: nuovo. Cambia subito, senza uscire dalla partita, l'arma propria e quella degli altri. È solo sul proprio schermo: non passa in rete.
- **"Limite FPS: schermo / nessuno"**, accanto. Serve davvero: oggi gli FPS si fermano alla frequenza dello schermo e i due fucili segnerebbero lo stesso numero. Predefinito: schermo, come oggi. Gli FPS si leggono nel contatore che c'è già (R11b). Prova da suggerire: limite "nessuno", fermi nello stesso punto, 10 secondi per fucile, a riposo e in mira.
- Entrambe si salvano; un file vecchio conserva gli altri valori. La schermata resta leggibile e percorribile a 1280×720. Dopo l'approvazione si tolgono la prima voce e il fucile vecchio. Il limite FPS può restare.

**R52. Nient'altro cambia**
Simulazione, danni, cadenza, rinculo, zone colpibili, bot, suoni e comandi identici. Versione di rete ancora **7**: una copia 0.7.0 e una nuova giocano insieme. Altre armi, arma predefinita e mani identiche nelle schermate.

## 6. Casi limite
| Caso | Comportamento atteso |
|---|---|
| Modello o texture mancanti o rovinati | si usa il fucile vecchio, con un avviso nel registro; la partita continua |
| Cambio di voce durante ricarica, mira, sparo o da morti | il modello cambia tutto insieme, stato e tempi no |
| Server senza finestra | non carica modello e texture, o li ignora senza errori |
| Partita avviata dall'eseguibile Windows | stesso aspetto del progetto: texture presenti, nessun materiale bianco o rosa |

## 7. Criteri di accettazione
**Li prova una macchina**
1. Modello completo: tre parti separate, versione leggera, cinque punti d'uso. Volata entro 2 cm dalla punta; lunghezza tra 0,6 e 1,3 m, larghezza tra 0,03 e 0,12 m.
2. Linea di mira al centro entro 0,5 mm e 0,05°, come nella prova esistente. Cerchio di 50 pixel libero, finestra, cornice e area coperta confrontati con il vecchio in mira e a riposo (R47, R48).
3. Budget di R49 contati sui file e nel gioco: triangoli, superfici, dimensione, formato e memoria delle texture, chiamate di disegno. La versione leggera non supera mai 4.000 triangoli.
4. Ricarica, sparo, cambio e mira muovono le parti giuste (prova esistente sulle animazioni, con entrambi i fucili).
5. Regole della prima persona sui materiali nuovi: niente attraversamento delle pareti, campo visivo proprio, effetto di protezione.
6. Costo di R50 nelle tre scene, con la prova del vecchio contro sé stesso. Tempo di avvio e dimensione dell'eseguibile, prima e dopo.
7. Impostazioni: cambio immediato in partita, salvataggio, file vecchio, navigazione con il solo pad; il limite FPS agisce subito.
8. Stessi comandi con fucile nuovo, vecchio e senza disegno: partita identica passo per passo; versione di rete 7, nessun byte in più. Schermate delle altre armi uguali a prima, nelle stesse condizioni.
9. Ogni riga del punto 6 ha una prova. Con il modello tolto di proposito, le prove 1-5 falliscono: il ripiego sul vecchio non deve nascondere un errore.
10. Eseguibile Windows esportato, avviato dai suoi dati: modello e texture si caricano. Il controllo "eseguibile non aggiornato" deve accorgersi anche di un modello cambiato (oggi non guarda i file .glb).
11. Le 326 prove esistenti passano **senza modifiche ai limiti**. Una che fallisce è un difetto da correggere.

**Si giudica a occhio, su schermate** vecchio e nuovo affiancati: riposo, mira, quattro momenti della ricarica, sprint, sparo, sole e ombra, in mano agli altri da vicino e a 10 m, a 1280×720 e 1920×1080.
- I tre materiali si distinguono, i dettagli si leggono, nessuna cucitura o macchia evidente. Nessuno direbbe "giocattolo", nessuno riconosce un marchio.
- Le mani impugnano l'arma in modo credibile. Accanto alle mani attuali il fucile non stona troppo; se stona si annota, non si rifanno le mani.

**Solo sul PC del committente**: FPS veri, vecchio contro nuovo (R51), e fluidità con 7 bot; se il fucile gli piace in movimento, con il pad, e se vuole lo stesso stile sulle altre armi.

## 8. Fuori ambito
Altre armi, mani, personaggi e arena; luci dell'arena; suoni; bilanciamento; animazioni nuove; bossoli espulsi, fumo, calore; mirini, accessori e colorazioni da scegliere; livelli di qualità grafica nel menu; riflessi in tempo reale; rete.

## 9. Domande per il committente
Nessuna blocca i lavori: senza risposta vale il valore in corsivo.
1. Arma nuova o usata? *Ben tenuta, spigoli appena consumati.*
2. Tutta scura o con parti color sabbia o verde? *Scura: metallo quasi nero, plastica grigio scuro.*
3. Che scheda grafica, risoluzione e Hz hai? *Grafica integrata, 1280×720, 60 Hz.*
4. Se gli FPS calano, più dettaglio o più fluidità? *Più fluidità.*

# Requisiti, parte 3: scavalcare e arrampicarsi
## 1. Scopo
Oggi un ostacolo più alto di 0,35 m ferma il giocatore, che deve saltarci sopra con precisione. La parte 3 aggiunge due manovre, veloci e fluide:
- **scavalcare**: un ostacolo basso e sottile si supera senza fermarsi;
- **arrampicarsi**: su un ostacolo più alto o largo ci si tira su e si resta in piedi sopra.

È finita quando entrambe funzionano da soli e in rete, i bot non si incastrano sui nuovi ostacoli, tutti i test (vecchi e nuovi) passano e il committente approva la sensazione.

Decisioni già prese: nessun tasto nuovo, si usa il salto (X / Spazio); niente rimbalzo sui muri (wall bounce); scatto e scivolata restano come sono; i giocatori non si scalano.

**Convenzioni**: quelle delle parti 1 e 2 ([REG], tolleranze, 1 passo = 1/60 s). Inoltre:
- "Bordo" = spigolo superiore di una parete quasi verticale (±10°) con sopra un piano calpestabile (fino a 45°).
- "Altezza" = quota del bordo meno quella dei piedi, nell'istante in cui la manovra parte.
- "Distanza" = spazio tra il corpo e la parete, nella direzione della spinta. "Spinta" = direzione del comando di movimento, non dello sguardo.
- "Velocità d'ingresso" = velocità orizzontale lungo la spinta prima di toccare l'ostacolo, non quella già azzerata dall'urto.

**Cosa cambia delle parti precedenti.** Tutto il resto resta valido.

| Requisito | Modifica |
|---|---|
| R3 | vicino a un ostacolo superabile il salto diventa una manovra (R35, R36) |
| R5 | il limite di 7,2 m vale senza muri **né appigli** |
| R7 | durante la corsa sul muro, e negli 0,1 s dopo, il salto resta sempre un salto dal muro |
| R8 | quattro ostacoli nuovi (R42); piattaforma alta e vuoto da 28 m mantengono i loro divieti |
| R13 | la versione di rete passa da 6 a **7** |
| R14 | la sagoma mostra anche le due manovre |
| R20 | unica eccezione: durante la manovra non si spara e non si mira (R39) |
| R28 | i bot usano anche le due manovre (R43) |
| R33 | un suono nuovo (R41) |

## 2. Quando parte
**R35. Da terra** (in corsa, in sprint, abbassati o in scivolata)
- Premendo il salto, parte se la spinta è almeno metà del massimo, entro 45° dalla perpendicolare alla parete, e il bordo è alla portata.
- **Altezza** da oltre 0,35 m a **1,9 m** [REG]. Sotto è un gradino, sopra parte il salto normale.
- **Distanza** massima 0,30 m da fermi, che cresce in proporzione alla velocità fino a **0,90 m** a 7,5 m/s [REG].
- Vale anche una pressione prenotata negli 0,1 s prima di atterrare (R3).
- Se manca una condizione parte il salto normale, nello stesso passo e identico a oggi. Senza premere il salto non si sale mai.

**R36. In volo** (salto, caduta o jetpack)
- Tenendo o premendo il salto e spingendo verso la parete, come in R35.
- **Altezza** da 0,05 a **0,75 m**; distanza massima 0,25 m [REG]. Con un salto si arriva così a 1,95 m, senza buchi rispetto a R35.
- Cadendo, solo fino a **6 m/s** [REG].
- Con il jetpack acceso, solo se si sale al massimo a **2 m/s** [REG]: chi sta già salendo passa sopra da solo.
- Salendo senza jetpack, solo se a quella velocità il corpo urterebbe la parete con i piedi ancora sotto il bordo. Un salto che passa pulito non viene interrotto.
- **Una pressione, una manovra**: dopo una manovra il salto ancora tenuto non ne avvia un'altra. Bisogna rilasciare e ripremere. Il salto tenuto dallo stacco da terra invece vale.

Perché 0,75 m e 6 m/s: sono i valori che salvano l'arena. Il massimo teorico da terra è 7,2 m, più 0,75 fa 7,95: gli 8 m della piattaforma alta restano fuori portata. Per il vuoto da 28 m, in una ricerca al calcolatore con presa di 0,75 m e **nessun** limite di caduta si arriva a 9 cm dal poterlo superare senza muro; con il limite di 6 m/s mancano più di 5 m. Cambiando questi valori si ripete la prova.

**R37. Precedenze**, dalla più forte
1. Morte e fine partita: nessuna manovra.
2. Manovra in corso: arriva in fondo.
3. Corsa sul muro e 0,1 s seguenti: il salto è un salto dal muro.
4. Se nello stesso passo sono possibili corsa sul muro e presa in volo, vince la corsa sul muro.
5. Manovra (R35, R36).
6. Salto, compreso quello entro 0,1 s da un bordo; poi accensione del jetpack; poi salto prenotato.

Una pressione che avvia una manovra non salta, non accende il jetpack e non consuma carburante. Salto e "abbassati" premuti insieme: vince il salto.

## 3. Le due manovre
**R38. Scelta, percorso e uscita**

| Valore [REG] | Scavalcare | Arrampicarsi |
|---|---|---|
| Altezza | fino a **1,1 m** | fino a 1,9 m |
| Spessore lungo la spinta | fino a **0,6 m** | almeno 0,3 m, per stare in piedi |
| Durata | 0,40 s da fermi, in proporzione fino a **0,35 s** a 7,5 m/s | **0,30 s** fino a 0,75 m, in proporzione fino a **0,50 s** a 1,9 m |
| Arrivo | oltre l'ostacolo, in volo alla quota del bordo | sopra, a terra, con il centro del corpo oltre il bordo di almeno 0,15 m |
| Velocità all'uscita | **90%** di quella d'ingresso, tra 3,0 e 7,5 m/s, nella direzione della spinta | 3,0 m/s se si spinge ancora in avanti, altrimenti fermi |

- **Scelta**: si scavalca se altezza e spessore lo permettono, l'altro lato è libero e lì c'è un piano calpestabile entro 2,0 m sotto il bordo. Altrimenti ci si arrampica, se si può. Così un muretto sul vuoto non fa mai cadere di sotto.
- **Sprint**: con il comando ancora attivo riprende al primo passo a terra, senza ripremere L3. Dopo aver scavalcato in sprint si può scivolare all'atterraggio, con le regole di R4.
- **Nessun vantaggio**: mai oltre 7,5 m/s all'uscita. Ripetendo la manovra la velocità media non supera quella dello sprint.
- **Spazio**: percorso e arrivo devono essere liberi per il corpo in piedi. Se non lo sono ma basta il corpo abbassato (1,0 m), si fa tutta la manovra abbassati e ci si rialza appena c'è spazio. Se non basta, nessuna manovra.
- **Mai dentro la geometria**: ogni passo sposta il corpo controllando gli urti, niente teletrasporto. Se il percorso risulta bloccato la manovra si interrompe nell'ultimo punto libero e si prosegue in volo.
- I confini invisibili bloccano ma non offrono bordi. Contano solo le superfici dell'arena, mai i giocatori.
- Direzione e arrivo si decidono all'inizio. Nel frattempo lo sguardo è libero e il movimento non ha effetto. Rilasciare il salto non interrompe.
- Un salto premuto negli ultimi 0,1 s parte appena si è in piedi sopra; dopo aver scavalcato, "abbassati" premuto durante la manovra vale come premuto in volo.
- **Jetpack e muri**: il jetpack si spegne; durante la manovra il carburante non cala e non si ricarica. Arrampicarsi vale come toccare terra (azzera il conto delle corse sui muri), scavalcare no, finché non si atterra.

**R39. Armi**: per meno di mezzo secondo le mani sono occupate.
- Non si spara e si esce dalla mira. Una pressione dello sparo fatta durante la manovra non va persa: il colpo parte al primo passo utile dopo la fine. Sparo automatico e mira tenuti riprendono da soli.
- Ricarica e cambio arma continuano con i loro tempi, e si possono anche iniziare. Cadenza e ritorno del rinculo proseguono.
- Danni, zone colpibili e protezione restano attivi; le zone seguono il corpo a ogni passo, alte o basse secondo la posa.
- **Morte**: la manovra si annulla e la sagoma cade da lì; si ricompare senza residui. **Fine partita**: ci si ferma sul posto, come per chi è in volo.

**R40. Rete**
- Decide il server. Il client invia solo i comandi di oggi: niente bordi, posizioni o "sto scalando". Il comando resta di 10 byte.
- Il client prevede la manovra dal primo passo con la stessa simulazione. Tutto ciò che serve a continuarla sta nello stato inviato: al massimo 32 byte in più, aggiornamento sempre sotto 400 byte. Valori non validi si rifiutano.
- A parità di comando elaborato, client e server hanno lo stesso stato in ogni passo della manovra. Un pacchetto perso non la fa ripetere, saltare o durare di più.
- Comandi assenti oltre 250 ms: la manovra già iniziata finisce, poi valgono i comandi rilasciati.
- La vista degli altri giocatori deve distinguere le due manovre senza aumentare i 19 byte. Nota: i 2 bit dello stato sono tutti usati, ma il quarto valore del lato del muro è libero.

**R41. Immagini e suoni**: solo disegno.
- **Visuale**: segue il corpo in modo continuo. Nessuna oscillazione, scossa, inclinazione, rotazione o cambio di campo visivo aggiunti. Spostamento massimo 0,20 m per passo, nessuno scatto a inizio, fine o interruzione.
- **Propria arma**: si abbassa entro 0,10 s, la mano sinistra si appoggia al bordo, poi l'arma torna in posizione entro 0,15 s dalla fine. Un colpo prenotato non aspetta l'animazione. Il cannocchiale si chiude.
- **Altri giocatori**: due pose riconoscibili, mani al bordo per arrampicarsi, gambe raccolte per scavalcare. Vale sempre il limite di 0,10 m tra testa disegnata e zona colpibile (R21).
- **Suono**: uno breve (al massimo 0,30 s), stoffa e appoggio, più grave per arrampicarsi. Una volta sola per manovra, anche dopo una correzione di rete; gli altri si sentono dalla loro posizione. Non si aggiunge al suono del salto. Stesso generatore, stessi limiti di R33.
- Il salto vicino a un ostacolo va citato dove il gioco e il README elencano i comandi.

## 4. Arena e bot
**R42. Quattro ostacoli nuovi** [REG], in tinta sobria e con il bordo superiore evidenziato come le piattaforme.

| Ostacolo | Da (x, y, z) | A (x, y, z) | Serve a |
|---|---|---|---|
| Muretto ovest | (-9,2, 0, 3) | (-8,8, 0,9, 7) | scavalcare, 0,9 m |
| Muretto sud | (15, 0, 15,5) | (15,4, 1,0, 18,5) | scavalcare, 1,0 m; si aggira da entrambi i lati |
| Cassa centro | (7, 0, 3,5) | (9, 1,5, 5,5) | arrampicarsi: il solo salto (1,2 m) non basta |
| Cassa ovest | (-11,5, 0, 9) | (-9,5, 1,8, 11) | arrampicarsi vicino al limite; copre una persona in piedi |

- La piattaforma bassa (1,0 m) resta raggiungibile anche con il solo salto preso da lontano.
- Coordinate provate su una copia del progetto, senza la manovra: nessun punto di partenza a meno di 3,9 m, linee di prova dell'arena libere, bot mai incastrati. Per l'unica prova che ne risente vedi il punto 6.
- Da una cassa la piattaforma alta può diventare raggiungibile con un volo perfetto. È accettato: il divieto di R8 riguarda chi parte da terra.

**R43. Bot**
- Percorsi come dati, con un tipo di passaggio nuovo "manovra". Punti proposti, già verificati liberi:

| Punto | Posizione | Passaggi |
|---|---|---|
| muretto_o, muretto_e | (-11,5, 0, 5), (-6,5, 0, 5) | manovra nei due versi |
| sud_3, sud_4 (esistenti) | (11, 0, 17), (20, 0, 16) | manovra nei due versi |
| cassa_o, cassa_c | (4,5, 0, 4,5), (8, 1,5, 4,5) | manovra a salire; discesa a piedi verso centro_s |
| cassa_n, cassa_s | (-10,5, 0, 6,8), (-10,5, 1,8, 10) | manovra a salire; discesa a piedi verso cassa_n |

- I nuovi ostacoli tolgono da soli i tratti a piedi che li attraversano: i bot usano il passaggio o aggirano.
- **Da adattare**: chi sale con salto e jetpack ora può aggrapparsi e fermarsi appena oltre il bordo, a circa 3 m dal punto d'arrivo. Oggi il bot lo prenderebbe per un fallimento; deve invece finire il tratto a piedi.
- Un bot fermato da un ostacolo superabile lo supera o cambia strada. Restano i limiti di R28 e la prova di lealtà.

**R44. Leggerezza**
- A terra si cerca il bordo solo nel passo in cui si salta. In volo solo con salto tenuto o premuto, spinta sufficiente e velocità verticale ammessa; se davanti non c'è nulla, al massimo **due** controlli per passo: un raggio sopra la portata e uno spostamento di prova. (Era uno solo: con il solo spostamento di prova una parete alta costava il 58% in più del passo di oggi, contro il 25% ammesso; con il raggio davanti costa circa il 20%, e il secondo controllo a vuoto non arriva a 1 µs.)
- Un tentativo completo usa al massimo 12 interrogazioni della geometria. Restano validi i limiti di R16 e R34.

## 5. Casi limite

| Caso | Comportamento atteso |
|---|---|
| Parete alta 5 m, salto premuto o tenuto | salto e jetpack come oggi |
| Salto vicino a una cassa senza spingere, di lato o all'indietro | salto normale |
| Ostacolo da 0,35 e da 0,36 m | il primo è un gradino, il secondo si supera |
| Cima inclinata oltre 45°, o parete inclinata oltre 10° | nessuna manovra |
| Parete sottile (0,2 m) alta 1,5 m | nessuna manovra: troppo alta da scavalcare, troppo sottile per starci sopra |
| Seconda parete subito dietro il muretto | non si scavalca; ci si arrampica se c'è posto, mai attraverso la seconda parete |
| Muretto sul bordo di una piattaforma alta | ci si arrampica sopra, non si vola di sotto |
| Luce sopra il piano di 1,2 m; di 0,9 m | si arriva abbassati; nessuna manovra |
| Spigolo di una cassa preso di lato | si arriva su un appoggio stabile, o nessuna manovra |
| Casse in fila, salto sempre tenuto | una sola manovra, poi bisogna ripremere |
| Carburante a zero, bordo alla portata | ci si aggrappa lo stesso |
| Salto a raffica contro una cassa | una manovra alla volta, durata normale |
| Client truccato: salto sempre premuto, sguardo casuale, comandi in eccesso o a singhiozzo | nessuna quota, velocità o presa impossibile a un giocatore normale |
| Client che dichiara posizione, bordo o manovra | ignorato |
| Due giocatori sullo stesso bordo | entrambi salgono, non si urtano (R14) |
| PC a 20 fotogrammi al secondo | stesse durate e stessi arrivi |

## 6. Criteri di accettazione
Tutti automatici, in mondi minimi salvo dove indicato. Durate ±1 passo, quote ±0,02 m.

**Manovre**
1. Altezze da terra da 0,30 a 2,00 m, ogni 0,05 m e ai due lati di ogni soglia: gradino, manovra giusta o salto normale, come in R35 e R38. A 0,90 e 1,10 m, spessori di 0,2, 0,4, 0,6 e 0,7 m danno la manovra giusta.
2. Durata, arrivo e velocità d'uscita rispettano R38, entrando a 0, 2,5, 5 e 7,5 m/s e con angoli di 0°, 30° e 44°. A 50° nessuna manovra.
3. In sprint contro un muretto da 0,9 × 0,4 m: uscita ad almeno 6,7 m/s, sprint ripreso al primo passo a terra, scivolata possibile con un tocco. Dieci muretti di fila: media non oltre 7,5 m/s (+5%).
4. In volo: presa a 0,05, 0,40 e 0,75 m, non a 0,80; cadendo a 5,9 m/s sì, a 6,1 no; con jetpack a 1,9 m/s sì, a 4 no. Provata in salita, in discesa, con jetpack e a carburante zero.
5. Una cassa da 1,5 m si supera con una pressione da ogni distanza tra 0 e 1,5 m, in corsa e in sprint, tenendo il salto.
6. 10.000 tentativi con semi fissi tra casse, pareti da 0,2 m, soffitti, spigoli e confini: mai dentro la geometria, mai dall'altra parte di una parete non superabile, mai bloccati oltre la durata massima.
7. Ogni riga del punto 5 ha una prova.

**Niente furti di comandi**

8. Stessi comandi con manovre attive e disattivate: traiettorie identiche passo per passo in campo aperto, contro pareti alte, nel corridoio (corsa e salti tra le due pareti), senza spinta verso un bordo e senza salto.
9. Ogni precedenza di R37 ha una prova, comprese quelle nello stesso passo.
10. Prove dell'arena **invariate**: piattaforma alta mai da terra senza muri, vuoto da 28 m mai superato senza muro. In più, la ricerca sul vuoto si ripete cercando la presa sul bordo: nessun successo.

**Armi, stato e rete**

11. Sparo, mira, ricarica e cambio prima, durante e alla fine della manovra, con le tre armi: vale R39; nessun colpo durante, nessuno perso o doppio, cadenza rispettata. Morte e fine partita in ogni passo della manovra: nessun residuo.
12. Lo stato, scritto e riletto in ogni passo della manovra, continua in modo identico. Aggiornamento con 8 partecipanti sotto 400 byte, traffico sotto 256 kbit/s, vista remota di 19 byte.
13. Latenza 100 ms ± 10, perdita 2%, 5 minuti simulati con almeno 100 manovre per tipo: limiti di R15, e ogni manovra avviene una volta sola su client e server. A 200 ms e 5% la partita resta collegata.
14. Client truccati del punto 5: il server resta entro velocità, quote e durate di R35-R38.
15. Versione 7: le versioni da 2 a 6 sono rifiutate con il messaggio giusto.

**Disegno, suoni, bot, costo**

16. Visuale entro i limiti di R41 a 30, 60 e 144 fotogrammi al secondo; disegno acceso o spento non cambia la simulazione. Testa delle sagome entro 0,10 m in ogni istante delle due pose.
17. Suono presente, sotto -1 dBFS, al massimo 0,30 s, uno per manovra, proprio e altrui.
18. Ogni passaggio nuovo ed esistente riesce 5 volte su 5. Partendo a contatto con ogni lato di ogni ostacolo, i bot ripartono entro 3 s.
19. 10 minuti con 7 bot: tutti i limiti di R28, più almeno 10 manovre per tipo in tutto [REG].
20. Interrogazioni della geometria entro R44; server entro 4 ms in media e 8 ms nel 99% dei passi con 7 bot. In volo davanti a una parete con salto tenuto il passo costa al massimo il 25% in più di oggi.

**Regressioni**

21. Le 270 prove esistenti restano valide e passano. Se ne aggiornano solo due, senza ammorbidirle:

| Prova | Perché |
|---|---|
| `rete`, quella che verifica "versione di rete 6" | diventa 7, e la 6 entra tra quelle rifiutate |
| `suoni.r33_movimento` | già oggi non è affidabile: fallita 3 volte su 8 senza ostacoli nuovi, 8 su 8 con gli ostacoli. Simula 50 s di gioco in meno di 1 s reale e i passi, che hanno la precedenza più bassa, probabilmente non trovano voci libere. Va resa indipendente dal tempo reale, continuando a pretendere tutti i suoni |

Qualunque altra prova che fallisca è un difetto da correggere, non una prova da cambiare.

**A occhio, da schermate**: pose, mano sul bordo, aspetto degli ostacoli.

**Solo il committente può giudicare**, sul PC con il pad
- Se le manovre partono quando se lo aspetta e mai quando voleva solo saltare.
- Se sono abbastanza veloci e la visuale non dà fastidio.
- Se avere l'arma occupata per meno di mezzo secondo va bene.

## 7. Fuori ambito
Rimbalzo sui muri (wall bounce); restare appesi o spostarsi lungo un bordo; scale e corde; salita automatica senza premere il salto; scalare i giocatori; sparare durante la manovra; colpi corpo a corpo scavalcando; ostacoli mobili o distruttibili; opzioni nel menu; animazioni definitive; mappe nuove.

## 8. Domande per il committente
Nessuna blocca i lavori. I valori [REG] si ritoccano dopo la prima prova.

# Requisiti, parte 1: movimento e partita in rete
## 1. Scopo
Il committente vuole uno sparatutto in prima persona con jetpack e corsa sui muri, multiplayer, leggero, giocabile con tastiera e mouse o con il pad. La parte 1 costruisce la base: **muoversi bene in un'arena di prova, da soli o con altri**.
È finita quando due PC Windows giocano nella stessa arena, tutti i test automatici passano e il committente approva la sensazione di movimento.

Decisioni già prese: Godot 4.8 e GDScript; prima PC Windows, poi console; rete nell'architettura dall'inizio; budget zero; nomi, mappe e grafica originali.

**Convenzioni**
- **[REG]** = valore di partenza regolabile. Tutti i [REG] stanno in un solo file di configurazione; il server impone i propri valori di gioco ai client.
- Le altezze sono dei piedi del giocatore rispetto al suolo di partenza. Tolleranza dei test, dove non indicata: ±5% (±0,1 m sotto i 2 m).
- "Latenza 100 ms" = andata e ritorno (50 ms per verso).

## 2. Requisiti di movimento
**R1. Corpo e visuale**
- Capsula alta 1,8 m, raggio 0,4 m, occhi a 1,65 m; abbassato: 1,0 m [REG]. Visuale verticale limitata a ±89°. Campo visivo orizzontale 100° in 16:9 [REG].
- Supera gradini fino a 0,35 m e pendenze fino a 45° senza saltare [REG]; non sale oltre.

**R2. Corsa, sprint, abbassarsi**
- Corsa 5,0 m/s; sprint 7,5 m/s; abbassato 2,5 m/s [REG]. In diagonale non si va più veloci.
- Da fermo a 5,0 m/s, e viceversa, in massimo 0,15 s [REG].
- Lo sprint vale solo in avanti (entro 45°) e finisce soltanto smettendo di avanzare (comando rilasciato o indietro) o, da tastiera, rilasciando Shift. Ripremere L3 non lo spegne mai (R9). Abbassarsi o scivolare lo sospende: se il comando di scatto è ancora attivo e si avanza, riprende da solo appena ci si rialza.
- Velocità orizzontale massima assoluta 12 m/s; velocità di caduta massima 40 m/s [REG].

**R3. Salto**
- Gravità 20 m/s², spinta iniziale 6,93 m/s: altezza **1,2 m**, tempo in aria in piano circa 0,69 s [REG].
- Salto ancora valido entro 0,1 s dall'uscita da un bordo [REG].
- Un salto premuto fino a 0,1 s prima di atterrare parte all'atterraggio, se quella pressione non ha acceso il jetpack [REG].
- In aria si può correggere la direzione (accelerazione 15 m/s² [REG]), ma il controllo in aria non porta oltre il maggiore tra 7,5 m/s e la velocità di stacco.

**R4. Scivolata**
- **Da terra**: parte premendo "abbassati" in sprint, ad almeno 6,5 m/s [REG]. Senza sprint, o sotto quella velocità, "abbassati" resta accovacciamento.
- **Un tocco basta**: la scivolata si completa anche rilasciando subito. Parte a 10 m/s e scende a 5 m/s in **0,4 s**: circa **3 m** percorsi [REG]. La interrompono solo il salto, un ostacolo o la fine del suolo.
- **Dopo un salto**: premendo "abbassati" in aria la scivolata parte al primo passo a terra se:
  - ci si è staccati da terra (salto o bordo) in sprint o in scivolata, o si è corso su un muro durante il volo; jetpack e salto dal muro non lo annullano;
  - all'atterraggio la velocità orizzontale è almeno 6,5 m/s;
  - il tasto è ancora tenuto, oppure è stato premuto al massimo **0,75 s** prima di atterrare [REG]: vale un tocco in qualsiasi momento di un salto normale (0,69 s). Un tocco più anticipato, possibile solo in voli lunghi, non ha effetto.
- **Subito dopo l'atterraggio**: alle stesse condizioni vale anche una pressione entro **0,1 s** dal contatto, usando la velocità di atterraggio [REG].
- In aria "abbassati" non cambia traiettoria, velocità, altezza del corpo o carburante.
- Ogni pressione vale una sola scivolata: per la successiva bisogna rilasciare e ripremere.
- **Attesa**: nuova scivolata dopo 0,5 s dalla fine della precedente, comunque sia finita [REG]. Se all'atterraggio o alla pressione l'attesa è in corso, la scivolata non parte e non resta in coda: tasto tenuto = accovacciati.
- **Alla fine**: se si avanza con lo sprint attivo si torna a correre da soli, senza ripremere L3. Se il tasto è ancora tenuto si resta abbassati fino al rilascio.
- Saltando durante la scivolata si conserva la velocità orizzontale. Se all'atterraggio sono prenotati salto e scivolata, vince il salto.
- **Nessun vantaggio nuovo**: ogni scivolata parte a 10 m/s, qualunque sia la velocità di arrivo. Restano validi il massimo di 12 m/s, i 27 m senza muro e il vuoto da 28 m non superabile senza muro (R8), anche concatenando salti e scivolate. A terra, ripetendo scivolata e attesa, la velocità media non supera quella dello sprint (7,5 m/s, ±5%).
- Si passa sotto un ostacolo con luce di 1,2 m. Se manca spazio per alzarsi si resta abbassati, senza compenetrazioni.

**R5. Jetpack con carburante**
- Si accende ripremendo e tenendo "salto" in aria. Il carburante pieno dura **1,0 s** di spinta totale [REG].
- Porta la velocità verticale verso +4 m/s, accelerando di 10 m/s² netti; se si sale già più veloci non aggiunge spinta ma consuma [REG].
- Ogni accensione richiede e consuma almeno il 10%, anche con un tocco breve [REG].
- Ricarica solo a terra: inizia dopo 0,4 s e va da 0 a 100% in 2,0 s (pieno dopo 2,4 s) [REG].
- Salto + una spinta continua, accesa tra lo stacco e il punto più alto: altezza tra **4,6 e 5,35 m** (4,8 m accendendo nel punto più alto).
- Limite teorico anche accendendo e spegnendo di continuo: **7,2 m**. Nessuna sequenza di comandi, partendo da terra e senza muri, deve superarlo.
- Il carburante resta sempre tra 0 e 100%; a zero la spinta si ferma.

**R6. Corsa sui muri**
- Aggancio automatico quando si è in aria, piedi ad almeno 0,5 m dal suolo, comando in avanti premuto, almeno 4 m/s lungo il muro e parete verticale (±10°) [REG].
- Velocità 8,0 m/s; durata massima **1,5 s**; circa **12 m** percorsi [REG].
- All'aggancio la velocità verticale va a zero: quota costante per 1,0 s, poi si scivola con 4 m/s² per 0,5 s (circa 0,5 m persi) [REG].
- Il jetpack non si usa e non si ricarica sul muro.
- La stessa parete piana non è riagganciabile prima di toccare terra o un'altra parete. Massimo **3 corse sui muri** senza toccare terra [REG].
- La visuale si inclina di 10° dal lato opposto al muro e torna dritta in 0,2 s [REG].

**R7. Salto dal muro**
- "Salto" durante la corsa sul muro: 6,0 m/s verso l'alto (**+0,9 m**) e 5,0 m/s in direzione opposta al muro, conservando la velocità lungo il muro [REG].
- Per accendere il jetpack dopo il salto dal muro bisogna rilasciare e ripremere.
- Valido anche entro 0,1 s dalla fine del muro [REG].
- Tra due pareti distanti 4 m si passa dall'una all'altra perdendo al massimo 0,4 m di quota.

**R7b. Oscillazione della visuale in sprint**: appena percepibile, serve solo a distinguere la corsa veloce dal passo normale.
- Attiva solo in sprint, a terra e ad almeno 5,5 m/s effettivi [REG]. Nulla da fermi, a velocità normale, abbassati, in scivolata, in aria, sul muro o in pausa.
- Ampiezza massima dal centro: **1,2 cm** in verticale, **0,6 cm** in laterale, **0,2°** di inclinazione laterale [REG]. Nessuna rotazione orizzontale o verticale, nessuna variazione del campo visivo.
- Ritmo regolare: 2,5 oscillazioni verticali al secondo; laterale e inclinazione a metà ritmo [REG]. Nessuna componente casuale o scossa.
- Compare in 0,25 s e svanisce in 0,20 s [REG], senza salti. Dopo la dissolvenza lo scarto è esattamente zero.
- Solo visiva e locale: direzione di mira, comandi, simulazione, posizione inviata e ciò che vedono gli altri sono identici con l'opzione accesa o spenta.
- Dipende dal tempo, non dai fotogrammi: stessa ampiezza e stesso ritmo a 30, 60 e 144 fotogrammi al secondo (±5%).
- Impostazioni: voce "Oscillazione in corsa" acceso/spento, accesa di default, usabile con tastiera, mouse o solo pad. Effetto immediato, scelta conservata dopo il riavvio. File vecchio senza questa voce: accesa, con gli altri valori conservati.

## 3. Arena di prova
**R8. Arena originale, a forme semplici** (60 × 40 m) [REG]

| Elemento | Misura | Come si raggiunge o si supera |
|---|---|---|
| Piattaforma bassa | 1,0 m | solo salto (1,2 m) |
| Piattaforma media | 4,0 m | salto + jetpack (minimo 4,6 m) |
| Piattaforma alta | 8,0 m | dalla media con salto + jetpack (+4,0 m); mai da terra senza muri (limite 7,2 m) |
| Corridoio per i muri | 2 pareti lunghe 16 m, alte 6 m, distanti 4 m | corsa sul muro e passaggio all'altra parete |
| Vuoto tra due piattaforme a 4,0 m | 28 m, con parete laterale continua | jetpack da solo: massimo 27 m; salto + muro + salto dal muro + jetpack: circa 32 m |
| Passaggio basso | luce 1,2 m, lungo 1,0 m [REG] | scivolata (3 m): con il corpo se ne impegnano 1,8 (1,0 + 2 × 0,4), margine 1,2 m. Partendo con il centro del corpo tra 0,5 e 1,5 m dall'ingresso si esce già in piedi, senza restare abbassati; in piedi non si passa |
| Zona coperta | soffitto a 3,0 m | prova degli urti con jetpack |
| Rampe | 30° e 50° | la prima si sale, la seconda no |

- Un test automatico percorre ogni riga e verifica anche i casi che devono fallire.
- Confini invisibili fino a un soffitto a 20 m, sopra il massimo teorico (8 + 7,2 + 3 × 0,9 = 17,9 m). Non si può uscire.
- Chi finisce comunque sotto -10 m ricompare entro 1 s, fermo e con carburante pieno.
- Almeno 8 punti di partenza, distanti almeno 2 m tra loro.

## 4. Comandi, menu e HUD
**R9. Comandi**: tutte le azioni funzionano con entrambi i sistemi; si passa dall'uno all'altro senza riavviare.

| Azione | Tastiera e mouse | Pad Xbox / PlayStation |
|---|---|---|
| Muoversi | W A S D | levetta sinistra |
| Guardare | mouse | levetta destra |
| Sprint | Shift sinistro (tenere) | pressione levetta sinistra, L3 (basta un tocco; ripremendo resta attivo) |
| Salto, jetpack (in aria, tenere), salto dal muro | Spazio | A / Croce |
| Abbassarsi (senza sprint) | Ctrl sinistro (tenere) | B / Cerchio (tenere) |
| Scivolare (in sprint, o in aria dopo uno sprint) | Ctrl sinistro (basta un tocco) | B / Cerchio (basta un tocco) |
| Menu di pausa | Esc | Menu / Options |
| Menu: scegli, conferma, indietro | mouse o frecce, Invio, Esc | croce direzionale, A / Croce, B / Cerchio |

- Zona morta delle levette 0,15 di partenza [REG], regolabile per ciascuna levetta (parte 2, R29 e R33): a levetta ferma entro la zona morta non c'è deriva. La velocità segue l'inclinazione della levetta.
- Lo sprint del pad resta attivo durante salto, scivolata e accovacciamento; si spegne quando la levetta resta non in avanti (rilasciata o solo di lato) per più di **0,25 s** [REG], così una curva stretta o un'incertezza non lo annullano; subito (entro 2 passi) se va indietro (oltre 115° dall'avanti [REG]), in pausa o scollegando il pad. Nel frattempo, senza avanzare, la velocità è quella normale (R2). L3 può solo accenderlo, mai spegnerlo: premuto a raffica, a terra, in aria, sul muro o in scivolata, non cambia nulla se è già attivo. L3 premuto fino a **0,25 s** [REG] prima di spingere la levetta in avanti vale lo stesso; a levetta ferma più a lungo non ha effetto. Per ripartire dopo essersi fermati si ripreme L3.
- Scollegando il pad i suoi comandi si azzerano entro 0,1 s e tastiera e mouse continuano a funzionare.

**R10. Menu minimo**, in italiano: Gioca da solo, Ospita, Entra (campo IP e pulsante), Impostazioni, Esci.
- Impostazioni: sensibilità mouse da 0,1 a 10; quelle del pad stanno nella schermata "Controller" (parte 2, R33); "Mostra FPS" (R11b) e "Oscillazione in corsa" (R7b); restano salvate dopo il riavvio. File mancante o rovinato: valori predefiniti, nessun blocco.
- Tutto raggiungibile con il solo pad, tranne la digitazione dell'IP, che può richiedere la tastiera.
- IP non valido: messaggio immediato. Host irraggiungibile: messaggio entro 5 s [REG] e ritorno al menu.
- Dalla pausa: Riprendi, Impostazioni, Torna al menu. In rete la partita non si ferma, ma il giocatore in pausa non riceve comandi.

**R11. HUD minimo**: barra del carburante (0-100%) e velocità orizzontale in m/s con un decimale. Valori uguali a quelli della simulazione locale, con ritardo massimo di un fotogramma. Leggibile a 1280×720 e 1920×1080.

**R11b. Contatore dei fotogrammi al secondo (FPS)**: visibile durante la partita, acceso di default.
- In alto a destra, numero intero seguito da "FPS"; non copre né tocca altri elementi dell'HUD o dei menu. Leggibile a 1280×720 e 1920×1080, su sfondo chiaro e scuro.
- Si aggiorna ogni 0,5 s (±0,1 s). Mostra i fotogrammi realmente disegnati, non i passi di simulazione: a ritmo stabile, scarto massimo ±2 FPS o ±5% (vale il maggiore) rispetto a un conteggio indipendente sullo stesso intervallo.
- Impostazioni: voce "Mostra FPS" acceso/spento, usabile con tastiera, mouse o solo pad; effetto immediato, scelta conservata dopo il riavvio. File delle impostazioni vecchio, senza questa voce: acceso, con gli altri valori conservati.
- Solo visualizzazione locale: nessun effetto su simulazione e rete; da sola non richiede una nuova versione di rete.
- Il valore può essere limitato dalla frequenza del monitor (sincronizzazione verticale): per esempio circa 60 FPS su un monitor a 60 Hz. Questa parte non cambia quel limite.

## 5. Requisiti di rete
**R12. Una sola logica**: "Gioca da solo" usa le stesse regole e lo stesso codice di movimento della partita in rete, con un server locale non raggiungibile da altri.

**R13. Ospitare ed entrare**
- Un giocatore ospita e gioca; nessun server a pagamento. Da 2 a **8 giocatori**, host compreso [REG]. Porta UDP 24567 [REG].
- In rete locale si entra in partita entro 3 s dalla conferma. Si può entrare a partita iniziata.
- Il menu "Ospita" mostra gli indirizzi locali e la porta. Se la porta è occupata lo dice e torna al menu.
- Versioni diverse del gioco non si collegano e ricevono un messaggio chiaro. Ogni modifica alle regole di movimento aumenta la versione di rete: con la scivolata da 0,4 s (R4) e il passaggio basso accorciato (R8) passa da 3 a **4**; le versioni già consegnate non entrano più, né come client né come host, e tutti devono aggiornare.
- Limite noto: da case diverse può servire aprire la porta sul router; con alcuni operatori non basta. Va detto nel menu.

**R14. Server autorevole**
- I client inviano solo comandi, mai posizione, velocità o carburante. Decide il server, a 60 passi al secondo; aggiornamenti ai client 30 volte al secondo [REG].
- Il giocatore locale risponde subito ai propri comandi, entro 1 passo di simulazione (17 ms), senza attendere il server.
- I giocatori remoti sono sagome umanoidi provvisorie (testa, busto, arti), con direzione e stato visibili: a terra, abbassato o in scivolata, jetpack, muro.
- Nella parte 1 i giocatori non si urtano tra loro.

**R15. Qualità con rete imperfetta**: latenza 100 ms, variazione ±10 ms, perdita 2%, 4 giocatori, 5 minuti di movimento misto [REG]
- Nessuna disconnessione e nessuno stato bloccato.
- Correzione della posizione locale: massimo 0,10 m nel 95% dei casi, mai oltre 0,50 m.
- Giocatori remoti mostrati con 100 ms di ritardo voluto; scarto massimo 0,15 m nel 95% dei casi rispetto alla posizione del server in quell'istante.
- Rilasciati i comandi (il client continua a inviarli neutri), client e server coincidono entro 0,01 m e 1% di carburante: (a) da 1 s in poi, a parità di comando elaborato; (b) nello stesso istante, appena entrambi sono fermi a terra con carburante pieno, condizione da raggiungere entro 5 s dal rilascio e da mantenere. Nel frattempo valgono i limiti di correzione qui sopra.
- Traffico massimo 256 kbit/s per client in ciascuna direzione.
- Prova di resistenza a 200 ms e 5%: la partita resta collegata, senza limiti sulla precisione.

**R16. Leggerezza**
- Obiettivo: 60 fotogrammi al secondo a 1280×720, dettagli bassi, su portatile con grafica integrata tipo Intel UHD 620 e 8 GB di RAM [REG]. Va confermato su un PC reale.
- Memoria sotto 1 GB; pacchetto Windows sotto 200 MB; simulazione server con 8 giocatori sotto 4 ms in media per passo sulla macchina di test [REG].

**R17. Prove senza schermo**: server, client e simulazione si avviano senza finestra, con comandi registrati, rete disturbata simulata ed esito leggibile da programma (0 = passato). Stessi comandi sullo stesso sistema = stesso risultato entro 0,001 m. A ogni sviluppo si ripetono **tutti** i test, vecchi e nuovi.

## 6. Casi limite da coprire
| Caso | Comportamento atteso |
|---|---|
| Angolo interno durante la corsa sul muro | si stacca o passa all'altra parete se valida; mai incastrato né dentro il muro |
| Angolo esterno o muro che finisce | si stacca con la velocità che aveva; 0,1 s per saltare |
| Soffitto con salto o jetpack | la salita si ferma, niente attraversamento o aggancio; il jetpack acceso consuma |
| Urto frontale con un muro | nessun aggancio se lungo il muro si va sotto 4 m/s |
| Terra e muro insieme | vince la terra |
| Muri in sequenza | la quarta corsa senza toccare terra non parte |
| Velocità alta contro spigoli o pareti sottili (0,2 m) | nessun attraversamento a 12 m/s in orizzontale e 40 m/s in caduta |
| PC lento (20 fotogrammi al secondo) | stesse altezze e distanze entro le tolleranze |
| L3 premuto a raffica avanzando (a terra, in aria, sul muro, in scivolata) | lo sprint resta attivo a ogni pressione, senza cali di velocità né interruzioni dell'oscillazione dovuti a L3 |
| Levetta rilasciata o di lato per più di 0,25 s, o indietro, anche in aria, poi di nuovo avanti | velocità normale finché non si ripreme L3 |
| Curva in corsa con la levetta tutta di lato per meno di 0,25 s | tornando avanti lo sprint riprende da solo |
| Cerchio premuto in aria dopo un salto da fermo o a velocità normale | nessuna scivolata; se tenuto, accovacciati all'atterraggio |
| Salto in sprint, ma atterraggio sotto 6,5 m/s (urto, frenata) | nessuna scivolata; se tenuto, accovacciati |
| Cerchio in aria, poi aggancio a un muro | la corsa sul muro non cambia; la pressione vale all'atterraggio se tenuta o entro 0,75 s |
| Cerchio tenuto da prima del salto e già usato per scivolare | nessuna seconda scivolata; accovacciati all'atterraggio |
| Scivolata che finisce sotto un passaggio basso, tasto rilasciato | abbassati finché manca spazio, poi lo sprint riprende se si avanza |
| Scivolata contro un ostacolo o oltre un bordo | finisce subito; l'attesa di 0,5 s parte da lì |
| Comando di scivolata con rete imperfetta (R15) | un tocco breve non va perso né vale due scivolate; client e server concordano entro i limiti di R15 |
| Sprint contro un muro, senza avanzare | nessuna oscillazione della visuale |
| Finestra che perde il fuoco | comandi azzerati, nessun tasto resta premuto |
| Client che esce o crolla | uscita volontaria: sparisce entro 1 s; caduta: entro 5 s; gli altri continuano |
| Comandi assenti per 250 ms | il server li considera rilasciati fino al ritorno |
| Comandi inviati a meno di 60 al secondo, o a tratti | il tempo del giocatore non resta mai indietro di oltre 250 ms (15 passi) in totale rispetto al server, dal primo comando eseguito: i passi oltre il limite li esegue il server con comandi rilasciati, e i comandi arrivati dopo per quei passi si scartano. Inviando 1 comando ogni 100 o 240 ms, un salto dura al massimo 0,25 s più del normale. Client regolare a 200 ms ± 20 ms e perdita 5%, 5 minuti simulati: nessun passo imposto |
| Host che esce o crolla | i client tornano al menu entro 5 s con un messaggio; nessun passaggio di host |
| Rientro dopo una caduta | possibile subito, come nuovo giocatore |
| Server pieno | il nono riceve "Partita piena" entro 3 s; gli altri non ne risentono |
| Comandi falsi: valori enormi, non numerici, incompleti | scartati o limitati, il server non si blocca; mai oltre le velocità previste |
| Troppi comandi, ripetuti o vecchi | nessun vantaggio di velocità o carburante; abuso continuo per 2 s: espulsione [REG] |
| Client che dichiara posizione o carburante, o comanda un altro giocatore | ignorato |

## 7. Fuori ambito
Armi, danni, vita, bot, punteggi, modalità, squadre; modelli e animazioni definitivi; audio e musica; mappe definitive; versioni console; ricerca partite, account, amici, chat; server dedicati; passaggio di host; rimappatura dei tasti; Linux e Mac come prodotti (i test possono girare su Linux).

Da sapere per dopo: le console richiedono l'approvazione di Sony e Microsoft. Gli strumenti gratuiti di Godot per PS5 e Xbox Series sono annunciati per il 2027 (vedi proposta tecnica).

## 8. Chi verifica cosa
**In automatico**: numeri di movimento e oscillazione della visuale (R1-R7b), percorsi dell'arena (R8), logica di comandi, menu e HUD con input simulati (R9-R11), rete, errori e comandi falsi (R12-R15), tempi della simulazione e dimensione del pacchetto (R16), ripetibilità (R17), casi limite.

**Su un PC Windows reale**: fluidità e memoria, pad fisico, avviso del firewall di Windows, partita tra due PC in casa e tra due case.

**Solo il committente può giudicare**
- Se il movimento è divertente e ricorda il genere che ama: velocità, peso, durata del jetpack.
- Se la corsa sui muri si aggancia quando se lo aspetta e l'inclinazione della visuale non dà fastidio.
- Se la scivolata, anche dopo un salto, parte quando se lo aspetta.
- Se l'oscillazione in sprint si percepisce appena, senza dare fastidio.
- Se la mira con mouse e pad è naturale e l'HUD si legge bene.
- Se gli altri giocatori sembrano fluidi. La sagoma provvisoria non va giudicata per la bellezza.

## 9. Domande per il committente
Nessuna blocca i lavori: senza risposta si procede con il consiglio.

1. **Qual è il PC meno potente su cui deve girare?** Consigliato: portatile con grafica integrata e 8 GB di RAM (R16). Se ne hai uno, dicci il modello: sarà il PC di prova.
2. **Quanti giocatori per partita all'inizio?** Consigliato: fino a 8, cioè 4 contro 4 in futuro.
3. **Con chi proverai il multiplayer: stessa casa o case diverse?** Consigliato: prima stessa casa. Da case diverse può servire una modifica al router.
4. **Quale pad hai: Xbox o PlayStation?** Consigliato: iniziare le prove da quello che possiedi; i comandi sono previsti per entrambi.

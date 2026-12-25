# Progetto FPS

Base di uno sparatutto in prima persona con jetpack e corsa sui muri: un'arena di prova da percorrere da soli o in rete, fino a 8 giocatori. Nome provvisorio. Requisiti in `docs/requisiti-parte-1.md`, struttura del codice in `docs/architettura.md`.

## Avviare
- **Windows**: apri `build/windows/ProgettoFPS.exe` (si crea con `./build_windows.sh`). Il file non è firmato, quindi Windows può mostrare un avviso al primo avvio.
- **Dall'editor**: apri la cartella con Godot 4.8 e premi F5.

## Comandi
| Azione | Tastiera e mouse | Pad |
|---|---|---|
| Muoversi, guardare | W A S D, mouse | levetta sinistra, levetta destra |
| Sprint | Shift sinistro (tenere) | L3 (attiva) |
| Salto; in aria, ripremuto e tenuto: jetpack; sul muro: salto dal muro | Spazio | A / Croce |
| Abbassarsi; in sprint: scivolata | Ctrl sinistro (tenere) | B / Cerchio (tenere) |
| Pausa | Esc | Menu / Options |

La corsa sui muri parte da sola: salta accanto a una parete tenendo premuto avanti. Le pareti pensate per correrci sono verde acqua.

## Giocare in rete
1. Chi ospita sceglie **Ospita**, comunica uno degli indirizzi mostrati e preme **Avvia partita**. Se Windows chiede il permesso per la rete, va accettato.
2. Gli altri scelgono **Entra**, scrivono l'indirizzo e confermano.

Da case diverse può servire aprire la porta **UDP 24567** sul router di chi ospita e dare agli altri l'indirizzo pubblico; con alcuni operatori non basta. Se chi ospita esce, la partita finisce. Tutti devono avere la stessa versione.

## Prove
```
./run_tests.sh            # tutte: circa 6 minuti
./run_tests.sh rapida     # senza le due prove di rete lunghe: circa 40 secondi
./run_tests.sh movimento  # una o più suite; "movimento:r5" filtra per nome
```
Codice di uscita 0 se tutto passa, 1 altrimenti. Suite: `movimento`, `arena`, `comandi`, `interfaccia`, `rete` (tempo simulato), `processi` (processi separati), `prestazioni`, `qualita` (R15, 5 minuti reali), `resistenza` (200 ms e 5%, 1 minuto). Servono Linux e Godot 4.8, indicato con la variabile `GODOT` se non è nel PATH.

Schermate per il controllo visivo:
```
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 -s tests/shots.gd -- /tmp/shots
```

## Regolare le sensazioni di gioco
Tutti i valori (velocità, salto, jetpack, muri, rete, sensibilità) stanno in `config/game_config.gd`. In rete valgono quelli di chi ospita. Dopo una modifica vanno rilanciate le prove: alcune verificano proprio quei numeri.

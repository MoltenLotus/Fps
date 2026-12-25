extends TestSuite
## R15, prova di resistenza in tempo reale: 200 ms e perdita del 5%, processi separati.


func test_r15_200ms_5_percento() -> void:
	var q := await Quality.run(self, 60.0, 200.0, 10.0, 0.05)
	for i in 4:
		check(q.clients[i] != null, "client %d arriva in fondo" % i)
		if q.clients[i] != null:
			note("client %d: correzione 95%% %.3f m, max %.3f m" % [i, q.clients[i].corr95, q.clients[i].corr_max])

# Notas para la sustentación — Parte I (P1 a P6)

No entran al informe. Para cada punto: la idea en una frase, el dato que hay que recordar y la pregunta que probablemente hará el profe.

## P1 — Banco polifásico
- **(a) La idea:** la ecuación de la norma (FIFO → ventana C → sumas Y → matriz M) es lo mismo que filtrar con 32 filtros y quedarse con 1 de cada 32 salidas. Se demuestra metiendo i = k + 64j: el coseno cambia de signo cada 64 muestras, y ese (−1)^j pasa al filtro: h[i] = (−1)^⌊i/64⌋ C[i].
- **Costo:** directo, 32 filtros × 512 coeficientes / 32 muestras = 512 mult/muestra. Polifásico, (512 + 32·64)/32 = 80. 6.4 veces menos, porque no se calculan las salidas que el diezmado tiraría y las 64 sumas Y se comparten entre las 32 bandas.
- **(c) ¿Por qué "casi" perfecta?** Pseudo-QMF: el alias entre bandas vecinas se cancela en la síntesis, pero solo aproximadamente. Dato: SNR de reconstrucción de 84 a 96 dB, retardo de 481 muestras.
- **Pregunta probable:** "¿por qué la fuga es mayor a 5 kHz que a 1 kHz?" → porque 5 kHz está a 177 Hz de una frontera entre bandas (zona de transición) y 1 kHz a 311 Hz.

## P2 — Modelo psicoacústico
- **Particiones y no subbandas:** una subbanda mide 689 Hz y la banda crítica en graves ~100 Hz. Las particiones (~1/3 Bark) siguen la resolución del oído.
- **c ≈ 0 para un tono:** amplitud constante y fase lineal → la predicción lineal acierta → numerador 0. Fase aleatoria → c = |sin(θ/2)|, media 2/π ≈ 0.64.
- **Hallazgo:** con las FFT cortas que usa la norma, un tono de 1 kHz da c = 0.795, no 0. El salto entre FFT cortas hace que la fase no se prediga bien si el tono no cae en el centro de una línea. Con FFT largas consecutivas, c = 0.0001.
- **29 y 6 dB (Hellman):** el tono enmascara mal al ruido (el ruido tiene que estar 29 dB abajo); el ruido enmascara bien al tono (basta 6 dB).
- **PE > 1800:** dispara la secuencia inicio → cortas → parada. En las castañuelas: 15 golpes → 15 ventanas de inicio.

## P3 — MDCT
- **(a) TDAC en una línea:** la IMDCT devuelve la señal más su reflejo (con − en la mitad izquierda y + en la derecha). Al solapar dos bloques, los reflejos tienen signos opuestos y se cancelan si la ventana es simétrica; la señal sale entera si w²[n] + w²[n+N] = 1.
- **(b) Ventanas distintas:** la misma cuenta con w_a a la izquierda y w_b a la derecha da la ecuación (8). Solo involucra la cola de una y la cabeza de la otra, por eso inicio y parada pueden ser asimétricas.
- **¿Por qué la ventana de inicio?** La cola de la larga (seno de 18 muestras) no es complementaria con la cabeza de la corta (sube en 6). Error 0.41 sin inicio, 4e-16 con inicio.
- **(c) Inversión de signo:** tras diezmar, las subbandas impares quedan con el espectro al revés; multiplicar por (−1)^n lo endereza. Prueba: un tono de 800 Hz cae en la línea 21 (correcta) con la inversión y en la 33 (espejo) sin ella.
- **(d) Mariposas:** cs² + ca² = 1 → es una rotación; la inversa es la transpuesta (mismos coeficientes, signos cruzados opuestos). No cambia la energía.
- **(f) Pre-eco:** con conmutación, el error antes del golpe baja una mediana de 3.1 dB (12 de 15 golpes). No desaparece: la mitad izquierda de la ventana de inicio sigue siendo larga.

## P4 — Cuantificación
- **(a) Potencia 3/4:** el paso efectivo crece como |xr|^(1/4): más error absoluto en valores grandes, menos error relativo.
- **El −0.0946:** pone el umbral 0→1 exactamente en el punto medio de los niveles reconstruidos 0 y 1 (0.5^(3/4) = 0.5946). **Ojo, el resultado no es el que sugiere el enunciado:** solo baja el ECM si casi todo está en el primer intervalo (laplaciana angosta, −0.4 dB). Para niveles ≥ 1 el umbral queda 7–9 % por encima del punto medio y el ECM sube (+0.19 dB en gránulos reales). Defenderlo así es más fuerte que repetir el enunciado.
- **(b)** Búsqueda binaria: 9.5 pruebas; lineal: 76.3.
- **(c)** Bandas fuera de la máscara: de 2.7 a 0.1 por gránulo. Coincide con dist10 en los 10 campos de 31 gránulos.
- **(d) Huffman:** óptimo para SU distribución (H ≤ L < H + 1). Las tablas MP3 son fijas → eficiencia 0.888; un Huffman a medida ahorraría 10.5 %.
- **(e) scfsi:** dist10 nunca lo activa (bug de índices). Con la regla correcta, en la música: 547 de 576 tramas, ahorro estimado de 2.6 % del flujo a 64 kbit/s.
- **(f) Reserva:** se llena en tramas tranquilas y se gasta en los golpes. Máximo 511 bytes = 4088 bits (main_data_begin de 9 bits). La tasa no cambia porque cada trama sigue midiendo 144R/fs bytes.
- **Pregunta probable:** "en la figura, ¿la reserva pasa el máximo?" → no: dentro de una trama puede pasarlo un momento; el límite rige al inicio de cada trama y el relleno la recorta.

## P5 — Flujo
- **Padding:** 144·64000/44100 = 208.98 bytes → se alternan tramas de 208 y 209.
- **CRC:** cubre cabecera y side info, NO los datos principales → un error de bit en los datos no se detecta.
- **Reserva y errores:** como una trama empieza hasta 421 bytes antes, dañar la trama 384 estropea las tramas 385 y 386.
- **(c) ffmpeg 9.1:** 0 mensajes de error; su salida coincide con la nuestra con SNR de 112–122 dB. No es infinita porque ffmpeg usa otra aritmética para la IMDCT.
- **(d) ¿Por qué el error suena agudo?** Un bit cambiado desincroniza el Huffman hasta el final del gránulo, y las líneas que vienen después son las de alta frecuencia. Centroide del error: 7.8 kHz.
- **(d) Cómo debería sonar:** 10⁻⁵ → un chasquido corto (~40 ms) cerca de una vez por segundo, la mayoría tapado por la música. 10⁻⁴ → unos 7 por segundo, crepitación casi continua. **Escucha los dos WAV antes de la sustentación** (`datos/resultados/P5_flujo/musica_densa_128_BER*.wav`): te lo van a preguntar.

## P6 — Evaluación
- **¿Por qué la SNR es mala métrica?** Mide el parecido de la forma de onda; el códec no busca eso, busca esconder el ruido bajo la máscara. Ejemplo propio: el tono tiene 55 dB de SNR a 64 kbit/s y la peor NMR (+9.1 dB).
- **Artefactos → bloque:** corte de banda → lazo interno; birdies → cuantificador; pre-eco → ventana larga de la MDCT.
- **LAME:** filtra a ~19.5 kHz, usa scfsi, scalefac_scale y preflag, y tiene su propio modelo. La NMR medida con NUESTRO modelo nos favorece; por eso la prueba de escucha sería la que decide.
- **(d) Si preguntan por la prueba de escucha, la respuesta honesta:** se preparó completa (2 fragmentos, 6 condiciones, referencia oculta y ancla de 3.5 kHz), pero las corridas registradas no pasaron el criterio de descarte de la norma (la referencia oculta debía recibir ~100 y recibió 57 en promedio), así que no se reportaron. Además se probó predecir el resultado con la NMR y no sirve: el ancla sale con la misma NMR que el códec a 64 kbit/s, porque la NMR mide el ruido que se agrega y no lo que se quita.
- **(f)** El 81 % del codificador son el modelo y los lazos, que el decodificador no necesita → en el ESP32 decodificar cuesta 3.9 ms por trama de 26 ms.

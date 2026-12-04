## Problema 6 – Tasa, distorsión, calidad y complejidad

**Scripts** (`p6_calidad/`, en este orden):
1. `p6a_tasas`: codifica y decodifica todo. Es el paso lento.
2. `p6b_metricas`.
3. `p6c_espectrogramas`.
4. `p6e_comparacion_lame`.
5. `p6d_escucha_preparar`, luego `p6d_escucha_gui('Nombre')` (una vez por oyente; versión con ventana, mismo CSV que `p6d_escucha_prueba`) y al final `p6d_escucha_analisis`.
6. `p6f_perfilado`.

**Funciones nuevas** (`funciones/P6_calidad/`):
- `mt417_snr_seg`: SNR global y segmentada.
- `mt417_analizar_xr`: el error llevado a la MDCT con los bloques del original.
- `mt417_nmr`: ruido por banda frente al xmin, igual que `calc_noise` de dist10.
- `mt417_espectrograma`: STFT con Hann 1024/256.
- `mt417_alinear`: retardo por correlación.
- `mt417_fir_pasabajo`: el ancla de 3.5 kHz.

**Referencia LAME** (`datos/referencias/ref_lame/`): 12 MP3 CBR mono a calidad 2, generados con lameenc 1.9.0 a partir de mis tres señales (ver `fuentes_ref_lame.txt`). Se decodifican con **mi** decodificador.

### Resultados

Corridas en Octave el 13/11 con mis señales. Falta repetirlas en mi MATLAB.

**6(a)** (12 archivos, 0 errores de decodificación):
- La compresión es la misma para las tres señales: 11.0:1 a 64 kbit/s, 7.3:1 a 96, 5.5:1 a 128 y 3.7:1 a 192.
- La tasa efectiva (bits divididos por la duración de las tramas) coincide con la nominal: diferencia de 0.004 %.
- Si en cambio se divide por la duración del audio original, la tasa sube entre 0.3 % y 1.9 %. La diferencia son las tramas de relleno que vacían el retardo, y pesa más en el tono, que dura 2 s.

**6(b):**

| Señal | kbit/s | SNR (dB) | SNR seg. (dB) | NMR media (dB) | Bandas con NMR > 0 |
|---|---|---|---|---|---|
| tono_1k | 64 / 96 / 128 / 192 | 54.7 / 65.8 / 73.1 / 79.0 | 35 (tope) | 9.1 / −2.8 / −3.8 / −5.7 | 61.9 / 4.8 / 2.9 / 1.4 % |
| transitorios | 64 / 96 / 128 / 192 | 11.7 / 19.9 / 25.4 / 34.2 | 10.1 / 18.3 / 23.7 / 31.3 | 3.7 / −2.9 / −6.0 / −11.4 | 74.4 / 2.8 / 2.2 / 0.8 % |
| musica_densa | 64 / 96 / 128 / 192 | 14.4 / 24.0 / 29.7 / 37.9 | 15.7 / 25.1 / 30.6 / 34.8 | −0.3 / −5.6 / −9.2 / −16.4 | 32.5 / 3.6 / 0.9 / 0.2 % |

- Las tres métricas mejoran al subir la tasa.
- A 64 kbit/s el ruido queda por encima de la máscara (NMR > 0) en las castañuelas.
- Desde 96 kbit/s la NMR es negativa en las tres señales, aunque la SNR de las castañuelas apenas llega a 20 dB.

**6(c)** a 64 kbit/s:
- **Corte de banda:** 15.0 kHz en transitorios y 15.5 kHz en música; la original llega a 22 kHz.
- **Huecos:** 1.2 % y 1.7 % de las celdas activas.
- **Pre-eco:** en el golpe más fuerte (t = 2.839 s), el error de los 10 ms previos supera en 21.3 dB a la señal que había ahí.

**6(e)** frente a LAME. Mismo decodificador y misma máscara; retardo de LAME = 1105 muestras.

| Señal, 64 kbit/s | SNR propio / LAME | NMR propio / LAME | Ancho de banda propio / LAME |
|---|---|---|---|
| transitorios | 11.7 / 17.3 dB | 3.7 / 7.4 dB | 15.0 / 15.5 kHz |
| musica_densa | 14.4 / 16.8 dB | −0.3 / −0.1 dB | 15.5 / 15.8 kHz |

- **A 64 kbit/s,** LAME tiene más SNR, mientras que la NMR medida con mi máscara favorece a mi códec.
- **Desde 96 kbit/s,** mi códec tiene más SNR en música (24.0 / 29.7 / 37.9 frente a 20.1 / 22.7 / 29.2 dB) y menor NMR. LAME corta en unos 19–19.6 kHz; mi códec, casi en la banda completa.
- **Herramientas a 128 kbit/s:** LAME usa scfsi en el 8–40 % de las tramas, scalefac_scale en el 11–35 % de los gránulos y preflag en el 21–38 %. Mi códec, como dist10, no usa scfsi ni scalefac_scale.
- **Tono con LAME:** la SNR queda fija en 26–30.5 dB en todas las tasas. No lo verifiqué: puede ser una diferencia de nivel o de fase de LAME con el tono puro, no necesariamente ruido de codificación.

**6(d):** los estímulos están listos (2 fragmentos × 6 condiciones; el ancla está 65–68 dB por debajo sobre 4.5 kHz). **Faltan los oyentes.**

**6(f)** (Octave, no representativo):
- Factor de tiempo real del codificador: 9.2. Del decodificador: 2.8.
- Los lazos son el 77 % del codificador. El modelo psicoacústico más los lazos suman el 84 %.
- **Hay que correrlo en MATLAB.**

### Dudas y decisiones

- **NMR:** se mide con mi propio modelo psicoacústico, el mismo que guía al codificador. Por eso favorece a mi códec frente a LAME. La prueba de escucha decide.
- **Retardo del tono en LAME:** la correlación de un tono puro no fija el retardo, así que uso la mediana del retardo medido en transitorios y en música.
- **6(d):** necesito al menos 5 oyentes con audífonos; los scripts ya están listos. PEAQ no está implementado (es opcional).
- **6(f):** los tiempos de Octave no sirven para el informe; hay que correrlo en mi MATLAB. En Octave, los lazos se llevan el 77 % del tiempo del codificador y el modelo psicoacústico el 7 %. El decodificador fue 3.3 veces más rápido que el codificador.

### Para sustentar

- **6(a):** compresión = 705.6 kbit/s / R. La tasa efectiva coincide con la nominal porque cada trama mide 144R/fs bytes; la reserva de bits reparte los bits entre tramas sin cambiar el total.
- **6(b):**
  - La SNR mide el parecido de la forma de onda. El códec no busca eso: reparte el ruido para que quede bajo la máscara (NMR < 0 dB).
  - Una SNR baja puede sonar bien.
  - El pre-eco tiene poca energía, así que casi no baja la SNR, pero se oye mucho.
- **6(c):**
  - **Corte de banda:** lo produce el lazo interno. Con un global_gain alto, las líneas altas cuantifican a cero y quedan en rzero.
  - **Huecos (birdies):** los produce el cuantificador. Los valores cercanos a medio paso de cuantificación aparecen y desaparecen de un gránulo a otro.
  - **Pre-eco:** lo produce la ventana larga de la MDCT; la conmutación lo reduce (3(f)).
- **6(e):** LAME usa scfsi y scalefac_scale, tiene un modelo psicoacústico propio, un paso bajo que depende de la tasa y moldea el ruido de forma más fina. dist10 y mi códec no usan esas herramientas.
- **6(f):**
  - El decodificador no ejecuta el modelo ni los lazos.
  - En el ESP32, un decodificador en punto fijo (Helix) necesita pocos ms por cada gránulo de 13 ms, así que reproducir MP3 es viable. Codificar en tiempo real no.

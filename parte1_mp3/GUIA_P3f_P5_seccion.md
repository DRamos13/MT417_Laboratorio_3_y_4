## Problema 3(f) – Pre-eco con cuantificación real

**Script:** `p3_mdct/p3f_preeco_real.m`

**Qué y por qué.** Codifiqué las castañuelas a 64 kbit/s y medí la energía del error en los 10 ms previos a cada ataque, en cuatro casos:

| Caso | Bloques | Modelo psicoacústico | Reserva |
|---|---|---|---|
| A | solo largos | adelantado 1 gránulo | no |
| B | conmutación por PE | sin adelanto (como `p3f0`) | no |
| **C** | conmutación por PE | adelantado 1 gránulo | no |
| D | igual que C | adelantado 1 gránulo | sí |

La comparación principal es **A frente a C**: misma alineación y los mismos bits por gránulo.

El ruido de cuantificación se reparte en toda la ventana del bloque: 1152 muestras (26 ms) en un bloque largo y 384 (8.7 ms) en uno corto. Antes de un golpe hay casi silencio y el preenmascaramiento dura solo unos ms. Por eso, con bloques largos, el ruido se oye antes del golpe.

**Cómo** (todo con mis funciones de P1–P4):
- `mt417_codificar_cadena` (nueva) recorre la señal gránulo a gránulo:
  1. modelo psicoacústico: `ratio_l` de `mt417_umbral` y `ratio_s` de `mt417_umbral_corto` (nueva);
  2. PE y tipo de bloque (`mt417_conmutacion`; en A se fuerza el tipo 0). El bloque MDCT del gránulo g usa el modelo calculado con las muestras del gránulo g + 1 (`cfg.adelanto = 1`), porque el banco polifásico y la MDCT retrasan la señal;
  3. polifásico → MDCT → mariposas;
  4. `xmin = mt417_calc_xmin(...)`, que cierra el pendiente de 2(d).
- `mt417_codificar_senal` aplica los lazos del P4. En A, B y C **no hay reserva**: `max_bits = mean_bits` ≈ 752 bits por gránulo, el mismo presupuesto en los tres casos. D es solo de contraste.
- `mt417_reconstruir_granulos` (nueva) aplica la ec. (10) → mariposas inversas → IMDCT → síntesis.
- La salida se alinea con un retardo de 1057 muestras.
- Ataques (`mt417_detectar_ataques`, nueva): mismo criterio de envolvente que `p3f0`, adelantado al primer |x| que supera el umbral.

**Resultados** (Octave, 13/11, con mis castañuelas; 768 gránulos):
- Sin cuantificar, la cadena reconstruye con una SNR de 84.5 dB en los tres casos.
- Bits medios por gránulo: A 705, B 706, C 706 y D 749 (presupuesto de 751.9). La SNR global queda entre 10.7 y 11.7 dB.
- 15 ataques, los mismos 15 golpes que encontró el P2.
- Energía del error en los 10 ms previos a cada ataque, comparada con A:

| Caso | Mediana A − caso | Ataques que mejoran (> 0.5 dB) |
|---|---|---|
| B (sin adelanto) | 2.0 dB | 12 de 15 |
| **C (con adelanto)** | **3.1 dB** | **12 de 15** |
| D (C + reserva) | 3.6 dB | 13 de 15 |

- Mejoras grandes en algunos golpes: 15.1 dB en t = 2.17 s, 8.6 dB en 6.73 s y 6.8 dB en 0.88 s.
- En 3 golpes C empeora un poco (−0.4 a −1.9 dB).
- Aun con C, el error previo queda por encima de la señal en esa ventana (mediana +22 dB). La ventana de inicio sigue siendo larga en su mitad izquierda; las cortas solo cubren los últimos ~4 ms.

**Dudas y decisiones:**
- **Adelanto de un gránulo.** Sin adelanto (B, la alineación de mi `p3f0`), la PE alta aparece un gránulo después del ataque y la ventana corta llega tarde. En la prueba con audio de prueba, B solo mejoró en algunos ataques y C en la mayoría. dist10 también desplaza un gránulo la decisión. Hay que confirmarlo con mis castañuelas.
- `mt417_umbral_corto` usa la dispersión y `norm` de la tabla corta. dist10, por error, usa los de la tabla larga.
- Cambio en una función mía: `mt417_impredictibilidad` ahora también devuelve `info.energia_s` (las FFT cortas). No cambia nada de lo anterior.

**Para sustentar:**
- Ventana larga = 26 ms y corta = 8.7 ms.
- La PE alta detecta el ataque: el bloque pasa a inicio y luego a cortas.
- Con los mismos bits, el ruido queda pegado al golpe y el pre-eco baja.
- El costo es peor resolución en frecuencia y más información lateral.

---

## Problema 5 – Formateo del flujo y decodificador

**Scripts** (en `p5_flujo/`, en orden): `p5a_formato_flujo`, `p5b_decodificador`, `p5c_interoperabilidad`, `p5d_errores_bit`.

**Funciones** (`funciones/P5_flujo/`):
- `mt417_codificar_senal`: lazos y reserva; opciones `reserva` y `crc`.
- `mt417_escribir_mp3`: cabecera, CRC-16 opcional, side info y datos principales con `main_data_begin`.
- `mt417_decodificar_mp3`: decodificador. El final usa mi cadena: `mt417_antialias` inversa, `mt417_imdct_hibrida` y `mt417_polyphase_synthesis`.
- `mt417_crc16` y `mt417_recorrer_tramas`.

El escritor y el lector parten del P5 del grupo (W. Taipe), que es idéntico byte a byte a dist10. Les agregué el CRC y los adapté a mi cadena.

| Inciso | Qué se hizo | Cómo se verifica |
|---|---|---|
| 5(a) | Transitorios y música a 64 y 128 kbit/s, más uno con CRC | Padding: 144R/fs = 208.98 bytes a 64 kbit/s y 417.96 a 128 kbit/s. Las 384 tramas (576 en música) se recorren cabecera a cabecera hasta el último byte. El CRC coincide en las 384 tramas. main_data_begin máximo: 421 bytes. Compresión 11:1 a 64 kbit/s y 5.5:1 a 128 kbit/s |
| 5(b) | Decodificador en el orden del enunciado | 5 archivos sin errores y con CRC correcto. SNR frente al original: transitorios 11.7 dB (64) y 25.4 dB (128); música 14.4 dB (64) y 29.7 dB (128) |
| 5(c) | Comparación con la reconstrucción local y con ffmpeg | Decodificador = reconstrucción local (diferencia 0). `ffmpeg -v error`: 0 mensajes en los 5 archivos. ffmpeg frente al mío: SNR entre 112.7 y 122.5 dB, con desfase 0. **Lo corrió Claude con ffmpeg 6.1.1; falta repetirlo en mi laptop** |
| 5(d) | BER de 1e-5 y 1e-4 solo en datos principales (música a 128 kbit/s); además, una ranura entera dañada | **1e-5:** 19 bits cambiados; 52 de 1152 gránulos alterados, 0 silenciados; SNR frente a la salida limpia 30.2 dB. **1e-4:** 164 bits; 397 gránulos alterados, 1 silenciado; 16.8 dB. Del total de bits cambiados, 1 y 15 caen en gránulos de **otra** trama. Ranura de la trama 384 invertida: se alteran los gránulos de las tramas **385 y 386**, porque la 385 empieza 421 bytes atrás |

**Para sustentar:**
- **Cabecera:** sync 0xFFF, MPEG-1, Layer III, protección, tasa, 44.1 kHz, padding y modo mono.
- **Tamaño de trama:** 144R/fs bytes. Como no es entero, se rellena con padding.
- **Side info mono** (136 bits): main_data_begin, scfsi y, por cada gránulo, part2_3_length, big_values, global_gain, scalefac_compress, datos de ventana o regiones, preflag y count1table_select.
- **Reserva de bits:** los datos de una trama pueden empezar main_data_begin bytes antes, así que dañar o perder la ranura de una trama afecta a gránulos de las tramas siguientes.
- **CRC:** cubre solo la cabecera y la side info.
- **ffmpeg** se usa solo para validar el archivo, como pide 5(c), no dentro del códec.

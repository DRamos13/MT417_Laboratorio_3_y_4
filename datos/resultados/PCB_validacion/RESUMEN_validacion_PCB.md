# Validación de la PCB (rev D) — MT417 Lab 3-4, Parte II

- **Fecha:** 03–04/12/2026.
- **Lugar:** biblioteca.
- **Montaje:** PCB revisión D, diseñada y soldada por el grupo.
- **Firmware:** `sistema`, ESP-IDF v5.5.6. Los archivos 01–05 se registraron sin la OLED; 06–07, con la tarea de la OLED.
- **Medición:** todas las cifras son lecturas del monitor serie del propio firmware. Están en los archivos `0X_*.txt` de esta carpeta.

## Resultados

| Prueba | Resultado en la PCB | Referencia en protoboard | Archivo |
|---|---|---|---|
| Arranque y pines | Sin errores; pines 32/33/35, 27/26/13, 34/36/39, 4/14/0, 18/19/23/5 | — | 01 |
| microSD | Montada a 10 MHz y 17 archivos listados | — | 01, 03 |
| Micrófono (INMP441) | Funcional: la ranura 0 tiene energía de 2,92e12 y la ranura 1, cero. Nivel de −29 a −55 dBFS RMS en la biblioteca | P7: −57 dBFS voz a 16,5 cm / −76 dBFS silencio. **No comparable** (otro ambiente y otra distancia) | 01, 02 |
| MP3 a 128 kbit/s | 14,33 s sonados, 0 subdesbordes, 0 errores; peor decodificación 21,2 % de la trama; peor lectura de la SD 11,4 ms | 0 subdesbordes | 03 |
| Grabación WAV de 5 s | 0 muestras perdidas; peor escritura 9,99 ms. La reproducción posterior dio 0 subdesbordes | Peor caso 25,3 ms en 60 s (duración distinta) | 03 |
| Potenciómetros (EQ en tiempo real) | Los 3 recorren de −11,5 a +12 dB. MP3 de 86,59 s mientras se movían: 0 subdesbordes, 0 errores | Mínimo de −11,5 dB (histéresis) | 03 |
| Pulsadores | MODO (GPIO4), EQ = ACCIÓN (GPIO14), FILTRO = SELECCIÓN (GPIO0): los tres responden | Los tres funcionaban | 04 |
| Estrés de 5 min (15 etapas) | 0 subdesbordes, 0 muestras perdidas, 0 errores I2S, 0 saturaciones, 0 reinicios. Heap mínimo 13 368 B. Pila libre mínima: audio 3296, ui 4544, sd_io 4940 B. Peor escritura en la SD 25,9 ms, que da el mismo búfer de 12 288 B | 30 min, 0 subdesbordes, heap mínimo 9600 B (duración distinta) | 05 |
| Compilación con la OLED | Sin errores; binario de 0x8ddd0 B (45 % libre) | Binario de 0x89e30 B | 06 |
| OLED (SSD1306 128×64, I2C en 21/22) | Inicia al arrancar; muestra modo, fs, filtro, EQ, E/S y barras de nivel de entrada y salida | — (nueva) | 06, fotos |
| MP3 con la OLED activa | 16,19 s, 0 subdesbordes, 0 errores; peor decodificación 19,2 %; peor lectura de la SD 11,0 ms | Sin OLED: 21,2 % y 11,4 ms | 07 |
| ADPCM con la OLED activa | 3 reproducciones, 0 subdesbordes, 0 errores; peor caso 11,2 % de la trama | — | 07 |

## Observaciones para declarar en el informe
1. **R1 montada de 1 kΩ** (marrón-negro-rojo, medida con multímetro). El diseño indica 100 kΩ. No se observó efecto: el micrófono transmite y la grabación y la reproducción funcionan.
2. **La grabación automática del firmware falla en la PCB** ("Wrong boot mode detected (0x13)"). Hay que entrar a modo descarga a mano: BOOT + EN. En la protoboard funcionaba sola.
3. **Continuidad VIN–GND del MAX98357A medida: sin corto.**
4. **El heap mínimo con la OLED no se midió.** El estrés de 5 min se hizo antes de añadir la pantalla.
5. **La OLED es una modificación propia** (n.º 5): `oled.c` y `oled.h` nuevos, más `tarea_oled` en `main.c` (prioridad 2, núcleo 0, solo lectura del estado). Los respaldos de los archivos sin la OLED son `*.antes_oled`.
6. **Nombres de los pulsadores:** la serigrafía dice "EQ" y "FILTRO", pero en el firmware son ACCIÓN y SELECCIÓN. Con pulsación larga hacen EQ on/off y cambio de filtro, respectivamente.

## Fotos (carpeta `fotos/`)
- `placa_soldada_vista_general.png`: la placa antes de energizarla.
- `placa_con_oled_funcionando.png` y `placa_con_oled_funcionando_2.png`: la OLED mostrando el estado (−49,8 dBFS de entrada).
- `monitor_arranque_oled.png`: el monitor con "OLED: pantalla 128x64 iniciada".

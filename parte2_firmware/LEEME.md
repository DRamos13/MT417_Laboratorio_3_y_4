# MT417 Laboratorio 3-4 — Parte II: sistema embebido de audio con ESP32

Responsable de la Parte II: **Illari Zárate**. Actualizado: 04/12/2026.

**Mediciones.** Todas las mediciones y evidencias de `datos/resultados/P07_*` a `P13_*` y `PCB_validacion` se hicieron con nuestro propio montaje.

## Hardware
ESP32-WROOM-32 (38 pines, sin PSRAM) · micrófono INMP441 (I2S, GPIO32/33/35, L/R a GND) · amplificador MAX98357A
(GPIO27/26/13, VIN 5 V) + parlante 4 Ω 3 W · microSD por SPI (GPIO18/19/23/5, 10 MHz) · 3 potenciómetros 10 kΩ
(GPIO34/36/39, ADC1 12 dB) · pulsadores MODO (GPIO4) y ACCIÓN (GPIO14) con pull-up interno; SELECCIÓN = botón BOOT (GPIO0) ·
desacoplo: 1000 µF + 100 nF en el MAX98357A, 100 nF en INMP441 y microSD.

## Carpetas
| Carpeta | Contenido |
|---|---|
| `sistema/` | Firmware ESP-IDF v5.5.6 (P8(e)–P13): filtros esp-dsp, EQ de 3 bandas con dos bancos y potenciómetros, máquina de estados con pulsadores, microSD, grabación WAV/IMA, reproductor MP3 (Helix)/WAV/IMA, RAM, latencia, recursos, prueba de estrés, THD, wavelet en vivo, LC3 (optativo). Consola por UART a 921 600 baudios. |
| `componentes/` | `helix_mp3` (decodificador MP3 de punto fijo, licencia RPSL/RCSL incluida), `mt417_codec` (IMA ADPCM y WAV), `mt417_wavelet` (DWT por lifting). |
| `matlab/` | Scripts de análisis P7–P13. Nuevos: `p7c_auto.m` (barrido de tonos automático), `p9e_caracterizacion_adc.m`, `p10_analisis_grabaciones.m`, `p10f_lc3_voz.m`. |
| `herramientas_serie/` | `mt417_serie.py`: envía un guion de comandos al ESP32 y guarda la respuesta; guiones de cada prueba y `tabla_pruebas.txt`. `matlab_atajos/`: atajos usados en las sesiones (rutas absolutas a `C:\MT417`), incluidos `thdsal.m`/`thdlap.m` (diagnóstico de P11(e)) y `p6adapt.m` (adapta los resultados de P6 de la Parte I para P13(e)). |

## Cambios propios sobre el código base
1. `sistema/main/main.c`: ganancia de grabación del micrófono ×10 (+20 dB) en la conversión a PCM16 (la voz llegaba a ~−57 dBFS RMS). Verificado: 0 muestras saturadas en las grabaciones.
2. `sistema/main/main.c`, `estres_etapa()` etapa 3: `ram_liberar()` antes de reproducir; sin él, el búfer de "grabar en RAM" (67 kB) dejaba sin memoria al decodificador MP3 en la prueba de estrés.
3. `sistema/main/lc3_prueba.c`: benchmark LC3 reducido a 20 tramas por falta de memoria sin PSRAM.
4. `matlab/p13c_bandas_niveles.m`: promedio con `omitnan` (tramas en silencio digital daban NaN).
5. Pantalla OLED SSD1306 de 128×64 por I2C (GPIO21/22): `sistema/main/oled.c` y `oled.h` nuevos, `tarea_oled` en `main.c` (prioridad 2, núcleo 0, solo lee el estado) y sus parámetros en `config_sistema.h`. Si la pantalla no responde, la tarea termina y el sistema sigue igual.

## Montaje final en PCB
PCB revisión D, diseñada y soldada por el grupo. Validación (03–04/12/2026) en `datos/resultados/PCB_validacion/`: registros del monitor serie `01`–`07`, fotos y `RESUMEN_validacion_PCB.md`.

## Compilar y cargar
```
cd parte2_firmware\sistema
idf.py build
idf.py -p COM8 flash      (si falla el modo de arranque: mantener BOOT y pulsar EN)
idf.py -p COM8 monitor
```
## Evidencias
Índice por problema en `datos/resultados/LEEME_evidencias_parte2.md`.

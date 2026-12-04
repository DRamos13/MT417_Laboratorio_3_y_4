/*
 * MT417 - Laboratorio 3-4 - Parte II - firmware "sistema" (P8(e), P9, P10-P13)
 * Configuracion del hardware y del audio. Cambiar aqui, no en main.c.
 * Pines: Tabla 1 del enunciado (los mismos del circuito armado).
 */
#ifndef CONFIG_SISTEMA_H
#define CONFIG_SISTEMA_H

/* ---------- Frecuencia de muestreo ----------
 * 44.1 kHz para todo el sistema (justificado en P7(a)). El comando "fs" permite cambiarla en
 * caliente (16000, 22050, 32000, 44100, 48000) para el P9(b): se reconfigura el I2S y se
 * recalculan todos los coeficientes. */
#define FS_HZ               44100

/* ---------- Pines ---------- */
#define PIN_MIC_SCK         32      /* INMP441 -> I2S0 (RX). L/R del microfono a GND */
#define PIN_MIC_WS          33
#define PIN_MIC_SD          35
#define PIN_AMP_BCLK        27      /* MAX98357A -> I2S1 (TX) */
#define PIN_AMP_LRC         26
#define PIN_AMP_DIN         13
/* Potenciometros en ADC1 (el ADC2 no se puede usar con la radio activa):
 * GPIO36 = ADC1_CH0, GPIO39 = ADC1_CH3, GPIO34 = ADC1_CH6 (solo entrada). */
#define PIN_POT_GRAVES      34
#define PIN_POT_MEDIOS      36
#define PIN_POT_AGUDOS      39
/* Pulsadores a GND (pull-up interno; GPIO0 es el boton BOOT de la placa). */
#define PIN_BTN_MODO        4
#define PIN_BTN_ACCION      14
#define PIN_BTN_SELECCION   0

/* ---------- Bloques y DMA ---------- */
#define BLOQUE_AUDIO        256     /* muestras por bloque (5.8 ms a 44.1 kHz) */
#define DMA_DESCRIPTORES    6
#define DMA_TRAMAS          256

/* ---------- P7 ---------- */
#define HPF_FC_HZ           20.0f
#define TONO_F_HZ           1000.0f
#define TONO_NIVEL_DBFS     (-12.0f)
#define CAPTURA_BLOQUE      16384   /* captura de una senal (64 kB de RAM) */

/* ---------- P8(e) y P9(d): pruebas digitales ----------
 * Dos senales (entrada y salida) en el mismo bufer de 64 kB: bloques de 8192 muestras cada una. */
#define PRUEBA_BLOQUE       8192
#define BENCH_N             256     /* muestras por llamada en la medicion de ciclos */
#define BENCH_REPETICIONES  50

/* ---------- P9(c): margen ---------- */
#define LIMITADOR_DBFS      (-1.0f)
#define LIMITADOR_REL_S     0.050f

/* ---------- P9(e): potenciometros ---------- */
#define POT_PERIODO_MS      20      /* lectura a 50 Hz */
#define POT_PROMEDIO        8       /* lecturas promediadas por muestra */
#define POT_ALFA            0.25f   /* filtro exponencial de la lectura en mV */
#define POT_MV_MIN          150.0f  /* extremos utiles del recorrido (el ADC no es lineal en los bordes) */
#define POT_MV_MAX          2950.0f
#define POT_PASO_DB         0.5f    /* resolucion de la ganancia */
#define POT_HISTERESIS_DB   0.35f   /* evita que la ganancia salte entre dos pasos */


/* ---------- P10 y P11: microSD por SPI (Tabla 1) ----------
 * SCK/MISO/MOSI/CS = 18/19/23/5 son los pines nativos del VSPI (SPI3_HOST): van por IO_MUX.
 * GPIO5 es pin de arranque (strapping): el modulo microSD lo deja en alto con su pull-up, que es lo correcto. */
#define PIN_SD_SCK          18
#define PIN_SD_MISO         19
#define PIN_SD_MOSI         23
#define PIN_SD_CS           5
#define SD_SPI_HOST         SPI3_HOST
#define SD_FREQ_KHZ         10000    /* 20 MHz (SDMMC_FREQ_DEFAULT); bajar a 10000 si hay errores de CRC */
#define SD_PUNTO            "/sd"
#define SD_MAX_ARCHIVOS     64      /* archivos de audio que se listan */
#define SD_NOMBRE_MAX       96      /* largo maximo del nombre (con LFN activado) */

/* ---------- P11: reproduccion ----------
 * Tarea de E/S en el nucleo 0: lee la microSD, decodifica (WAV, IMA ADPCM, MP3 Helix) y entrega muestras
 * mono int16 a la tarea de audio por una memoria circular (stream buffer). */
#define REP_ANILLO_BYTES    16384   /* 8192 muestras = 186 ms a 44.1 kHz */
#define REP_PREBUFFER_BYTES 8192    /* se empieza a sonar con 93 ms en la memoria */
#define MP3_ENTRADA_BYTES   4096    /* lectura de la microSD para el MP3 (una trama ocupa 1441 B como maximo) */
#define MP3_RELLENO_BYTES   2048    /* se rellena cuando quedan menos de 2048 B (siempre cabe una trama entera) */
#define REP_FRAGMENTO       1152    /* muestras por lectura en WAV/ADPCM: igual que una trama MP3, para comparar */
#define FADE_MUESTRAS       BLOQUE_AUDIO   /* rampa de ganancia al cambiar de fuente o de fs (sin clics) */

/* ---------- P10: grabacion ----------
 * La memoria circular de entrada reutiliza los 64 kB del bufer de captura (no se usan a la vez):
 * 32767 muestras = 743 ms a 44.1 kHz. El comando "grabar" mide el peor caso de escritura y la ocupacion
 * maxima de esta memoria, y con eso se dimensiona (10(a)). */
#define GRAB_ANILLO_BYTES   (CAPTURA_BLOQUE * 4)
#define GRAB_LECTURA_BYTES  4096    /* bytes que la tarea de E/S saca del anillo por vez */
#define GRAB_SEG_MAX        3600
#define RAM_SEG_MAX         10.0f   /* grabacion en RAM, 10(e) */

/* ---------- Tareas ---------- */
#define PILA_AUDIO          6144
#define PILA_UI             8192
#define PILA_SD             8192    /* FATFS + Helix */
#define PRIORIDAD_UI        5
#define PRIORIDAD_SD        6       /* E/S por encima de la UI: la grabacion no debe esperar a un comando */

/* ---------- P11(e): DAC interno de 8 bits ---------- */
#define DAC_FS_HZ           32000   /* muestras por segundo del DAC (interrupcion de un gptimer) */

/* ---------- P12(b): latencia ---------- */
#define LAT_RAFAGA          64      /* muestras de la rafaga (2 kHz con ventana de Hann) */
#define LAT_REPETICIONES    3

/* ---------- P13: wavelets ---------- */
#define WV_N                1024
#define WV_J                5
#define WV_PERIODO_S        0.5f    /* la energia por nivel se imprime cada 0.5 s */

/* ---------- Extension: pantalla OLED I2C de 128x64 ---------- */
#define PIN_OLED_SDA        21
#define PIN_OLED_SCL        22
#define OLED_COL_OFFSET     0       /* 0 = SSD1306 (0.96"); 2 = SH1106 (1.3") si la imagen sale corrida o con basura */
#define OLED_ROTAR_180      0       /* 1 si el texto sale de cabeza */
#define OLED_PERIODO_MS     200     /* refresco de la pantalla */
#define PILA_OLED           3584
#define PRIORIDAD_OLED      2       /* por debajo de la UI (5) y de la E/S (6) */

#endif /* CONFIG_SISTEMA_H */

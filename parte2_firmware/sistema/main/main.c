/*
 * MT417 - Laboratorio 3-4 - Parte II - firmware "sistema"
 * Problemas 8(e) y 9 (filtros y ecualizador en tiempo real con esp-dsp), 10 (grabacion WAV/IMA ADPCM),
 * 11 (reproductor MP3/WAV/ADPCM), 12 (integracion y validacion) y 13 (wavelets).
 * ESP-IDF v5.1 o superior + componente espressif/esp-dsp (se descarga solo al compilar)
 * + componentes propios en ../componentes (mt417_codec, mt417_wavelet, helix_mp3).
 *
 *   INMP441 --I2S0--> [HPF 20 Hz] --> fuente --> [filtro] --> [EQ 3 bandas] --> [g_comp]
 *           --> [limitador] --> [rampa] --> I2S1 --> MAX98357A --> parlante
 *                                         \--> anillo de grabacion --> microSD o RAM (P10)
 *   microSD --> [WAV | IMA ADPCM | MP3 Helix] --> mono --> anillo de reproduccion --> fuente "archivo" (P11)
 *
 * Fuentes de salida: silencio, tono, monitor (microfono), ruido blanco, archivo (microSD o RAM).
 * Todo el filtrado usa dsps_biquad_f32 de esp-dsp (forma directa II, coef {b0,b1,b2,a1,a2}).
 * Cada cambio de fuente o de fs pasa por una rampa de ganancia de un bloque (sin clics, 11(d)).
 *
 * Tareas FreeRTOS (Codigo 2 del enunciado; diagrama y prioridades en LEEME.md, 12(a)):
 *   tarea_audio (nucleo 1, prioridad max-2): I2S RX -> DSP -> I2S TX. No imprime ni se bloquea en nada
 *               que no sea el I2S.
 *   sd_io       (nucleo 0, prioridad 6): microSD, decodificadores y codificador (reproductor.c).
 *   tarea_ui    (nucleo 0, prioridad 5): comandos serie, pulsadores (maquina de estados), potenciometros
 *               (ADC1), medidor, pruebas y mediciones.
 * Cambio seguro de coeficientes del EQ: la UI calcula en el banco inactivo y la tarea de audio
 * conmuta el indice al inicio del bloque siguiente, copiando los estados (sin clics).
 *
 * Comandos: escribir "ayuda" en el monitor serie.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <math.h>
#include <stdint.h>
#include <ctype.h>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "freertos/semphr.h"
#include "driver/i2s_std.h"
#include "driver/uart.h"
#include "driver/gpio.h"
#include "esp_adc/adc_oneshot.h"
#include "esp_adc/adc_cali.h"
#include "esp_adc/adc_cali_scheme.h"
#include "esp_cpu.h"
#include "esp_rom_sys.h"
#include "esp_log.h"
#include "esp_heap_caps.h"
#include "esp_idf_version.h"
#include "esp_system.h"
#include "esp_random.h"
#include "esp_app_desc.h"
#include "esp_timer.h"
#include "esp_attr.h"

#include "dsps_biquad.h"
#include "dsps_fir.h"

#if ESP_IDF_VERSION >= ESP_IDF_VERSION_VAL(5, 3, 0)
#include "driver/uart_vfs.h"
#define USAR_DRIVER_UART_EN_STDIO() uart_vfs_dev_use_driver(UART_NUM_0)
#else
#include "esp_vfs_dev.h"
#define USAR_DRIVER_UART_EN_STDIO() esp_vfs_dev_uart_use_driver(UART_NUM_0)
#endif

#include "config_sistema.h"
#include "dsp_basico.h"
#include "eq3.h"
#include "coef_p8.h"
#include "sistema.h"
#include "almacen.h"
#include "reproductor.h"
#include "mediciones.h"
#include "lc3_prueba.h"
#include "oled.h"

static const char *TAG = "sistema";

/* ======================= Estado compartido ======================= */

typedef enum { SALIDA_SILENCIO = 0, SALIDA_MONITOR, SALIDA_TONO, SALIDA_RUIDO, SALIDA_ARCHIVO, SALIDA_N } salida_t;
static const char *NOMBRE_SALIDA[SALIDA_N] = { "silencio", "monitor", "tono", "ruido", "archivo" };

typedef enum { FILTRO_NINGUNO = 0, FILTRO_PASABAJO, FILTRO_PASAALTO, FILTRO_NOTCH, FILTRO_PASABANDA, FILTRO_N } filtro_t;
static const char *NOMBRE_FILTRO[FILTRO_N] = { "ninguno", "pasabajo", "pasaalto", "notch", "pasabanda" };
static const char *DESC_FILTRO[FILTRO_N] = {
    "sin filtro", "paso-bajo Butterworth 2do orden, 4 kHz", "paso-alto Butterworth 2do orden, 100 Hz",
    "notch 60 Hz, Q = 10", "paso-banda 1 kHz, Q = 2" };

static i2s_chan_handle_t s_rx = NULL, s_tx = NULL;

volatile int             s_fs = FS_HZ;             /* compartidas con los modulos (sistema.h) */
volatile int             s_fs_pedida = 0;          /* != 0: la tarea de audio cambia la fs (con rampa) */
TaskHandle_t             s_h_audio = NULL, s_h_ui = NULL;
dsp_estad_t              g_dsp;
static volatile bool     s_fs_cambio = false;      /* la UI debe recalcular el EQ */
static volatile salida_t s_salida = SALIDA_SILENCIO;
static volatile filtro_t s_filtro = FILTRO_NINGUNO;
static volatile bool     s_cambio_filtro = true;
static volatile bool     s_eq_activo = false;
static volatile bool     s_limitador_activo = true;
static volatile bool     s_nivel_activo = false;
static volatile bool     s_pots_activos = false;
static volatile int      s_ranura = 0;
static volatile float    s_ganancia_monitor_db = 0.0f;
static volatile float    s_ruido_dbfs = -20.0f;
static volatile bool     s_cambio_tono = false;
static volatile float    s_tono_f = TONO_F_HZ, s_tono_db = TONO_NIVEL_DBFS;
static volatile bool     s_cambio_hpf = true;
static volatile float    s_hpf_fc = HPF_FC_HZ;

/* EQ: dos bancos (Codigo 2 del enunciado) */
static eq_bank_t         s_bancos[2];
static volatile int      s_activo = 0;
static volatile bool     s_banco_listo = false;    /* la UI dejo listo el banco inactivo */
static float             s_g_db[3] = { 0.0f, 0.0f, 0.0f };

/* Medidor */
static portMUX_TYPE s_mux = portMUX_INITIALIZER_UNLOCKED;
static nivel_t  s_nivel_entrada, s_nivel_salida;
static volatile uint32_t s_nivel_secuencia = 0;
static volatile uint32_t s_saturadas = 0;
static volatile uint32_t s_limitaciones = 0;
static volatile uint32_t s_ciclos_bloque = 0;      /* ciclos de CPU del ultimo bloque de DSP */

/* Captura (protocolo del P7) */
typedef enum { FUENTE_CRUDA = 0, FUENTE_HPF, FUENTE_SALIDA } fuente_t;
static const char *NOMBRE_FUENTE[] = { "cruda", "hpf", "salida" };
int32_t *s_cap_buf = NULL;
static volatile bool     s_cap_activa = false;
static volatile uint32_t s_cap_indice = 0;
static volatile fuente_t s_cap_fuente = FUENTE_HPF;
static SemaphoreHandle_t s_cap_lista = NULL;

static volatile int32_t s_diag[2][4];

/* P12(b): medicion de latencia (0 nada, 1 armada, 2 midiendo, 3 lista) */
static volatile int s_lat_estado = 0;
static uint32_t s_lat_pos = 0;
static float s_lat_rafaga[LAT_RAFAGA];

/* P12(d): reinicios. RTC_NOINIT sobrevive a un reinicio por software, watchdog o panico (no a un corte). */
#define RTC_MAGIA 0x4D543431u
static RTC_NOINIT_ATTR uint32_t s_rtc_magia, s_rtc_arranques, s_rtc_estres;

bool fs_admitida(int fs)
{
    return fs == 16000 || fs == 22050 || fs == 24000 || fs == 32000 || fs == 44100 || fs == 48000;
}

const char *nombre_reinicio(int motivo)
{
    switch ((esp_reset_reason_t)motivo) {
    case ESP_RST_POWERON:   return "encendido";
    case ESP_RST_EXT:       return "pin externo";
    case ESP_RST_SW:        return "software (esp_restart)";
    case ESP_RST_PANIC:     return "PANICO (excepcion)";
    case ESP_RST_INT_WDT:   return "WATCHDOG de interrupciones";
    case ESP_RST_TASK_WDT:  return "WATCHDOG de tareas";
    case ESP_RST_WDT:       return "otro watchdog";
    case ESP_RST_DEEPSLEEP: return "salida de deep sleep";
    case ESP_RST_BROWNOUT:  return "BROWNOUT (caida de tension)";
    case ESP_RST_SDIO:      return "SDIO";
    default:                return "desconocido";
    }
}

/* ======================= I2S ======================= */

static void iniciar_i2s(void)
{
    i2s_chan_config_t rx_cfg = I2S_CHANNEL_DEFAULT_CONFIG(I2S_NUM_0, I2S_ROLE_MASTER);
    rx_cfg.dma_desc_num = DMA_DESCRIPTORES;
    rx_cfg.dma_frame_num = DMA_TRAMAS;
    ESP_ERROR_CHECK(i2s_new_channel(&rx_cfg, NULL, &s_rx));
    i2s_std_config_t rx_std = {
        .clk_cfg  = I2S_STD_CLK_DEFAULT_CONFIG(FS_HZ),
        .slot_cfg = I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(I2S_DATA_BIT_WIDTH_32BIT, I2S_SLOT_MODE_STEREO),
        .gpio_cfg = {
            .mclk = I2S_GPIO_UNUSED, .bclk = PIN_MIC_SCK, .ws = PIN_MIC_WS,
            .dout = I2S_GPIO_UNUSED, .din = PIN_MIC_SD,
            .invert_flags = { .mclk_inv = false, .bclk_inv = false, .ws_inv = false },
        },
    };
    ESP_ERROR_CHECK(i2s_channel_init_std_mode(s_rx, &rx_std));

    i2s_chan_config_t tx_cfg = I2S_CHANNEL_DEFAULT_CONFIG(I2S_NUM_1, I2S_ROLE_MASTER);
    tx_cfg.dma_desc_num = DMA_DESCRIPTORES;
    tx_cfg.dma_frame_num = DMA_TRAMAS;
    tx_cfg.auto_clear = true;
    ESP_ERROR_CHECK(i2s_new_channel(&tx_cfg, &s_tx, NULL));
    i2s_std_config_t tx_std = {
        .clk_cfg  = I2S_STD_CLK_DEFAULT_CONFIG(FS_HZ),
        .slot_cfg = I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(I2S_DATA_BIT_WIDTH_16BIT, I2S_SLOT_MODE_STEREO),
        .gpio_cfg = {
            .mclk = I2S_GPIO_UNUSED, .bclk = PIN_AMP_BCLK, .ws = PIN_AMP_LRC,
            .dout = PIN_AMP_DIN, .din = I2S_GPIO_UNUSED,
            .invert_flags = { .mclk_inv = false, .bclk_inv = false, .ws_inv = false },
        },
    };
    ESP_ERROR_CHECK(i2s_channel_init_std_mode(s_tx, &tx_std));
    ESP_ERROR_CHECK(i2s_channel_enable(s_tx));
    ESP_ERROR_CHECK(i2s_channel_enable(s_rx));
}

/* Cambio de fs en caliente (P9(b), P11(d)): solo lo llama la tarea de audio. */
static void reconfigurar_fs(int fs)
{
    i2s_std_clk_config_t clk = I2S_STD_CLK_DEFAULT_CONFIG(fs);
    i2s_channel_disable(s_rx);
    i2s_channel_disable(s_tx);
    ESP_ERROR_CHECK(i2s_channel_reconfig_std_clock(s_rx, &clk));
    ESP_ERROR_CHECK(i2s_channel_reconfig_std_clock(s_tx, &clk));
    ESP_ERROR_CHECK(i2s_channel_enable(s_tx));
    ESP_ERROR_CHECK(i2s_channel_enable(s_rx));
    s_fs = fs;
}

/* ======================= Tarea de audio (nucleo 1) ======================= */

static int32_t s_rx_buf[BLOQUE_AUDIO * 2];
static int16_t s_tx_buf[BLOQUE_AUDIO * 2];
static float   s_x[BLOQUE_AUDIO], s_xf[BLOQUE_AUDIO], s_a[BLOQUE_AUDIO], s_b[BLOQUE_AUDIO];
static int16_t s_y16[BLOQUE_AUDIO], s_r16[BLOQUE_AUDIO], s_g16[BLOQUE_AUDIO];

static void detectar_ranura(void)
{
    double e[2] = { 0.0, 0.0 };
    size_t leidos;
    const int descarte = (FS_HZ / 10) / BLOQUE_AUDIO + 1;
    const int medida = (3 * FS_HZ / 10) / BLOQUE_AUDIO + 1;
    for (int b = 0; b < descarte + medida; b++) {
        i2s_channel_read(s_rx, s_rx_buf, sizeof(s_rx_buf), &leidos, portMAX_DELAY);
        if (b < descarte) continue;
        size_t n = leidos / (2 * sizeof(int32_t));
        for (size_t i = 0; i < n; i++) {
            for (int r = 0; r < 2; r++) {
                double v = (double)inmp441_a_24bits(s_rx_buf[2 * i + r]);
                e[r] += v * v;
            }
        }
    }
    s_ranura = (e[1] > e[0]) ? 1 : 0;
    printf("Deteccion de ranura: energia ranura0 = %.3g, ranura1 = %.3g -> se usa la ranura %d\n",
           e[0], e[1], s_ranura);
    if (e[0] == 0.0 && e[1] == 0.0) {
        printf("AVISO: el microfono entrega solo ceros. Revisar VDD (3.3 V), GND, L/R a GND, SCK=%d, WS=%d, SD=%d.\n",
               PIN_MIC_SCK, PIN_MIC_WS, PIN_MIC_SD);
    } else if (s_ranura == 1) {
        printf("AVISO: el microfono esta en la ranura 1 (canal derecho). Con L/R a GND deberia estar en la 0:\n"
               "       revisar que L/R este bien conectado a GND (si queda suelto, aparecen picos falsos).\n");
    }
}

static void calcular_filtro(filtro_t f, float fs, float coef[5])
{
    switch (f) {
    case FILTRO_PASABAJO:  bq_calcular(BQ_LPF,   4000.0f, fs, 0.70710678f, 0.0f, coef); break;
    case FILTRO_PASAALTO:  bq_calcular(BQ_HPF,    100.0f, fs, 0.70710678f, 0.0f, coef); break;
    case FILTRO_NOTCH:     bq_calcular(BQ_NOTCH,   60.0f, fs, 10.0f, 0.0f, coef); break;
    case FILTRO_PASABANDA: bq_calcular(BQ_BPF,   1000.0f, fs, 2.0f, 0.0f, coef); break;
    default: coef[0] = 1.0f; coef[1] = coef[2] = coef[3] = coef[4] = 0.0f; break;
    }
}

/* Vacia la cola DMA de salida con ceros: lo ultimo que se escribio (el bloque con rampa a 0) termina de sonar
 * antes de detener el I2S, asi el cambio de fs va de silencio a silencio (11(d), sin clics). */
static void vaciar_salida(void)
{
    size_t escritos;
    memset(s_tx_buf, 0, sizeof(s_tx_buf));
    for (int k = 0; k < DMA_DESCRIPTORES; k++) {
        i2s_channel_write(s_tx, s_tx_buf, sizeof(s_tx_buf), &escritos, portMAX_DELAY);
    }
}

static void tarea_audio(void *arg)
{
    float hpf_coef[5], hpf_w[2] = { 0, 0 };
    float fil_coef[5], fil_w[2] = { 0, 0 };
    bool hpf_activo = true;
    tono_t tono;
    ruido_t ruido;
    limitador_t lim;
    medidor_t m_in, m_out;
    salida_t salida = SALIDA_SILENCIO;                  /* la que suena; s_salida es la pedida */
    float g_rampa = 1.0f;
    const float paso_rampa = 1.0f / FADE_MUESTRAS;
    medidor_reset(&m_in);
    medidor_reset(&m_out);
    tono_init(&tono, TONO_F_HZ, FS_HZ, TONO_NIVEL_DBFS);
    ruido_init(&ruido, 0xC0FFEEu);
    limitador_init(&lim, LIMITADOR_DBFS, LIMITADOR_REL_S, FS_HZ);
    calcular_filtro(FILTRO_NINGUNO, FS_HZ, fil_coef);
    bq_hpf1(HPF_FC_HZ, FS_HZ, hpf_coef);

    detectar_ranura();

    for (;;) {
        /* ---- cambio de fs: solo cuando la rampa ya llevo la salida a 0 ---- */
        if (s_fs_pedida != 0 && g_rampa == 0.0f) {
            int fs = s_fs_pedida;
            vaciar_salida();
            reconfigurar_fs(fs);
            s_fs_pedida = 0;
            tono_init(&tono, s_tono_f, (float)fs, s_tono_db);
            limitador_init(&lim, LIMITADOR_DBFS, LIMITADOR_REL_S, (float)fs);
            s_cambio_hpf = true;
            s_cambio_filtro = true;
            s_fs_cambio = true;                         /* la UI recalcula el EQ */
        }
        size_t leidos = 0;
        if (i2s_channel_read(s_rx, s_rx_buf, sizeof(s_rx_buf), &leidos, portMAX_DELAY) != ESP_OK) {
            g_dsp.errores_i2s = g_dsp.errores_i2s + 1;
            continue;
        }
        const uint32_t t0 = esp_cpu_get_cycle_count();
        const size_t n = leidos / (2 * sizeof(int32_t));
        const int r = s_ranura;
        const float fs = (float)s_fs;

        if (s_cambio_tono) { s_cambio_tono = false; tono_init(&tono, s_tono_f, fs, s_tono_db); }
        if (s_cambio_hpf) {
            s_cambio_hpf = false;
            hpf_activo = (s_hpf_fc > 0.0f);
            if (hpf_activo) bq_hpf1(s_hpf_fc, fs, hpf_coef);
            hpf_w[0] = hpf_w[1] = 0.0f;
        }
        if (s_cambio_filtro) {
            s_cambio_filtro = false;
            calcular_filtro(s_filtro, fs, fil_coef);
            fil_w[0] = fil_w[1] = 0.0f;
        }
        if (s_banco_listo) {                            /* conmutacion de banco del EQ */
            const int nuevo = 1 - s_activo;
            memcpy(s_bancos[nuevo].w, s_bancos[s_activo].w, sizeof(s_bancos[nuevo].w));
            s_activo = nuevo;
            s_banco_listo = false;
        }

        /* ---- entrada: palabra I2S -> float -> paso-alto (esp-dsp) ---- */
        for (size_t i = 0; i < n; i++) s_x[i] = inmp441_a_float(s_rx_buf[2 * i + r]);
        for (int k = 0; k < 4 && k < (int)n; k++) { s_diag[0][k] = s_rx_buf[2 * k]; s_diag[1][k] = s_rx_buf[2 * k + 1]; }
        if (hpf_activo) dsps_biquad_f32(s_x, s_xf, n, hpf_coef, hpf_w);
        else memcpy(s_xf, s_x, n * sizeof(float));

        /* ---- fuente ---- */
        float *y = s_a, *t = s_b;
        switch (salida) {
        case SALIDA_TONO:    tono_generar(&tono, y, n); break;
        case SALIDA_MONITOR: {
            const float g = db_a_lineal(s_ganancia_monitor_db);
            for (size_t i = 0; i < n; i++) y[i] = g * s_xf[i];
            break; }
        case SALIDA_RUIDO:   ruido_generar(&ruido, y, n, db_a_lineal(s_ruido_dbfs) * 1.7320508f); break;
        case SALIDA_ARCHIVO: {                          /* microSD o RAM, ya en mono (reproductor.c) */
            const size_t m = rep_leer(s_r16, n);
            for (size_t i = 0; i < m; i++) y[i] = s_r16[i] * (1.0f / 32768.0f);
            for (size_t i = m; i < n; i++) y[i] = 0.0f;
            break; }
        default:             memset(y, 0, n * sizeof(float)); break;
        }

        /* ---- filtro seleccionado -> EQ -> ganancia compensada -> limitador ---- */
        if (salida != SALIDA_SILENCIO) {
            if (s_filtro != FILTRO_NINGUNO) {
                dsps_biquad_f32(y, t, n, fil_coef, fil_w);
                float *aux = y; y = t; t = aux;
            }
            if (s_eq_activo) {
                eq_bank_t *b = &s_bancos[s_activo];
                for (int k = 0; k < 3; k++) {
                    dsps_biquad_f32(y, t, n, b->coef[k], b->w[k]);
                    float *aux = y; y = t; t = aux;
                }
                for (size_t i = 0; i < n; i++) y[i] *= b->gcomp;
            }
            if (s_limitador_activo) {
                uint32_t antes = lim.activaciones;
                limitador_procesar(&lim, y, n);
                s_limitaciones = s_limitaciones + (lim.activaciones - antes);
            }
        }

        /* ---- rampa: baja a 0 si se pidio otra fuente u otra fs, y sube despues ---- */
        const float g_obj = (s_salida != salida || s_fs_pedida != 0) ? 0.0f : 1.0f;
        if (g_rampa != 1.0f || g_obj != 1.0f) {
            for (size_t i = 0; i < n; i++) {
                if (g_rampa < g_obj) g_rampa = fminf(g_rampa + paso_rampa, g_obj);
                else if (g_rampa > g_obj) g_rampa = fmaxf(g_rampa - paso_rampa, g_obj);
                y[i] *= g_rampa;
            }
        }
        if (g_rampa == 0.0f && s_salida != salida) {
            salida = s_salida;
            fil_w[0] = fil_w[1] = 0.0f;                 /* la nueva fuente arranca sin la cola de la anterior */
        }

        /* ---- P12(b): rafaga de prueba y captura del microfono en el mismo bloque ---- */
        if (s_lat_estado == 1) { s_lat_pos = 0; s_lat_estado = 2; }
        if (s_lat_estado == 2) {
            float *cap = (float *)s_cap_buf;
            for (size_t i = 0; i < n; i++) {
                const uint32_t p = s_lat_pos + (uint32_t)i;
                if (p < CAPTURA_BLOQUE) cap[p] = s_xf[i];
                y[i] = (p < LAT_RAFAGA) ? s_lat_rafaga[p] : 0.0f;
            }
            s_lat_pos += (uint32_t)n;
            if (s_lat_pos >= CAPTURA_BLOQUE) { s_lat_estado = 3; xSemaphoreGive(s_cap_lista); }
        }

        const uint32_t ciclos = esp_cpu_get_cycle_count() - t0;
        s_ciclos_bloque = ciclos;
        if (g_dsp.reiniciar) {
            g_dsp.bloques = 0; g_dsp.ciclos_suma = 0; g_dsp.ciclos_max = 0;
            g_dsp.reiniciar = false;
        }
        g_dsp.bloques = g_dsp.bloques + 1;
        g_dsp.ciclos_suma = g_dsp.ciclos_suma + ciclos;
        if (ciclos > g_dsp.ciclos_max) g_dsp.ciclos_max = ciclos;

        /* ---- P10: grabacion (microfono o salida) y P13(c): energia por nivel ---- */
        if (g_grab.activa) {
            float_a_pcm16(g_grab.fuente == GRAB_MIC ? s_xf : y, s_g16, n,
              g_grab.fuente == GRAB_MIC ? 10.0f : 1.0f);
            grab_escribir(s_g16, n);
        }
        wv_alimentar(y, n);

        /* ---- medidor (cada 0.5 s) ---- */
        medidor_acumular(&m_in, s_xf, n);
        medidor_acumular(&m_out, y, n);
        if (m_in.n >= (uint32_t)(s_fs / 2)) {
            portENTER_CRITICAL(&s_mux);
            s_nivel_entrada = medidor_leer(&m_in);
            s_nivel_salida = medidor_leer(&m_out);
            s_nivel_secuencia = s_nivel_secuencia + 1;
            portEXIT_CRITICAL(&s_mux);
            medidor_reset(&m_in);
            medidor_reset(&m_out);
        }

        /* ---- captura hacia la PC (o para 'thd') ---- */
        if (s_cap_activa) {
            uint32_t idx = s_cap_indice;
            const fuente_t fu = s_cap_fuente;
            for (size_t i = 0; i < n && idx < CAPTURA_BLOQUE; i++, idx++) {
                if (fu == FUENTE_CRUDA) {
                    s_cap_buf[idx] = inmp441_a_24bits(s_rx_buf[2 * i + r]);
                } else {
                    float v = ((fu == FUENTE_HPF) ? s_xf[i] : y[i]) * 8388608.0f;
                    if (v > 8388607.0f) v = 8388607.0f;
                    if (v < -8388608.0f) v = -8388608.0f;
                    s_cap_buf[idx] = (int32_t)lrintf(v);
                }
            }
            s_cap_indice = idx;
            if (idx >= CAPTURA_BLOQUE) { s_cap_activa = false; xSemaphoreGive(s_cap_lista); }
        }

        /* ---- salida ---- */
        s_saturadas = s_saturadas + (uint32_t)float_a_pcm16(y, s_y16, n, 1.0f);
        for (size_t i = 0; i < n; i++) { s_tx_buf[2 * i] = s_y16[i]; s_tx_buf[2 * i + 1] = s_y16[i]; }
        size_t escritos;
        i2s_channel_write(s_tx, s_tx_buf, n * 2 * sizeof(int16_t), &escritos, portMAX_DELAY);
    }
}

/* ======================= EQ desde la UI ======================= */

/* Calcula el banco inactivo y avisa a la tarea de audio. Solo la llama la tarea de UI. */
static void eq_aplicar(const float g[3], bool imprimir)
{
    for (int k = 0; k < 50 && s_banco_listo; k++) vTaskDelay(pdMS_TO_TICKS(2));
    if (s_banco_listo) { printf("AVISO: la tarea de audio no tomo el banco anterior\n"); return; }
    const int inactivo = 1 - s_activo;
    int desplazada = eq3_calcular(&s_bancos[inactivo], g, (float)s_fs);
    for (int k = 0; k < 3; k++) s_g_db[k] = s_bancos[inactivo].g_db[k];
    __sync_synchronize();
    s_banco_listo = true;
    if (imprimir) {
        printf("EQ: graves %+.1f dB | medios %+.1f dB | agudos %+.1f dB | max|H| = %+.2f dB -> g_comp = %+.2f dB%s\n",
               s_g_db[0], s_g_db[1], s_g_db[2], s_bancos[inactivo].gmax_db,
               20.0f * log10f(s_bancos[inactivo].gcomp), s_eq_activo ? "" : " (EQ apagado: 'eq on')");
    }
    if (desplazada) {
        printf("AVISO: con fs = %d Hz el high-shelf de 8 kHz cae en Nyquist (w0 = pi, el filtro degenera);\n"
               "       se desplazo a 0.45 fs = %.0f Hz (P9(b)).\n", s_fs, 0.45f * s_fs);
    }
}

/* ======================= Potenciometros (ADC1) y pulsadores ======================= */

static adc_oneshot_unit_handle_t s_adc = NULL;
static adc_cali_handle_t s_cali = NULL;
static adc_channel_t s_pot_canal[3];
static const int s_pot_pin[3] = { PIN_POT_GRAVES, PIN_POT_MEDIOS, PIN_POT_AGUDOS };
static float s_pot_mv[3] = { -1, -1, -1 };

static void iniciar_adc(void)
{
    adc_oneshot_unit_init_cfg_t ucfg = { .unit_id = ADC_UNIT_1 };
    ESP_ERROR_CHECK(adc_oneshot_new_unit(&ucfg, &s_adc));
    adc_oneshot_chan_cfg_t ccfg = { .atten = ADC_ATTEN_DB_12, .bitwidth = ADC_BITWIDTH_DEFAULT };
    for (int k = 0; k < 3; k++) {
        adc_unit_t u;
        ESP_ERROR_CHECK(adc_oneshot_io_to_channel(s_pot_pin[k], &u, &s_pot_canal[k]));
        ESP_ERROR_CHECK(adc_oneshot_config_channel(s_adc, s_pot_canal[k], &ccfg));
    }
#if ADC_CALI_SCHEME_LINE_FITTING_SUPPORTED
    adc_cali_line_fitting_config_t cal = { .unit_id = ADC_UNIT_1, .atten = ADC_ATTEN_DB_12, .bitwidth = ADC_BITWIDTH_DEFAULT };
    if (adc_cali_create_scheme_line_fitting(&cal, &s_cali) != ESP_OK) s_cali = NULL;
#endif
    printf("ADC1: potenciometros en GPIO%d/%d/%d, calibracion %s\n", s_pot_pin[0], s_pot_pin[1], s_pot_pin[2],
           s_cali ? "de fabrica (eFuse, ajuste lineal)" : "NO disponible (se usa mV = raw * 3100 / 4095)");
}

/* Lee un potenciometro: promedio de POT_PROMEDIO lecturas; devuelve mV (calibrado) y raw medio. */
static float leer_pot_mv(int k, int *raw_medio)
{
    int suma = 0, raw = 0;
    for (int i = 0; i < POT_PROMEDIO; i++) {
        adc_oneshot_read(s_adc, s_pot_canal[k], &raw);
        suma += raw;
    }
    raw = suma / POT_PROMEDIO;
    if (raw_medio) *raw_medio = raw;
    int mv = 0;
    if (s_cali && adc_cali_raw_to_voltage(s_cali, raw, &mv) == ESP_OK) return (float)mv;
    return raw * 3100.0f / 4095.0f;
}

static void actualizar_pots(void)
{
    float g[3];
    bool cambio = false;
    for (int k = 0; k < 3; k++) {
        float mv = leer_pot_mv(k, NULL);
        s_pot_mv[k] = (s_pot_mv[k] < 0) ? mv : s_pot_mv[k] + POT_ALFA * (mv - s_pot_mv[k]);
        float gc = EQ_G_MIN + (EQ_G_MAX - EQ_G_MIN) * (s_pot_mv[k] - POT_MV_MIN) / (POT_MV_MAX - POT_MV_MIN);
        if (gc < EQ_G_MIN) gc = EQ_G_MIN;
        if (gc > EQ_G_MAX) gc = EQ_G_MAX;
        g[k] = s_g_db[k];
        if (fabsf(gc - s_g_db[k]) > POT_PASO_DB / 2 + POT_HISTERESIS_DB) {
            g[k] = POT_PASO_DB * roundf(gc / POT_PASO_DB);
            cambio = true;
        }
    }
    if (cambio) eq_aplicar(g, s_nivel_activo == false);
}

/* ======================= Modos de la interfaz (P12(a)) ======================= */
/* Maquina de estados de la UI:
 *   MONITOREAR --MODO--> REPRODUCIR --MODO--> GRABAR --MODO--> MONITOREAR
 *   REPRODUCIR: {detenido <-> sonando} con ACCION; SELECCION = archivo siguiente.
 *   GRABAR:     {listo <-> grabando} con ACCION;   SELECCION = formato WAV / IMA ADPCM.
 *   MONITOREAR: ACCION = EQ on/off; SELECCION = filtro siguiente (como en el P9).
 *   En cualquier modo: ACCION larga (>= 0.8 s) = EQ on/off, SELECCION larga = filtro, MODO largo = parar todo. */
typedef enum { MODO_MONITOREAR = 0, MODO_REPRODUCIR, MODO_GRABAR, MODO_N } modo_t;
static const char *NOMBRE_MODO[MODO_N] = { "monitorear", "reproducir", "grabar" };
static modo_t s_modo = MODO_MONITOREAR;
static int s_pista = 0;
static grab_formato_t s_formato_btn = GRAB_ADPCM;

static void iniciar_reproduccion(const char *ruta)
{
    if (s_salida == SALIDA_ARCHIVO && es_ocupado()) {   /* cambio de cancion: primero la rampa a 0 */
        s_salida = SALIDA_SILENCIO;
        vTaskDelay(pdMS_TO_TICKS(40));
    }
    s_salida = SALIDA_ARCHIVO;
    if (rep_reproducir(ruta) != 0) s_salida = SALIDA_SILENCIO;
}

static void parar_todo(void)
{
    if (s_salida == SALIDA_ARCHIVO) s_salida = SALIDA_SILENCIO;
    rep_parar();
}

static void reproducir_pista(int k)
{
    const int n = sd_cantidad() ? sd_cantidad() : sd_escanear(false);
    if (n == 0) { printf("No hay archivos .WAV ni .MP3 en la microSD\n"); return; }
    s_pista = ((k % n) + n) % n;
    char ruta[SD_NOMBRE_MAX + 8];
    snprintf(ruta, sizeof ruta, "%s/%.*s", SD_PUNTO, (int)(SD_NOMBRE_MAX - 1), sd_archivo(s_pista)->nombre);
    printf("Pista %d: %s\n", s_pista, sd_archivo(s_pista)->nombre);
    iniciar_reproduccion(ruta);
}

static void entrar_modo(modo_t m)
{
    parar_todo();
    s_modo = m;
    switch (m) {
    case MODO_MONITOREAR:
        s_salida = SALIDA_MONITOR;
        printf("Modo MONITOREAR: microfono -> filtro -> EQ -> parlante (ganancia %.1f dB). ACCION = EQ, SELECCION = filtro\n",
               s_ganancia_monitor_db);
        break;
    case MODO_REPRODUCIR:
        s_salida = SALIDA_SILENCIO;
        sd_escanear(true);
        printf("Modo REPRODUCIR: ACCION = reproducir/parar la pista %d, SELECCION = siguiente pista\n", s_pista);
        break;
    default:
        s_salida = SALIDA_SILENCIO;
        printf("Modo GRABAR (%s): ACCION = grabar/parar, SELECCION = cambiar formato\n",
               s_formato_btn == GRAB_ADPCM ? "IMA ADPCM" : "WAV PCM 16");
        break;
    }
}

typedef struct { int pin; int cuenta; bool presionado; bool largo; uint32_t ms; } boton_t;
static boton_t s_botones[3] = { { PIN_BTN_MODO, 0, false, false, 0 }, { PIN_BTN_ACCION, 0, false, false, 0 },
                                { PIN_BTN_SELECCION, 0, false, false, 0 } };
#define BOTON_LARGO_MS 800

static void iniciar_botones(void)
{
    gpio_config_t io = {
        .pin_bit_mask = (1ULL << PIN_BTN_MODO) | (1ULL << PIN_BTN_ACCION) | (1ULL << PIN_BTN_SELECCION),
        .mode = GPIO_MODE_INPUT, .pull_up_en = GPIO_PULLUP_ENABLE,
        .pull_down_en = GPIO_PULLDOWN_DISABLE, .intr_type = GPIO_INTR_DISABLE,
    };
    ESP_ERROR_CHECK(gpio_config(&io));
}

static void boton_eq(void)
{
    s_eq_activo = !s_eq_activo;
    printf("[boton ACCION] ecualizador %s\n", s_eq_activo ? "activado" : "desactivado");
}

static void boton_filtro(void)
{
    s_filtro = (filtro_t)((s_filtro + 1) % FILTRO_N);
    s_cambio_filtro = true;
    printf("[boton SELECCION] filtro: %s (%s)\n", NOMBRE_FILTRO[s_filtro], DESC_FILTRO[s_filtro]);
}

static void boton_corto(int k)
{
    if (k == 0) {
        printf("[boton MODO] modo: %s\n", NOMBRE_MODO[(s_modo + 1) % MODO_N]);
        entrar_modo((modo_t)((s_modo + 1) % MODO_N));
    } else if (k == 1) {
        if (s_modo == MODO_MONITOREAR) boton_eq();
        else if (s_modo == MODO_REPRODUCIR) {
            if (s_salida == SALIDA_ARCHIVO && es_ocupado()) { printf("[boton ACCION] parar\n"); parar_todo(); }
            else { printf("[boton ACCION] reproducir\n"); reproducir_pista(s_pista); }
        } else {
            if (es_ocupado()) { printf("[boton ACCION] parar la grabacion\n"); rep_parar(); }
            else { printf("[boton ACCION] grabar\n"); grab_archivo(0, s_formato_btn, GRAB_MIC, NULL); }
        }
    } else {
        if (s_modo == MODO_MONITOREAR) boton_filtro();
        else if (s_modo == MODO_REPRODUCIR) {
            const bool sonando = (s_salida == SALIDA_ARCHIVO && es_ocupado());
            printf("[boton SELECCION] pista siguiente\n");
            if (sonando) reproducir_pista(s_pista + 1);
            else {
                const int n = sd_cantidad() ? sd_cantidad() : sd_escanear(false);
                if (n) { s_pista = (s_pista + 1) % n; printf("Pista %d: %s\n", s_pista, sd_archivo(s_pista)->nombre); }
            }
        } else if (!es_ocupado()) {
            s_formato_btn = (s_formato_btn == GRAB_ADPCM) ? GRAB_WAV : GRAB_ADPCM;
            printf("[boton SELECCION] formato de grabacion: %s\n", s_formato_btn == GRAB_ADPCM ? "IMA ADPCM" : "WAV PCM 16");
        }
    }
}

static void boton_largo(int k)
{
    if (k == 0) { printf("[boton MODO largo] parar todo, silencio\n"); parar_todo(); s_salida = SALIDA_SILENCIO; }
    else if (k == 1) boton_eq();
    else boton_filtro();
}

/* Antirrebote por muestreo cada 20 ms: 2 lecturas seguidas en bajo = pulsacion. La accion corta va al soltar;
 * la larga, al cumplir 0.8 s apretado. */
static void revisar_botones(void)
{
    for (int k = 0; k < 3; k++) {
        boton_t *b = &s_botones[k];
        if (gpio_get_level(b->pin) == 0) {
            if (b->cuenta < 3) b->cuenta++;
            if (b->cuenta >= 2 && !b->presionado) { b->presionado = true; b->largo = false; b->ms = 0; }
            if (b->presionado) {
                b->ms += POT_PERIODO_MS;
                if (b->ms >= BOTON_LARGO_MS && !b->largo) { b->largo = true; boton_largo(k); }
            }
        } else {
            if (b->presionado && !b->largo) boton_corto(k);
            b->cuenta = 0;
            b->presionado = false;
        }
    }
}

/* ======================= Envio binario (protocolo del P7) ======================= */

static void enviar_s24le(const int32_t *x, size_t n)
{
    uint8_t buf[3 * 256];
    size_t i = 0;
    while (i < n) {
        size_t m = (n - i > 256) ? 256 : (n - i);
        for (size_t k = 0; k < m; k++) {
            int32_t v = x[i + k];
            buf[3 * k] = (uint8_t)(v & 0xFF);
            buf[3 * k + 1] = (uint8_t)((v >> 8) & 0xFF);
            buf[3 * k + 2] = (uint8_t)((v >> 16) & 0xFF);
        }
        uart_write_bytes(UART_NUM_0, (const char *)buf, 3 * m);
        i += m;
    }
}

static void enviar_float_s24le(const float *x, size_t n)
{
    int32_t tmp[256];
    size_t i = 0;
    while (i < n) {
        size_t m = (n - i > 256) ? 256 : (n - i);
        for (size_t k = 0; k < m; k++) {
            float v = x[i + k] * 8388608.0f;
            if (v > 8388607.0f) v = 8388607.0f;
            if (v < -8388608.0f) v = -8388608.0f;
            tmp[k] = (int32_t)lrintf(v);
        }
        enviar_s24le(tmp, m);
        i += m;
    }
}

static void comando_captura(float segundos, fuente_t fuente)
{
    if (grab_usa_cap()) { printf("El bufer de captura es ahora el anillo de grabacion: 'parar' primero\n"); return; }
    if (segundos < 0.05f) segundos = 0.05f;
    if (segundos > 120.0f) segundos = 120.0f;
    const int nbloques = (int)ceilf(segundos * s_fs / CAPTURA_BLOQUE);
    const bool nivel_antes = s_nivel_activo;
    s_nivel_activo = false;
    esp_log_level_set("*", ESP_LOG_NONE);
    printf("#CAPTURA fs=%d bloque=%d nbloques=%d formato=s24le fuente=%s ranura=%d hpf=%.1f\n",
           s_fs, CAPTURA_BLOQUE, nbloques, NOMBRE_FUENTE[fuente], s_ranura, s_hpf_fc);
    fflush(stdout);
    for (int k = 0; k < nbloques; k++) {
        s_cap_fuente = fuente;
        s_cap_indice = 0;
        xSemaphoreTake(s_cap_lista, 0);
        s_cap_activa = true;
        if (xSemaphoreTake(s_cap_lista, pdMS_TO_TICKS(5000)) != pdTRUE) {
            s_cap_activa = false;
            printf("#ERROR la captura no avanzo (I2S detenido?)\n");
            break;
        }
        printf("#BLOQUE %d\n", k);
        fflush(stdout);
        enviar_s24le(s_cap_buf, CAPTURA_BLOQUE);
        uart_wait_tx_done(UART_NUM_0, pdMS_TO_TICKS(5000));
    }
    printf("\n#FIN\n");
    fflush(stdout);
    esp_log_level_set("*", ESP_LOG_INFO);
    s_nivel_activo = nivel_antes;
}

/* ======================= P8(e): ciclos por muestra ======================= */

static float s_fir_coef[P8_FIR_NCOEF] __attribute__((aligned(16)));
static float s_fir_delay[P8_FIR_NCOEF + 4] __attribute__((aligned(16)));
static float s_bx[BENCH_N] __attribute__((aligned(16)));
static float s_by[BENCH_N] __attribute__((aligned(16)));
static float s_by2[BENCH_N] __attribute__((aligned(16)));

/* Biquad en forma directa II transpuesta, C propio (para comparar con esp-dsp). */
static void biquad_tdf2_c(const float *x, float *y, int n, const float *c, float *s)
{
    float s1 = s[0], s2 = s[1];
    for (int i = 0; i < n; i++) {
        float yn = c[0] * x[i] + s1;
        s1 = c[1] * x[i] - c[3] * yn + s2;
        s2 = c[2] * x[i] - c[4] * yn;
        y[i] = yn;
    }
    s[0] = s1; s[1] = s2;
}

typedef enum { B_FIR_AE32 = 0, B_FIR_ANSI, B_BQ_AE32, B_BQ_ANSI, B_BQ_TDF2_C, B_EQ_AE32, B_N } bench_t;
static const char *NOMBRE_BENCH[B_N] = {
    "FIR 65 coef. esp-dsp ae32 (ensamblador)", "FIR 65 coef. esp-dsp ansi (C generico)",
    "Biquad esp-dsp ae32 (ensamblador)", "Biquad esp-dsp ansi (C generico)",
    "Biquad TDF-II en C propio", "EQ 3 biquads ae32 + g_comp" };

static uint32_t medir_una(bench_t b, fir_f32_t *fir, float *w, eq_bank_t *eq)
{
    uint32_t t0 = 0, t1 = 0;
    portDISABLE_INTERRUPTS();
    switch (b) {
    case B_FIR_AE32:  t0 = esp_cpu_get_cycle_count(); dsps_fir_f32_ae32(fir, s_bx, s_by, BENCH_N); t1 = esp_cpu_get_cycle_count(); break;
    case B_FIR_ANSI:  t0 = esp_cpu_get_cycle_count(); dsps_fir_f32_ansi(fir, s_bx, s_by, BENCH_N); t1 = esp_cpu_get_cycle_count(); break;
    case B_BQ_AE32:   t0 = esp_cpu_get_cycle_count(); dsps_biquad_f32_ae32(s_bx, s_by, BENCH_N, (float *)p8_biquad_lp4k, w); t1 = esp_cpu_get_cycle_count(); break;
    case B_BQ_ANSI:   t0 = esp_cpu_get_cycle_count(); dsps_biquad_f32_ansi(s_bx, s_by, BENCH_N, (float *)p8_biquad_lp4k, w); t1 = esp_cpu_get_cycle_count(); break;
    case B_BQ_TDF2_C: t0 = esp_cpu_get_cycle_count(); biquad_tdf2_c(s_bx, s_by, BENCH_N, p8_biquad_lp4k, w); t1 = esp_cpu_get_cycle_count(); break;
    case B_EQ_AE32:
        t0 = esp_cpu_get_cycle_count();
        dsps_biquad_f32_ae32(s_bx, s_by, BENCH_N, eq->coef[0], eq->w[0]);
        dsps_biquad_f32_ae32(s_by, s_by2, BENCH_N, eq->coef[1], eq->w[1]);
        dsps_biquad_f32_ae32(s_by2, s_by, BENCH_N, eq->coef[2], eq->w[2]);
        for (int i = 0; i < BENCH_N; i++) s_by[i] *= eq->gcomp;
        t1 = esp_cpu_get_cycle_count();
        break;
    default: break;
    }
    portENABLE_INTERRUPTS();
    return t1 - t0;
}

static void comando_bench(void)
{
    memcpy(s_fir_coef, p8_fir_lp4k, sizeof(s_fir_coef));
    ruido_t rr; ruido_init(&rr, 1234u);
    ruido_generar(&rr, s_bx, BENCH_N, 0.5f);
    fir_f32_t fir;
    float w[2];
    eq_bank_t eq;
    const float g[3] = { 6.0f, -3.0f, 6.0f };
    eq3_calcular(&eq, g, (float)s_fs);
    printf("#BENCH n=%d repeticiones=%d cpu_mhz=%d fs=%d\n", BENCH_N, BENCH_REPETICIONES,
           (int)(esp_rom_get_cpu_ticks_per_us()), s_fs);
    for (int b = 0; b < B_N; b++) {
        uint32_t mn = UINT32_MAX;
        uint64_t suma = 0;
        for (int rep = 0; rep < BENCH_REPETICIONES; rep++) {
            dsps_fir_init_f32(&fir, s_fir_coef, s_fir_delay, P8_FIR_NCOEF);
            w[0] = w[1] = 0.0f;
            memset(eq.w, 0, sizeof(eq.w));
            uint32_t c = medir_una((bench_t)b, &fir, w, &eq);
            if (c < mn) mn = c;
            suma += c;
            vTaskDelay(1);                              /* deja correr a la UART y al watchdog */
        }
        const float cpm = (float)mn / BENCH_N;
        const float cpu = 100.0f * cpm * s_fs / (esp_rom_get_cpu_ticks_per_us() * 1e6f);
        printf("bench: %-40s | ciclos/muestra min %7.2f prom %7.2f | CPU a %d Hz: %5.2f %%\n",
               NOMBRE_BENCH[b], cpm, (float)suma / BENCH_REPETICIONES / BENCH_N, s_fs, cpu);
    }
    /* Coherencia numerica: ensamblador contra C generico */
    dsps_fir_init_f32(&fir, s_fir_coef, s_fir_delay, P8_FIR_NCOEF);
    dsps_fir_f32_ae32(&fir, s_bx, s_by, BENCH_N);
    dsps_fir_init_f32(&fir, s_fir_coef, s_fir_delay, P8_FIR_NCOEF);
    dsps_fir_f32_ansi(&fir, s_bx, s_by2, BENCH_N);
    float d1 = 0; for (int i = 0; i < BENCH_N; i++) d1 = fmaxf(d1, fabsf(s_by[i] - s_by2[i]));
    w[0] = w[1] = 0; dsps_biquad_f32_ae32(s_bx, s_by, BENCH_N, (float *)p8_biquad_lp4k, w);
    w[0] = w[1] = 0; dsps_biquad_f32_ansi(s_bx, s_by2, BENCH_N, (float *)p8_biquad_lp4k, w);
    float d2 = 0; for (int i = 0; i < BENCH_N; i++) d2 = fmaxf(d2, fabsf(s_by[i] - s_by2[i]));
    printf("bench: max |ae32 - ansi|: FIR %.3g, biquad %.3g\n", d1, d2);
    printf("bench: ultimo bloque de la tarea de audio: %lu ciclos (%.1f ciclos/muestra)\n",
           (unsigned long)s_ciclos_bloque, (float)s_ciclos_bloque / BLOQUE_AUDIO);
    printf("#FIN_BENCH\n");
}

/* ======================= P8(e) y P9(d): pruebas digitales ======================= */
/* Ruido blanco -> filtro (fir | biquad del P8(d), o el EQ actual) -> se envian entrada y salida.
 * Cabecera: #PRUEBA fs_diseno=.. bloque=.. nbloques=.. formato=s24le canales=2 tipo=.. g=..,..,..
 * Por bloque: "#BLOQUE k", 3*bloque bytes de la entrada y 3*bloque bytes de la salida. */
static void comando_prueba(const char *tipo, int nbloques)
{
    if (grab_usa_cap()) { printf("El bufer de captura es ahora el anillo de grabacion: 'parar' primero\n"); return; }
    int t;
    if (strcmp(tipo, "fir") == 0) t = 0;
    else if (strcmp(tipo, "biquad") == 0) t = 1;
    else if (strcmp(tipo, "eq") == 0) t = 2;
    else { printf("Uso: prueba <fir|biquad|eq> [nbloques]\n"); return; }
    if (nbloques < 1) nbloques = 1;
    if (nbloques > 64) nbloques = 64;

    float *x = (float *)s_cap_buf;                      /* reutiliza los 64 kB de la captura */
    float *y = x + PRUEBA_BLOQUE;
    static float t1[256], t2[256];
    fir_f32_t fir;
    float w[2] = { 0, 0 };
    eq_bank_t eq;
    memcpy(s_fir_coef, p8_fir_lp4k, sizeof(s_fir_coef));
    dsps_fir_init_f32(&fir, s_fir_coef, s_fir_delay, P8_FIR_NCOEF);
    memcpy(&eq, &s_bancos[s_activo], sizeof(eq));
    memset(eq.w, 0, sizeof(eq.w));
    const float amp = (t == 2) ? 0.15f : 0.5f;
    const int fs_diseno = (t == 2) ? s_fs : P8_FS_HZ;
    ruido_t rr; ruido_init(&rr, 20261031u);

    const bool nivel_antes = s_nivel_activo;
    s_nivel_activo = false;
    esp_log_level_set("*", ESP_LOG_NONE);
    printf("#PRUEBA fs_diseno=%d bloque=%d nbloques=%d formato=s24le canales=2 tipo=%s g=%.2f,%.2f,%.2f\n",
           fs_diseno, PRUEBA_BLOQUE, nbloques, tipo, eq.g_db[0], eq.g_db[1], eq.g_db[2]);
    fflush(stdout);
    for (int k = 0; k < nbloques; k++) {
        ruido_generar(&rr, x, PRUEBA_BLOQUE, amp);
        for (int i0 = 0; i0 < PRUEBA_BLOQUE; i0 += 256) {
            const float *xi = x + i0;
            float *yi = y + i0;
            if (t == 0) dsps_fir_f32(&fir, xi, yi, 256);
            else if (t == 1) dsps_biquad_f32(xi, yi, 256, (float *)p8_biquad_lp4k, w);
            else {
                dsps_biquad_f32(xi, t1, 256, eq.coef[0], eq.w[0]);
                dsps_biquad_f32(t1, t2, 256, eq.coef[1], eq.w[1]);
                dsps_biquad_f32(t2, yi, 256, eq.coef[2], eq.w[2]);
            }
        }
        printf("#BLOQUE %d\n", k);
        fflush(stdout);
        enviar_float_s24le(x, PRUEBA_BLOQUE);
        enviar_float_s24le(y, PRUEBA_BLOQUE);
        uart_wait_tx_done(UART_NUM_0, pdMS_TO_TICKS(5000));
    }
    printf("\n#FIN\n");
    fflush(stdout);
    esp_log_level_set("*", ESP_LOG_INFO);
    s_nivel_activo = nivel_antes;
}

/* ======================= Comandos ======================= */

static void imprimir_ayuda(void)
{
    printf("\nComandos (escribir y pulsar Enter):\n"
           "  ayuda | estado | diag | nivel\n"
           "  silencio | monitor [dB] | tono [f_Hz] [dBFS] | ruido [dBFS_RMS]   fuente de salida\n"
           "  filtro <ninguno|pasabajo|pasaalto|notch|pasabanda>                 filtro seleccionado\n"
           "  eq <graves> <medios> <agudos>   ganancias en dB (-12..12), activa el EQ\n"
           "  eq on | eq off | pots on | pots off | adc | limitador on|off\n"
           "  fs <16000|22050|24000|32000|44100|48000>   cambia la fs con rampa (P9(b), 11(d))\n"
           "  hpf <fc_Hz>                     paso-alto de entrada (0 = sin filtro)\n"
           "  bench | bench adpcm | bench dwt ciclos: esp-dsp (P8(e)), IMA ADPCM (10(d)), DWT (13(b))\n"
           "  prueba <fir|biquad|eq> [n]      ruido -> filtro -> PC (P8(e), P9(d))\n"
           "  captura <s> [cruda|hpf|salida]  audio a la PC (p7_captura_serial.m)\n"
           " P10-P11 (microSD):\n"
           "  sd [montar|desmontar]          estado de la tarjeta | ls   lista de .WAV y .MP3\n"
           "  reproducir <n|nombre>          WAV PCM, IMA ADPCM o MP3 -> filtro -> EQ -> parlante | parar\n"
           "  grabar <s> [wav|adpcm] [mic|salida]   s = 0: hasta 'parar'; mide la latencia de la microSD (10(a))\n"
           "  ram grabar [s] [adpcm|pcm] [mic|salida] | ram reproducir | ram liberar | ram   (10(e))\n"
           "  dac <f> [dBFS] | dac off       tono por el DAC interno de 8 bits, GPIO25 (11(e))\n"
           "  thd [f0]                       THD y THD+N del microfono (11(e))\n"
           "  bench lc3 [kbps] | lc3 <n|nombre> [kbps]   LC3 de esp_audio_codec: ciclos, memoria y WAV decodificado (10(f))\n"
           " P12-P13:\n"
           "  modo <monitorear|reproducir|grabar>   lo mismo que el pulsador MODO (12(a))\n"
           "  recursos [s]                   memoria, pilas y CPU por tarea y por nucleo (12(c))\n"
           "  latencia [distancia_cm]        rafaga por el parlante y retardo en el microfono (12(b))\n"
           "  estres <min> [paso_s] | estres parar   prueba de resistencia alternando modos (12(d))\n"
           "  wavelet on [db2|haar] | wavelet off    energia por nivel de lo que suena (13(c))\n"
           "Pulsadores: GPIO%d = MODO (monitorear/reproducir/grabar), GPIO%d = ACCION, GPIO%d = SELECCION;\n"
           "  ACCION larga = EQ on/off, SELECCION larga = filtro, MODO largo = parar todo. Pots: GPIO%d/%d/%d\n\n",
           PIN_BTN_MODO, PIN_BTN_ACCION, PIN_BTN_SELECCION, PIN_POT_GRAVES, PIN_POT_MEDIOS, PIN_POT_AGUDOS);
}

static void imprimir_estado(void)
{
    const eq_bank_t *b = &s_bancos[s_activo];
    printf("fs = %d Hz | modo = %s | salida = %s | ranura = %d | hpf = %.1f Hz | filtro = %s | EQ %s [%+.1f %+.1f %+.1f] dB, "
           "g_comp %+.1f dB | pots %s | limitador %s (%lu) | saturadas = %lu | DSP %.1f ciclos/muestra | "
           "RAM libre = %lu B\n",
           s_fs, NOMBRE_MODO[s_modo], NOMBRE_SALIDA[s_salida], s_ranura, s_hpf_fc, NOMBRE_FILTRO[s_filtro],
           s_eq_activo ? "on" : "off", b->g_db[0], b->g_db[1], b->g_db[2], 20.0f * log10f(b->gcomp),
           s_pots_activos ? "on" : "off", s_limitador_activo ? "on" : "off", (unsigned long)s_limitaciones,
           (unsigned long)s_saturadas, (float)s_ciclos_bloque / BLOQUE_AUDIO,
           (unsigned long)heap_caps_get_free_size(MALLOC_CAP_8BIT));
    rep_imprimir_estado();
    printf("microSD %s | DAC %s | wavelet %s\n", sd_montada() ? "montada" : "no montada", dac_activo() ? "on" : "off",
           wv_activo() ? "on" : "off");
}

static void comando_adc(void)
{
    printf("ADC1 (atenuacion 12 dB): raw de 12 bits y mV calibrados. Gira cada potenciometro.\n");
    for (int i = 0; i < 20; i++) {
        int raw[3]; float mv[3];
        for (int k = 0; k < 3; k++) mv[k] = leer_pot_mv(k, &raw[k]);
        printf("adc: GPIO%d raw %4d = %4.0f mV | GPIO%d raw %4d = %4.0f mV | GPIO%d raw %4d = %4.0f mV\n",
               s_pot_pin[0], raw[0], mv[0], s_pot_pin[1], raw[1], mv[1], s_pot_pin[2], raw[2], mv[2]);
        vTaskDelay(pdMS_TO_TICKS(250));
    }
}


/* ======================= P11(e): THD con el microfono ======================= */

static bool capturar_interno(fuente_t fu)
{
    if (grab_usa_cap()) { printf("El bufer de captura es ahora el anillo de grabacion: 'parar' primero\n"); return false; }
    s_cap_fuente = fu;
    s_cap_indice = 0;
    xSemaphoreTake(s_cap_lista, 0);
    s_cap_activa = true;
    if (xSemaphoreTake(s_cap_lista, pdMS_TO_TICKS(5000)) != pdTRUE) {
        s_cap_activa = false;
        printf("#ERROR la captura no avanzo\n");
        return false;
    }
    return true;
}

static void comando_thd(float f0)
{
    if (f0 <= 0.0f || f0 >= s_fs / 2) f0 = 1000.0f;
    printf("Midiendo THD de %.0f Hz con el microfono (%.2f s). Fuente actual: %s%s\n", f0, (double)CAPTURA_BLOQUE / s_fs,
           NOMBRE_SALIDA[s_salida], dac_activo() ? " + DAC interno" : "");
    if (capturar_interno(FUENTE_HPF)) thd_analizar(s_cap_buf, CAPTURA_BLOQUE, s_fs, f0);
}

/* ======================= P12(b): latencia microfono -> parlante ======================= */

static int comparar_int(const void *a, const void *b) { return *(const int *)a - *(const int *)b; }

static void comando_latencia(float dist_cm)
{
    if (grab_usa_cap() || es_ocupado()) { printf("Parar la grabacion o reproduccion primero ('parar')\n"); return; }
    const salida_t antes = s_salida;
    s_salida = SALIDA_SILENCIO;
    vTaskDelay(pdMS_TO_TICKS(150));
    const int fs = s_fs;
    latencia_rafaga(s_lat_rafaga, LAT_RAFAGA, fs);
    printf("#LATENCIA fs = %d Hz, rafaga de 2 kHz de %d muestras, captura de %d muestras, microfono a %.1f cm del parlante\n",
           fs, LAT_RAFAGA, CAPTURA_BLOQUE, dist_cm);
    int d[LAT_REPETICIONES], nok = 0;
    for (int k = 0; k < LAT_REPETICIONES; k++) {
        xSemaphoreTake(s_cap_lista, 0);
        s_lat_estado = 1;
        if (xSemaphoreTake(s_cap_lista, pdMS_TO_TICKS(3000)) != pdTRUE) { s_lat_estado = 0; printf("#ERROR sin audio\n"); break; }
        s_lat_estado = 0;
        float q = 0;
        const int l = latencia_retardo((const float *)s_cap_buf, CAPTURA_BLOQUE, s_lat_rafaga, LAT_RAFAGA, &q);
        if (l >= 0) {
            d[nok++] = l;
            printf("  medida %d: %d muestras = %.2f ms (pico/media de la correlacion %.1f)\n", k + 1, l, 1000.0 * l / fs, q);
        } else {
            printf("  medida %d: sin pico claro (pico/media %.1f): subir el volumen o acercar el microfono\n", k + 1, q);
        }
        vTaskDelay(pdMS_TO_TICKS(300));
    }
    if (nok > 0) {
        qsort(d, (size_t)nok, sizeof(int), comparar_int);
        const double total = 1000.0 * d[nok / 2] / fs, acus = dist_cm / 34300.0 * 1000.0;
        const double blq = 1000.0 * BLOQUE_AUDIO / fs, dma = 1000.0 * (DMA_DESCRIPTORES - 1) * DMA_TRAMAS / fs;
        const double proc = g_dsp.bloques ? (double)g_dsp.ciclos_suma / g_dsp.bloques / esp_rom_get_cpu_ticks_per_us() / 1000.0 : 0.0;
        printf("#LAT_RESULTADO ida y vuelta (mediana) %.2f ms | camino acustico %.2f ms -> latencia del sistema %.2f ms\n",
               total, acus, total - acus);
        printf("  aportes teoricos: bloque de entrada %.2f ms (%d muestras) + procesamiento %.3f ms + cola DMA de salida\n"
               "  hasta %.2f ms ((%d-1) x %d muestras) + filtros de diezmado e interpolacion de los conversores (<1 ms)\n",
               blq, BLOQUE_AUDIO, proc, dma, DMA_DESCRIPTORES, DMA_TRAMAS);
        printf("  En monitor, el microfono escucha al parlante con este mismo retardo: si la ganancia del lazo pasa de 0 dB\n"
               "  a alguna frecuencia, se acopla (pitido). Mitigar: menos ganancia, notch o HPF, alejar y orientar.\n");
    }
    s_salida = antes;
}

/* ======================= P12(d): prueba de resistencia ======================= */

typedef struct {
    bool activa;
    int64_t t0_us, fin_us, prox_us;
    uint32_t paso_s, pasos;
    int etapa, etapa_ant;
    uint32_t subdesbordes, perdidas, errores_es0, errores_i2s0, saturadas0;
    uint32_t pila_min[3];
} estres_t;
static estres_t s_es;

static const char *NOMBRE_ETAPA[] = { "monitor + EQ al azar", "tono a 16 kHz", "ruido a 44.1 kHz + pasabajo",
                                      "reproducir microSD", "grabar IMA ADPCM", "grabar en RAM", "RAM -> EQ + wavelet",
                                      "silencio, todo apagado" };
#define ESTRES_ETAPAS 8

static void estres_cerrar_etapa(void)
{
    if (s_es.etapa_ant == 3 || s_es.etapa_ant == 6) s_es.subdesbordes += g_rep.subdesbordes;
    if (s_es.etapa_ant == 4 || s_es.etapa_ant == 5) s_es.perdidas += g_grab.perdidas;
}

static void estres_pilas(void)
{
    TaskHandle_t h[3] = { s_h_audio, s_h_ui, rep_tarea() };
    for (int k = 0; k < 3; k++) {
        const uint32_t v = h[k] ? (uint32_t)uxTaskGetStackHighWaterMark(h[k]) : 0;
        if (v < s_es.pila_min[k]) s_es.pila_min[k] = v;
    }
}

static void estres_etapa(int e)
{
    estres_cerrar_etapa();
    parar_todo();
    for (int k = 0; k < 100 && es_ocupado(); k++) vTaskDelay(pdMS_TO_TICKS(10));
    s_es.etapa = e;
    switch (e) {
    case 0: {
        float g[3];
        for (int k = 0; k < 3; k++) g[k] = (float)((int)(esp_random() % 13) - 6);
        s_ganancia_monitor_db = -12.0f;
        s_eq_activo = true;
        eq_aplicar(g, false);
        s_filtro = (filtro_t)(esp_random() % FILTRO_N); s_cambio_filtro = true;
        s_salida = SALIDA_MONITOR;
        break; }
    case 1: s_fs_pedida = 16000; s_tono_f = 440.0f; s_tono_db = -20.0f; s_cambio_tono = true; s_salida = SALIDA_TONO; break;
    case 2: s_fs_pedida = 44100; s_ruido_dbfs = -30.0f; s_filtro = FILTRO_PASABAJO; s_cambio_filtro = true; s_salida = SALIDA_RUIDO; break;
    case 3:
        ram_liberar();   /* P12(d): liberar el bufer de 'grabar en RAM' antes de reproducir */
        if (sd_cantidad() > 0 || sd_escanear(false) > 0) reproducir_pista((int)s_es.pasos);
        else { s_salida = SALIDA_TONO; printf("(sin archivos en la microSD: tono)\n"); }
        break;
    case 4: s_salida = SALIDA_SILENCIO; grab_archivo((float)s_es.paso_s - 2.0f, GRAB_ADPCM, GRAB_MIC, SD_PUNTO "/ESTRES.WAV"); break;
    case 5: s_salida = SALIDA_SILENCIO; grab_ram(fminf(3.0f, s_es.paso_s / 2.0f), GRAB_ADPCM, GRAB_MIC); break;
    case 6: s_eq_activo = true; wv_activar(true, DWT_DB2); s_salida = SALIDA_ARCHIVO; rep_ram(); break;
    default:
        if (wv_activo()) wv_activar(false, DWT_DB2);
        s_eq_activo = false; s_filtro = FILTRO_NINGUNO; s_cambio_filtro = true; s_salida = SALIDA_SILENCIO;
        break;
    }
    s_es.etapa_ant = e;
}

static void estres_iniciar(float minutos, int paso_s)
{
    if (minutos <= 0) minutos = 30;
    if (paso_s < 10) paso_s = 10;
    memset(&s_es, 0, sizeof s_es);
    s_es.activa = true;
    s_es.paso_s = (uint32_t)paso_s;
    s_es.t0_us = esp_timer_get_time();
    s_es.fin_us = s_es.t0_us + (int64_t)(minutos * 60e6f);
    s_es.prox_us = s_es.t0_us;
    s_es.etapa_ant = -1;
    s_es.errores_i2s0 = g_dsp.errores_i2s;
    s_es.saturadas0 = s_saturadas;
    for (int k = 0; k < 3; k++) s_es.pila_min[k] = UINT32_MAX;
    s_rtc_estres = 1;
    printf("#ESTRES %.0f min, etapas de %d s (%d etapas en ciclo). 'estres parar' para terminar antes.\n", minutos, paso_s,
           ESTRES_ETAPAS);
}

static void estres_terminar(void)
{
    estres_cerrar_etapa();
    parar_todo();
    if (wv_activo()) wv_activar(false, DWT_DB2);
    s_salida = SALIDA_SILENCIO;
    s_es.activa = false;
    s_rtc_estres = 0;
    estres_pilas();
    const double min = (esp_timer_get_time() - s_es.t0_us) / 60e6;
    printf("#ESTRES_FIN %.1f min, %lu etapas | subdesbordes del I2S %lu bloques | muestras perdidas al grabar %lu | "
           "errores I2S %lu | saturaciones %lu | reinicios 0 (arranques registrados: %lu)\n", min, (unsigned long)s_es.pasos,
           (unsigned long)s_es.subdesbordes, (unsigned long)s_es.perdidas, (unsigned long)(g_dsp.errores_i2s - s_es.errores_i2s0),
           (unsigned long)(s_saturadas - s_es.saturadas0), (unsigned long)s_rtc_arranques);
    printf("  heap minima %lu B | pila libre minima: audio %lu, ui %lu, sd_io %lu B\n",
           (unsigned long)esp_get_minimum_free_heap_size(), (unsigned long)s_es.pila_min[0], (unsigned long)s_es.pila_min[1],
           (unsigned long)s_es.pila_min[2]);
}

static void estres_tick(void)
{
    if (!s_es.activa) return;
    const int64_t ahora = esp_timer_get_time();
    if (ahora >= s_es.fin_us) { estres_terminar(); return; }
    if (ahora < s_es.prox_us) return;
    s_es.prox_us = ahora + (int64_t)s_es.paso_s * 1000000;
    estres_pilas();
    const int e = (int)(s_es.pasos % ESTRES_ETAPAS);
    const uint32_t seg = (uint32_t)((ahora - s_es.t0_us) / 1000000);
    printf("#ESTRES %02lu:%02lu etapa %lu: %s | heap libre %lu (min %lu) B | subdesbordes %lu | perdidas %lu\n",
           (unsigned long)(seg / 60), (unsigned long)(seg % 60), (unsigned long)s_es.pasos + 1, NOMBRE_ETAPA[e],
           (unsigned long)esp_get_free_heap_size(), (unsigned long)esp_get_minimum_free_heap_size(),
           (unsigned long)s_es.subdesbordes, (unsigned long)s_es.perdidas);
    estres_etapa(e);
    s_es.pasos++;
}

static grab_fuente_t leer_fuente(const char *a) { return (a && !strcmp(a, "salida")) ? GRAB_SALIDA : GRAB_MIC; }

static void procesar_linea(char *linea)
{
    char *cmd = strtok(linea, " \t");
    if (cmd == NULL) return;
    char *a1 = strtok(NULL, " \t");
    char *a2 = strtok(NULL, " \t");
    char *a3 = strtok(NULL, " \t");
    char *a4 = strtok(NULL, " \t");

    if (!strcmp(cmd, "ayuda") || !strcmp(cmd, "help") || !strcmp(cmd, "?")) {
        imprimir_ayuda();
    } else if (!strcmp(cmd, "estado")) {
        imprimir_estado();
    } else if (!strcmp(cmd, "silencio")) {
        s_salida = SALIDA_SILENCIO; printf("Salida: silencio\n");
    } else if (!strcmp(cmd, "monitor")) {
        if (a1) s_ganancia_monitor_db = strtof(a1, NULL);
        if (s_ganancia_monitor_db > 20.0f) s_ganancia_monitor_db = 20.0f;
        if (s_salida == SALIDA_ARCHIVO) parar_todo();
        s_salida = SALIDA_MONITOR;
        printf("Salida: monitor, ganancia %.1f dB. Si se acopla (pitido), alejar el microfono o bajar la ganancia.\n",
               s_ganancia_monitor_db);
    } else if (!strcmp(cmd, "tono")) {
        float f = a1 ? strtof(a1, NULL) : TONO_F_HZ;
        float db = a2 ? strtof(a2, NULL) : TONO_NIVEL_DBFS;
        if (f <= 0.0f || f >= s_fs / 2) { printf("Frecuencia fuera de rango (0 a %d Hz)\n", s_fs / 2); return; }
        if (db > 0.0f) db = 0.0f;
        if (s_salida == SALIDA_ARCHIVO) parar_todo();
        s_tono_f = f; s_tono_db = db; s_cambio_tono = true; s_salida = SALIDA_TONO;
        printf("Salida: tono de %.1f Hz a %.1f dBFS de pico\n", f, db);
    } else if (!strcmp(cmd, "ruido")) {
        float db = a1 ? strtof(a1, NULL) : -20.0f;
        if (db > -6.0f) db = -6.0f;
        if (s_salida == SALIDA_ARCHIVO) parar_todo();
        s_ruido_dbfs = db; s_salida = SALIDA_RUIDO;
        printf("Salida: ruido blanco a %.1f dBFS RMS\n", db);
    } else if (!strcmp(cmd, "filtro") && a1) {
        for (int k = 0; k < FILTRO_N; k++) {
            if (!strcmp(a1, NOMBRE_FILTRO[k])) {
                s_filtro = (filtro_t)k; s_cambio_filtro = true;
                printf("Filtro: %s (%s)\n", NOMBRE_FILTRO[k], DESC_FILTRO[k]);
                return;
            }
        }
        printf("Filtro desconocido. Opciones: ninguno pasabajo pasaalto notch pasabanda\n");
    } else if (!strcmp(cmd, "eq") && a1 && (!strcmp(a1, "on") || !strcmp(a1, "off"))) {
        s_eq_activo = !strcmp(a1, "on");
        printf("Ecualizador %s\n", s_eq_activo ? "activado" : "desactivado");
    } else if (!strcmp(cmd, "eq") && a1 && a2 && a3) {
        float g[3] = { strtof(a1, NULL), strtof(a2, NULL), strtof(a3, NULL) };
        if (s_pots_activos) { s_pots_activos = false; printf("(potenciometros desactivados: mandan los valores escritos)\n"); }
        s_eq_activo = true;
        eq_aplicar(g, true);
    } else if (!strcmp(cmd, "pots") && a1) {
        s_pots_activos = !strcmp(a1, "on");
        if (s_pots_activos) { s_pot_mv[0] = s_pot_mv[1] = s_pot_mv[2] = -1; s_eq_activo = true; }
        printf("Potenciometros %s\n", s_pots_activos ? "activados (y EQ activado)" : "desactivados");
    } else if (!strcmp(cmd, "adc")) {
        comando_adc();
    } else if (!strcmp(cmd, "limitador") && a1) {
        s_limitador_activo = !strcmp(a1, "on");
        printf("Limitador %s\n", s_limitador_activo ? "activado" : "desactivado");
    } else if (!strcmp(cmd, "fs") && a1) {
        int fs = atoi(a1);
        if (!fs_admitida(fs)) { printf("fs admitidas: 16000 22050 24000 32000 44100 48000\n"); return; }
        s_fs_pedida = fs;
        printf("Cambiando fs a %d Hz...\n", fs);
    } else if (!strcmp(cmd, "hpf") && a1) {
        float fc = strtof(a1, NULL);
        if (fc < 0.0f || fc > 1000.0f) { printf("fc fuera de rango (0 a 1000 Hz)\n"); return; }
        s_hpf_fc = fc; s_cambio_hpf = true;
        printf("Paso-alto de entrada: %s", fc > 0 ? "activado" : "desactivado\n");
        if (fc > 0) printf(", fc = %.1f Hz\n", fc);
    } else if (!strcmp(cmd, "nivel")) {
        s_nivel_activo = !s_nivel_activo;
        printf("Medidor de nivel %s\n", s_nivel_activo ? "activado" : "desactivado");
    } else if (!strcmp(cmd, "bench")) {
        if (a1 && !strcmp(a1, "adpcm")) bench_adpcm();
        else if (a1 && !strcmp(a1, "dwt")) bench_dwt();
        else if (a1 && !strcmp(a1, "lc3")) lc3_bench(a2 ? atoi(a2) : 128);
        else comando_bench();
    } else if (!strcmp(cmd, "prueba") && a1) {
        comando_prueba(a1, a2 ? atoi(a2) : 16);
    } else if (!strcmp(cmd, "captura") && a1) {
        fuente_t fu = FUENTE_CRUDA;
        if (a2 && !strcmp(a2, "hpf")) fu = FUENTE_HPF;
        if (a2 && !strcmp(a2, "salida")) fu = FUENTE_SALIDA;
        comando_captura(strtof(a1, NULL), fu);
    } else if (!strcmp(cmd, "diag")) {
        printf("Palabras I2S crudas (hex) de las ultimas muestras:\n");
        for (int r = 0; r < 2; r++) {
            printf("  ranura %d:", r);
            for (int k = 0; k < 4; k++) printf(" %08lx", (unsigned long)(uint32_t)s_diag[r][k]);
            printf("%s\n", r == s_ranura ? "   <- microfono" : "");
        }
        printf("  (con L/R a GND el microfono debe estar en la ranura 0)\n");
    /* ---------------- P10-P11 ---------------- */
    } else if (!strcmp(cmd, "sd")) {
        if (a1 && !strcmp(a1, "montar")) { if (sd_montar() == 0) sd_info(); }
        else if (a1 && !strcmp(a1, "desmontar")) { parar_todo(); vTaskDelay(pdMS_TO_TICKS(100)); sd_desmontar(); }
        else sd_info();
    } else if (!strcmp(cmd, "ls")) {
        sd_escanear(true);
    } else if ((!strcmp(cmd, "reproducir") || !strcmp(cmd, "play")) && a1) {
        char ruta[SD_NOMBRE_MAX + 8];
        if (sd_ruta(a1, ruta, sizeof ruta) != 0) { printf("No existe '%s' (ver 'ls')\n", a1); return; }
        if (isdigit((unsigned char)a1[0])) s_pista = atoi(a1);
        s_modo = MODO_REPRODUCIR;
        iniciar_reproduccion(ruta);
    } else if (!strcmp(cmd, "parar") || !strcmp(cmd, "stop")) {
        parar_todo();
        printf("Parado\n");
    } else if (!strcmp(cmd, "grabar") && a1) {
        const grab_formato_t f = (a2 && !strcmp(a2, "adpcm")) ? GRAB_ADPCM : GRAB_WAV;
        s_modo = MODO_GRABAR;
        grab_archivo(strtof(a1, NULL), f, leer_fuente(a3), NULL);
    } else if (!strcmp(cmd, "ram")) {
        if (a1 && !strcmp(a1, "grabar")) {
            const grab_formato_t f = (a3 && !strcmp(a3, "pcm")) ? GRAB_WAV : GRAB_ADPCM;
            grab_ram(a2 ? strtof(a2, NULL) : 5.0f, f, leer_fuente(a4));
        } else if (a1 && !strcmp(a1, "reproducir")) {
            if (rep_ram() == 0) s_salida = SALIDA_ARCHIVO;
        } else if (a1 && !strcmp(a1, "liberar")) {
            parar_todo(); ram_liberar(); printf("RAM liberada\n");
        } else {
            ram_info();
        }
    } else if (!strcmp(cmd, "dac") && a1) {
        if (!strcmp(a1, "off")) dac_parar();
        else {
            if (s_salida != SALIDA_SILENCIO) { parar_todo(); s_salida = SALIDA_SILENCIO; printf("(MAX98357A en silencio)\n"); }
            dac_tono(strtof(a1, NULL), a2 ? strtof(a2, NULL) : -6.0f);
        }
    } else if (!strcmp(cmd, "lc3") && a1) {
        char ruta[SD_NOMBRE_MAX + 8];
        if (sd_ruta(a1, ruta, sizeof ruta) != 0) { printf("No existe '%s' (ver 'ls')\n", a1); return; }
        lc3_archivo(ruta, a2 ? atoi(a2) : 128);
    } else if (!strcmp(cmd, "thd")) {
        comando_thd(a1 ? strtof(a1, NULL) : 1000.0f);
    /* ---------------- P12-P13 ---------------- */
    } else if (!strcmp(cmd, "modo") && a1) {
        for (int k = 0; k < MODO_N; k++) if (!strcmp(a1, NOMBRE_MODO[k])) { entrar_modo((modo_t)k); return; }
        printf("Modos: monitorear reproducir grabar\n");
    } else if (!strcmp(cmd, "recursos")) {
        recursos_imprimir(a1 ? strtof(a1, NULL) : 2.0f);
    } else if (!strcmp(cmd, "latencia")) {
        comando_latencia(a1 ? strtof(a1, NULL) : 10.0f);
    } else if (!strcmp(cmd, "estres") && a1) {
        if (!strcmp(a1, "parar")) { if (s_es.activa) estres_terminar(); }
        else estres_iniciar(strtof(a1, NULL), a2 ? atoi(a2) : 20);
    } else if (!strcmp(cmd, "wavelet") && a1) {
        if (!strcmp(a1, "off")) wv_activar(false, DWT_DB2);
        else wv_activar(true, (a2 && !strcmp(a2, "haar")) ? DWT_HAAR : DWT_DB2);
    } else {
        printf("Comando desconocido: '%s'. Escribir 'ayuda'.\n", cmd);
    }
}

static void tarea_ui(void *arg)
{
    char linea[96];
    size_t len = 0;
    uint32_t sec_impresa = s_nivel_secuencia, fin_visto = g_rep.fin_secuencia;
    TickType_t ultimo_pot = xTaskGetTickCount();
    imprimir_ayuda();
    imprimir_estado();
    printf("LISTO\n");

    for (;;) {
        uint8_t c;
        int r = uart_read_bytes(UART_NUM_0, &c, 1, pdMS_TO_TICKS(POT_PERIODO_MS));
        if (r == 1) {
            if (c == '\r' || c == '\n') {
                if (len > 0) { linea[len] = '\0'; printf("> %s\n", linea); procesar_linea(linea); len = 0; }
            } else if (c == 8 || c == 127) {
                if (len > 0) len--;
            } else if (len < sizeof(linea) - 1 && c >= 32 && c < 127) {
                linea[len++] = (char)c;
            }
        }
        if (s_fs_cambio) {                              /* la fs cambio: recalcular el EQ */
            s_fs_cambio = false;
            float g[3] = { s_g_db[0], s_g_db[1], s_g_db[2] };
            eq_aplicar(g, true);
            printf("fs = %d Hz: I2S reconfigurado; HPF, filtro, tono y EQ recalculados\n", s_fs);
        }
        if (g_rep.fin_secuencia != fin_visto) {         /* termino una reproduccion */
            fin_visto = g_rep.fin_secuencia;
            if (s_salida == SALIDA_ARCHIVO && !es_ocupado()) s_salida = SALIDA_SILENCIO;
        }
        if (xTaskGetTickCount() - ultimo_pot >= pdMS_TO_TICKS(POT_PERIODO_MS)) {
            ultimo_pot = xTaskGetTickCount();
            revisar_botones();
            if (s_pots_activos) actualizar_pots();
        }
        wv_procesar();
        estres_tick();
        if (s_nivel_activo && s_nivel_secuencia != sec_impresa) {
            nivel_t ni, no;
            portENTER_CRITICAL(&s_mux);
            ni = s_nivel_entrada; no = s_nivel_salida; sec_impresa = s_nivel_secuencia;
            portEXIT_CRITICAL(&s_mux);
            printf("nivel: entrada RMS %6.1f dBFS pico %6.1f | salida RMS %6.1f dBFS pico %6.1f | DSP %.1f ciclos/muestra\n",
                   ni.rms_dbfs, ni.pico_dbfs, no.rms_dbfs, no.pico_dbfs, (float)s_ciclos_bloque / BLOQUE_AUDIO);
        }
    }
}

/* ======================= Pantalla OLED (extension; I2C en GPIO21/22) =======================
 * Tarea de baja prioridad en el nucleo 0: solo LEE el estado (modo, fs, filtro, EQ, niveles) y lo muestra.
 * Si la pantalla no responde, la tarea termina y el resto del sistema sigue igual. */
static void tarea_oled(void *arg)
{
    (void)arg;
    if (oled_iniciar(PIN_OLED_SDA, PIN_OLED_SCL, OLED_COL_OFFSET, OLED_ROTAR_180) != 0) {
        printf("OLED: no responde en 0x3C ni 0x3D (SDA=%d, SCL=%d); se sigue sin pantalla\n", PIN_OLED_SDA, PIN_OLED_SCL);
        vTaskDelete(NULL);
    }
    printf("OLED: pantalla 128x64 iniciada (SDA=%d, SCL=%d)\n", PIN_OLED_SDA, PIN_OLED_SCL);
    char t[24], nombre[16];
    for (;;) {
        nivel_t ni, no;
        portENTER_CRITICAL(&s_mux);
        ni = s_nivel_entrada; no = s_nivel_salida;
        portEXIT_CRITICAL(&s_mux);

        oled_limpiar();
        oled_texto(0, 0, "MT417 Lab 3-4 | PDS");
        snprintf(t, sizeof t, "Modo: %s", NOMBRE_MODO[s_modo]);
        oled_texto(0, 1, t);
        snprintf(t, sizeof t, "fs %d %s", s_fs, NOMBRE_FILTRO[s_filtro]);
        oled_texto(0, 2, t);
        if (s_eq_activo) snprintf(t, sizeof t, "EQ%+4.0f%+4.0f%+4.0f %s", s_g_db[0], s_g_db[1], s_g_db[2], s_pots_activos ? "pot" : "dB");
        else             snprintf(t, sizeof t, "EQ off%s", s_pots_activos ? "  pots on" : "");
        oled_texto(0, 3, t);
        if (g_grab.activa) {
            oled_texto(0, 4, "Grabando...");
        } else if (g_rep.estado == REP_SONANDO) {
            memcpy(nombre, g_rep.nombre, sizeof nombre - 1);
            nombre[sizeof nombre - 1] = '\0';
            snprintf(t, sizeof t, "> %s", nombre);
            oled_texto(0, 4, t);
        } else {
            oled_texto(0, 4, "E/S libre");
        }
        const float ri = fmaxf(ni.rms_dbfs, -99.9f), ro = fmaxf(no.rms_dbfs, -99.9f);
        oled_texto(0, 5, "In");
        oled_barra(5, 20, 127, (ri + 80.0f) / 80.0f);     /* escala de -80 a 0 dBFS */
        oled_texto(0, 6, "Out");
        oled_barra(6, 20, 127, (ro + 80.0f) / 80.0f);
        snprintf(t, sizeof t, "%5.1f %5.1f dBFS", ri, ro);
        oled_texto(0, 7, t);
        oled_actualizar();
        vTaskDelay(pdMS_TO_TICKS(OLED_PERIODO_MS));
    }
}

/* ======================= Arranque ======================= */

void app_main(void)
{
    ESP_ERROR_CHECK(uart_driver_install(UART_NUM_0, 1024, 8192, 0, NULL, 0));
    USAR_DRIVER_UART_EN_STDIO();
    setvbuf(stdout, NULL, _IONBF, 0);

    const esp_app_desc_t *app = esp_app_get_description();
    printf("\n=== MT417 Lab 3-4 - firmware sistema (P8-P13) | version %s ===\n", app->version);
    printf("ESP-IDF %s | fs = %d Hz | bloque = %d muestras\n", esp_get_idf_version(), FS_HZ, BLOQUE_AUDIO);
    printf("Pines: MIC SCK=%d WS=%d SD=%d | AMP BCLK=%d LRC=%d DIN=%d | POT %d/%d/%d | BTN %d/%d/%d | microSD %d/%d/%d CS=%d\n",
           PIN_MIC_SCK, PIN_MIC_WS, PIN_MIC_SD, PIN_AMP_BCLK, PIN_AMP_LRC, PIN_AMP_DIN,
           PIN_POT_GRAVES, PIN_POT_MEDIOS, PIN_POT_AGUDOS, PIN_BTN_MODO, PIN_BTN_ACCION, PIN_BTN_SELECCION,
           PIN_SD_SCK, PIN_SD_MISO, PIN_SD_MOSI, PIN_SD_CS);

    /* P12(d): registro de reinicios */
    const esp_reset_reason_t motivo = esp_reset_reason();
    if (s_rtc_magia != RTC_MAGIA) { s_rtc_magia = RTC_MAGIA; s_rtc_arranques = 0; s_rtc_estres = 0; }
    s_rtc_arranques++;
    printf("Arranque %lu desde el ultimo encendido | motivo: %s\n", (unsigned long)s_rtc_arranques, nombre_reinicio(motivo));
    if (s_rtc_estres) {
        printf("#ESTRES_FALLO el ESP32 se reinicio DURANTE la prueba de resistencia (motivo: %s)\n", nombre_reinicio(motivo));
        s_rtc_estres = 0;
    }

    s_cap_buf = heap_caps_malloc(CAPTURA_BLOQUE * sizeof(int32_t), MALLOC_CAP_8BIT);
    s_cap_lista = xSemaphoreCreateBinary();
    if (s_cap_buf == NULL || s_cap_lista == NULL) {
        ESP_LOGE(TAG, "Sin memoria para el bufer de captura (%d B)", (int)(CAPTURA_BLOQUE * sizeof(int32_t)));
        abort();
    }
    /* EQ plano en los dos bancos */
    const float g0[3] = { 0.0f, 0.0f, 0.0f };
    eq3_calcular(&s_bancos[0], g0, FS_HZ);
    eq3_calcular(&s_bancos[1], g0, FS_HZ);
    memset(s_bancos[0].w, 0, sizeof(s_bancos[0].w));
    memset(s_bancos[1].w, 0, sizeof(s_bancos[1].w));

    iniciar_adc();
    iniciar_botones();
    iniciar_i2s();
    rep_iniciar();
    if (sd_montar() != 0) printf("(se puede seguir sin microSD; 'sd montar' para reintentar)\n");
    xTaskCreatePinnedToCore(tarea_audio, "audio", PILA_AUDIO, NULL, configMAX_PRIORITIES - 2, &s_h_audio, 1);
    vTaskDelay(pdMS_TO_TICKS(600));
    xTaskCreatePinnedToCore(tarea_ui, "ui", PILA_UI, NULL, PRIORIDAD_UI, &s_h_ui, 0);
    xTaskCreatePinnedToCore(tarea_oled, "oled", PILA_OLED, NULL, PRIORIDAD_OLED, NULL, 0);   /* extension */
}

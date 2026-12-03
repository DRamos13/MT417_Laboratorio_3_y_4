/*
 * MT417 - firmware "sistema": mediciones de P10(d), P11(e), P12(b,c) y P13(b,c). Ver mediciones.h.
 */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <math.h>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_cpu.h"
#include "esp_rom_sys.h"
#include "esp_heap_caps.h"
#include "esp_system.h"
#include "driver/gptimer.h"
#include "driver/dac_oneshot.h"
#include "sdkconfig.h"

#include "config_sistema.h"
#include "sistema.h"
#include "mediciones.h"
#include "reproductor.h"
#include "ima_adpcm.h"
#include "wav_io.h"
#include "dwt.h"
#include "senal_prueba.h"

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

static float mhz(void) { return (float)esp_rom_get_cpu_ticks_per_us(); }

/* ======================= 10(d): IMA ADPCM en el ESP32 ======================= */


void bench_adpcm(void)
{
    const size_t nb = SENAL_PRUEBA_BLOQUES;
    const size_t n = nb * IMA_MUESTRAS_BLOQUE;

    /*
     * Solo reservamos en heap la señal original.
     * La señal comprimida y la reconstruida se
     * procesan bloque por bloque.
     */
    int16_t *x = malloc(n * sizeof(int16_t));

    uint8_t b[IMA_BLOQUE_BYTES];
    int16_t y[IMA_MUESTRAS_BLOQUE];

    if (!x) {
        printf("#ERROR bench adpcm: sin memoria para x\n");
        return;
    }

    senal_prueba(x, n);

    uint32_t cmin = UINT32_MAX;
    uint32_t dmin = UINT32_MAX;

    uint64_t csum = 0;
    uint64_t dsum = 0;

    double e = 0.0;
    double s = 0.0;

    uint32_t ad = 1;

    for (int rep = 0; rep < 3; rep++) {
        ima_estado_t st;
        ima_iniciar(&st);

        for (size_t k = 0; k < nb; k++) {

            const int16_t *entrada =
                x + k * IMA_MUESTRAS_BLOQUE;

            /* Medir codificacion */
            portDISABLE_INTERRUPTS();

            const uint32_t c0 = esp_cpu_get_cycle_count();

            ima_codificar_bloque(
                &st,
                entrada,
                IMA_MUESTRAS_BLOQUE,
                b
            );

            const uint32_t c =
                esp_cpu_get_cycle_count() - c0;

            portENABLE_INTERRUPTS();

            if (c < cmin) cmin = c;
            if (rep == 2) csum += c;

            /* Medir decodificacion */
            portDISABLE_INTERRUPTS();

            const uint32_t d0 = esp_cpu_get_cycle_count();

            ima_decodificar_bloque(
                b,
                IMA_BLOQUE_BYTES,
                y
            );

            const uint32_t d =
                esp_cpu_get_cycle_count() - d0;

            portENABLE_INTERRUPTS();

            if (d < dmin) dmin = d;
            if (rep == 2) dsum += d;

            /*
             * Calcular calidad y checksum
             * solamente en la ultima repeticion.
             */
            if (rep == 2) {
                for (size_t i = 0;
                     i < IMA_MUESTRAS_BLOQUE;
                     i++) {

                    const double err =
                        (double)entrada[i] - y[i];

                    e += err * err;

                    s += (double)entrada[i] *
                         entrada[i];
                }

                /* Adler-32 incremental */
                ad = mt417_adler32(
                    b,
                    IMA_BLOQUE_BYTES,
                    ad
                );
            }
        }

        vTaskDelay(1);
    }

    const float cm = (float)csum / n;
    const float dm = (float)dsum / n;

    printf(
        "#BENCH_ADPCM %u bloques x %d = %u muestras | CPU %d MHz\n",
        (unsigned)nb,
        IMA_MUESTRAS_BLOQUE,
        (unsigned)n,
        (int)mhz()
    );

    printf(
        "  codificacion: min %.1f, media %.1f ciclos/muestra -> CPU a 16 kHz %.2f %%, a 44.1 kHz %.2f %%\n",
        (float)cmin / IMA_MUESTRAS_BLOQUE,
        cm,
        100.0f * cm * 16000 / (mhz() * 1e6f),
        100.0f * cm * 44100 / (mhz() * 1e6f)
    );

    printf(
        "  decodificacion: min %.1f, media %.1f ciclos/muestra -> CPU a 16 kHz %.2f %%, a 44.1 kHz %.2f %%\n",
        (float)dmin / IMA_MUESTRAS_BLOQUE,
        dm,
        100.0f * dm * 16000 / (mhz() * 1e6f),
        100.0f * dm * 44100 / (mhz() * 1e6f)
    );

    printf(
        "  SNR codificar->decodificar %.2f dB (PC %.2f) | Adler-32 0x%08lX (PC 0x%08lX) -> %s\n",
        e > 0.0 ? 10.0 * log10(s / e) : 0.0,
        SENAL_PRUEBA_SNR_PC,
        (unsigned long)ad,
        (unsigned long)SENAL_PRUEBA_ADLER_PC,
        ad == SENAL_PRUEBA_ADLER_PC
            ? "IDENTICO A LA PC"
            : "DISTINTO (revisar)"
    );

    printf(
        "  WAV PCM 16: 0 ciclos (copia) y 2 B/muestra | IMA: %.4f B/muestra (%.4f:1)\n#FIN_BENCH\n",
        (double)IMA_BLOQUE_BYTES /
            IMA_MUESTRAS_BLOQUE,
        2.0 * IMA_MUESTRAS_BLOQUE /
            IMA_BLOQUE_BYTES
    );

    free(x);
}

/* ======================= 13(b): DWT en el ESP32 ======================= */

typedef enum { DW_DIR = 0, DW_INV, DW_DIR_CONV, DW_INV_CONV } dw_op_t;

static uint32_t dw_medir(dw_op_t op, dwt_tipo_t t, float *x, float *c, float *y, float *tmp, const float *x0)
{
    uint32_t mn = UINT32_MAX;
    for (int r = 0; r < 20; r++) {
        memcpy(x, x0, WV_N * sizeof(float));
        if (op == DW_INV) dwt_directa(x, WV_N, WV_J, t, tmp);
        if (op == DW_INV_CONV) { dwt_directa_conv(x0, c, WV_N, WV_J, t, tmp); }
        portDISABLE_INTERRUPTS();
        const uint32_t c0 = esp_cpu_get_cycle_count();
        switch (op) {
        case DW_DIR:      dwt_directa(x, WV_N, WV_J, t, tmp); break;
        case DW_INV:      dwt_inversa(x, WV_N, WV_J, t, tmp); break;
        case DW_DIR_CONV: dwt_directa_conv(x, c, WV_N, WV_J, t, tmp); break;
        case DW_INV_CONV: dwt_inversa_conv(c, y, WV_N, WV_J, t, tmp); break;
        }
        const uint32_t k = esp_cpu_get_cycle_count() - c0;
        portENABLE_INTERRUPTS();
        if (k < mn) mn = k;
    }
    return mn;
}

void bench_dwt(void)
{
    float *x0 = malloc(WV_N * sizeof(float)), *x = malloc(WV_N * sizeof(float));
    float *c = malloc(WV_N * sizeof(float)), *y = malloc(WV_N * sizeof(float)), *tmp = malloc(WV_N * sizeof(float));
    if (!x0 || !x || !c || !y || !tmp) { printf("#ERROR bench dwt: sin memoria\n"); goto fin; }
    uint32_t s = 12345u;
    for (int i = 0; i < WV_N; i++) { s = s * 1664525u + 1013904223u; x0[i] = ((int32_t)(s >> 8) - 8388608) / 16777216.0f; }
    printf("#BENCH_DWT N = %d, J = %d, extension periodica, float | CPU %d MHz\n", WV_N, WV_J, (int)mhz());
    static const char *NOM[2] = { "Haar", "db2 " };
    for (int t = 0; t < 2; t++) {
        const dwt_tipo_t tp = (dwt_tipo_t)t;
        const uint32_t d = dw_medir(DW_DIR, tp, x, c, y, tmp, x0), i = dw_medir(DW_INV, tp, x, c, y, tmp, x0);
        const uint32_t dc = dw_medir(DW_DIR_CONV, tp, x, c, y, tmp, x0), ic = dw_medir(DW_INV_CONV, tp, x, c, y, tmp, x0);
        /* reconstruccion y equivalencia */
        memcpy(x, x0, sizeof(float) * WV_N);
        dwt_directa(x, WV_N, WV_J, tp, tmp);
        dwt_directa_conv(x0, c, WV_N, WV_J, tp, tmp);
        float eq = 0, er = 0;
        for (int k = 0; k < WV_N; k++) eq = fmaxf(eq, fabsf(x[k] - c[k]));
        dwt_inversa(x, WV_N, WV_J, tp, tmp);
        for (int k = 0; k < WV_N; k++) er = fmaxf(er, fabsf(x[k] - x0[k]));
        const long fl = dwt_flops(WV_N, WV_J, tp, 0), flc = dwt_flops(WV_N, WV_J, tp, 1);
        printf("  %s lifting: directa %6lu + inversa %6lu ciclos (%.2f ciclos/muestra ida y vuelta, %.2f ciclos/flop)\n", NOM[t],
               (unsigned long)d, (unsigned long)i, (float)(d + i) / WV_N, (float)d / fl);
        printf("       conv.:   directa %6lu + inversa %6lu ciclos -> convolucion / lifting = %.2f (flops %.2f)\n",
               (unsigned long)dc, (unsigned long)ic, (float)(dc + ic) / (d + i), (float)flc / fl);
        printf("       max|x - IDWT(DWT(x))| = %.2e | max|lifting - convolucion| = %.2e | CPU ida y vuelta: %.3f %% a 16 kHz, %.3f %% a 44.1 kHz\n",
               er, eq, 100.0f * (d + i) * 16000.0f / WV_N / (mhz() * 1e6f), 100.0f * (d + i) * 44100.0f / WV_N / (mhz() * 1e6f));
        vTaskDelay(1);
    }
    /* db2 anula las rectas: en una rampa solo queda el detalle del borde periodico */
    for (int k = 0; k < WV_N; k++) x[k] = (float)k / WV_N;
    dwt_directa(x, WV_N, 1, DWT_DB2, tmp);
    int nz = 0;
    for (int k = WV_N / 2; k < WV_N; k++) if (fabsf(x[k]) > 1e-4f) nz++;
    printf("  rampa, 1 nivel db2: %d de %d detalles distintos de 0 (en MATLAB y en la PC: 1, el del borde)\n#FIN_BENCH\n", nz, WV_N / 2);
fin:
    free(x0); free(x); free(c); free(y); free(tmp);
}

/* ======================= 13(c): energia por nivel en tiempo real ======================= */

static float *s_wv_acum = NULL, *s_wv_trama = NULL, *s_wv_trab = NULL, *s_wv_tmp = NULL;
static volatile bool s_wv_on = false, s_wv_lista = false;
static size_t s_wv_pos = 0;
static dwt_tipo_t s_wv_tipo = DWT_DB2;
static double s_wv_e[WV_J + 1];
static uint32_t s_wv_tramas = 0;
static uint64_t s_wv_ciclos = 0;

bool wv_activo(void) { return s_wv_on; }

int wv_activar(bool on, dwt_tipo_t tipo)
{
    if (!on) {
        s_wv_on = false;
        vTaskDelay(pdMS_TO_TICKS(30));
        free(s_wv_acum); free(s_wv_trama); free(s_wv_trab); free(s_wv_tmp);
        s_wv_acum = s_wv_trama = s_wv_trab = s_wv_tmp = NULL;
        printf("Modo wavelet desactivado\n");
        return 0;
    }
    if (!s_wv_acum) {
        s_wv_acum = malloc(WV_N * sizeof(float));
        s_wv_trama = malloc(WV_N * sizeof(float));
        s_wv_trab = malloc(WV_N * sizeof(float));
        s_wv_tmp = malloc(WV_N / 2 * sizeof(float));
        if (!s_wv_acum || !s_wv_trama || !s_wv_trab || !s_wv_tmp) { wv_activar(false, tipo); printf("#ERROR wavelet: sin memoria\n"); return -1; }
    }
    s_wv_tipo = tipo;
    s_wv_pos = 0;
    s_wv_lista = false;
    memset(s_wv_e, 0, sizeof s_wv_e);
    s_wv_tramas = 0;
    s_wv_ciclos = 0;
    const float fs = (float)s_fs;
    printf("#WAVELET %s, J = %d, tramas de %d (%.1f ms) sobre la SALIDA, fs = %d Hz. Bandas:\n", tipo == DWT_DB2 ? "db2" : "Haar",
           WV_J, WV_N, 1000.0f * WV_N / fs, s_fs);
    printf("  a%d 0-%.0f Hz", WV_J, fs / (float)(2 << WV_J));
    for (int j = WV_J; j >= 1; j--) printf(" | d%d %.0f-%.0f Hz", j, fs / (float)(2 << j), fs / (float)(1 << j));
    printf("\n  (EQ: low-shelf 200 Hz, peaking 1 kHz, high-shelf 8 kHz)\n");
    __sync_synchronize();
    s_wv_on = true;
    return 0;
}

void wv_alimentar(const float *y, size_t n)
{
    if (!s_wv_on) return;
    for (size_t i = 0; i < n; i++) {
        s_wv_acum[s_wv_pos++] = y[i];
        if (s_wv_pos == WV_N) {
            s_wv_pos = 0;
            if (!s_wv_lista) {
                memcpy(s_wv_trama, s_wv_acum, WV_N * sizeof(float));
                __sync_synchronize();
                s_wv_lista = true;
            }
        }
    }
}

void wv_procesar(void)
{
    if (!s_wv_on || !s_wv_lista) return;
    memcpy(s_wv_trab, s_wv_trama, WV_N * sizeof(float));
    __sync_synchronize();
    s_wv_lista = false;
    const uint32_t c0 = esp_cpu_get_cycle_count();
    dwt_directa(s_wv_trab, WV_N, WV_J, s_wv_tipo, s_wv_tmp);
    s_wv_ciclos += esp_cpu_get_cycle_count() - c0;
    for (int nivel = 0; nivel <= WV_J; nivel++) {           /* 0 = a_J, j = d_j */
        size_t ini, lar;
        dwt_rango(WV_N, WV_J, nivel, &ini, &lar);
        double e = 0;
        for (size_t k = 0; k < lar; k++) e += (double)s_wv_trab[ini + k] * s_wv_trab[ini + k];
        s_wv_e[nivel] += e;
    }
    s_wv_tramas++;
    if (s_wv_tramas * WV_N >= (uint32_t)(WV_PERIODO_S * s_fs)) {
        double tot = 0;
        for (int k = 0; k <= WV_J; k++) tot += s_wv_e[k];
        const double rms = sqrt(tot / ((double)s_wv_tramas * WV_N));   /* Parseval: la DWT es ortonormal */
        printf("wv:");
        if (tot > 0) {
            printf(" a%d %5.1f%%", WV_J, 100.0 * s_wv_e[0] / tot);
            for (int j = WV_J; j >= 1; j--) printf(" d%d %5.1f%%", j, 100.0 * s_wv_e[j] / tot);
        } else {
            printf(" (silencio)");
        }
        printf(" | %6.1f dBFS RMS | DWT %lu ciclos/trama\n", 20.0 * log10(rms + 1e-12),
               (unsigned long)(s_wv_ciclos / s_wv_tramas));
        memset(s_wv_e, 0, sizeof s_wv_e);
        s_wv_tramas = 0;
        s_wv_ciclos = 0;
    }
}

/* ======================= 11(e): DAC interno de 8 bits ======================= */

static gptimer_handle_t s_tim = NULL;
static dac_oneshot_handle_t s_dac = NULL;
static uint8_t s_dac_tabla[256];
static volatile uint32_t s_dac_fase = 0, s_dac_inc = 0;

static bool dac_isr(gptimer_handle_t t, const gptimer_alarm_event_data_t *e, void *ctx)
{
    s_dac_fase += s_dac_inc;
    dac_oneshot_output_voltage(s_dac, s_dac_tabla[s_dac_fase >> 24]);
    return false;
}

bool dac_activo(void) { return s_tim != NULL; }

int dac_tono(float f, float dbfs)
{
    if (f <= 0.0f || f >= DAC_FS_HZ / 2) { printf("f fuera de rango (0 a %d Hz)\n", DAC_FS_HZ / 2); return -1; }
    if (dbfs > 0.0f) dbfs = 0.0f;
    const float a = powf(10.0f, dbfs / 20.0f);
    for (int i = 0; i < 256; i++) {
        long v = 128 + lrintf(127.0f * a * sinf(2.0f * (float)M_PI * i / 256.0f));
        s_dac_tabla[i] = (uint8_t)(v < 0 ? 0 : (v > 255 ? 255 : v));
    }
    s_dac_inc = (uint32_t)((double)f / DAC_FS_HZ * 4294967296.0);
    if (!s_tim) {
        dac_oneshot_config_t dc = { .chan_id = DAC_CHAN_0 };
        if (dac_oneshot_new_channel(&dc, &s_dac) != ESP_OK) { printf("#ERROR no se pudo abrir el DAC (GPIO25)\n"); return -1; }
        gptimer_config_t tc = { .clk_src = GPTIMER_CLK_SRC_DEFAULT, .direction = GPTIMER_COUNT_UP, .resolution_hz = 8000000 };
        if (gptimer_new_timer(&tc, &s_tim) != ESP_OK) { dac_oneshot_del_channel(s_dac); s_dac = NULL; return -1; }
        gptimer_event_callbacks_t cb = { .on_alarm = dac_isr };
        gptimer_register_event_callbacks(s_tim, &cb, NULL);
        gptimer_alarm_config_t al = { .alarm_count = 8000000 / DAC_FS_HZ, .reload_count = 0, .flags.auto_reload_on_alarm = true };
        gptimer_set_alarm_action(s_tim, &al);
        gptimer_enable(s_tim);
        gptimer_start(s_tim);
    }
    printf("DAC interno (GPIO25): %.2f Hz a %.1f dBFS, %d muestras/s, 8 bits (0-255, centro 128)\n",
           (double)s_dac_inc * DAC_FS_HZ / 4294967296.0, dbfs, DAC_FS_HZ);
    printf("  SNR teorica de cuantificacion (6.02 N + 1.76 dB, seno a plena escala): 8 bits %.1f dB -> con este nivel %.1f dB;\n"
           "  MAX98357A por I2S de 16 bits: 98.1 dB -> %.1f dB. Medir: 'thd %.0f' con el microfono a distancia fija.\n",
           6.02 * 8 + 1.76, 6.02 * 8 + 1.76 + dbfs, 6.02 * 16 + 1.76 + dbfs, f);
    return 0;
}

void dac_parar(void)
{
    if (!s_tim) return;
    gptimer_stop(s_tim);
    gptimer_disable(s_tim);
    gptimer_del_timer(s_tim);
    s_tim = NULL;
    dac_oneshot_output_voltage(s_dac, 128);
    dac_oneshot_del_channel(s_dac);
    s_dac = NULL;
    printf("DAC interno apagado\n");
}

/* ======================= 11(e): THD con el microfono ======================= */

/* |X(k)|^2 de la DFT en el bin k (Goertzel en doble precision). */
static double goertzel(const float *x, size_t n, int k)
{
    const double w = 2.0 * M_PI * k / n, cw = 2.0 * cos(w);
    double s1 = 0, s2 = 0;
    for (size_t i = 0; i < n; i++) {
        const double s0 = x[i] + cw * s1 - s2;
        s2 = s1;
        s1 = s0;
    }
    return s1 * s1 + s2 * s2 - cw * s1 * s2;
}

/* Energia (dos lados) de una componente: suma de los bins k0-5..k0+5 (lobulo principal de Hann y primeros
 * lobulos laterales: con el tono entre dos bins, +-3 deja fuera ~ -41 dB de la fundamental y ensucia el THD+N). */
static double componente(const float *x, size_t n, double kf, int *kpico)
{
    const int k0 = (int)lround(kf);
    double suma = 0, mx = -1;
    for (int k = k0 - 5; k <= k0 + 5; k++) {
        if (k <= 0 || k >= (int)n / 2) continue;
        const double p = goertzel(x, n, k);
        suma += p;
        if (p > mx) { mx = p; if (kpico) *kpico = k; }
        vTaskDelay(1);
    }
    return 2.0 * suma;
}

void thd_analizar(int32_t *xi, size_t n, int fs, float f0)
{
    float *x = (float *)xi;
    double media = 0;
    for (size_t i = 0; i < n; i++) { const float v = (float)xi[i] / 8388608.0f; x[i] = v; media += v; }
    media /= n;
    double sw2 = 0, ptot = 0;
    for (size_t i = 0; i < n; i++) {
        const double w = 0.5 - 0.5 * cos(2.0 * M_PI * i / (n - 1));
        x[i] = (float)((x[i] - media) * w);
        sw2 += w * w;
        ptot += (double)x[i] * x[i];
    }
    ptot *= n;                                                  /* Parseval: sum |X_k|^2 = N sum x^2 */
    int kp = 0;
    const double pf = componente(x, n, f0 * n / fs, &kp);
    const double f1 = (double)kp * fs / n;
    const double arms = sqrt(pf / (n * sw2));
    printf("#THD f0 = %.1f Hz (pico en %.1f Hz), fs = %d Hz, N = %u (%.2f s), Hann\n", f0, f1, fs, (unsigned)n, (double)n / fs);
    printf("  fundamental %.1f dBFS de pico | armonicos (dB respecto de la fundamental):", 20.0 * log10(arms * sqrt(2.0) + 1e-12));
    double ph = 0;
    for (int h = 2; h <= 10 && h * f1 < 0.45 * fs; h++) {
        const double p = componente(x, n, h * f1 * n / fs, NULL);
        ph += p;
        printf(" H%d %.1f", h, 10.0 * log10(p / pf + 1e-20));
    }
    const double thd = sqrt(ph / pf), thdn = sqrt(fmax(ptot - pf, 0.0) / pf);
    printf("\n  THD = %.3f %% (%.1f dB) | THD+N = %.3f %% (%.1f dB) -> SINAD %.1f dB\n#FIN_THD\n", 100.0 * thd,
           20.0 * log10(thd + 1e-20), 100.0 * thdn, 20.0 * log10(thdn + 1e-20), -20.0 * log10(thdn + 1e-20));
}

/* ======================= 12(b): latencia ======================= */

void latencia_rafaga(float *r, size_t m, int fs)
{
    for (size_t i = 0; i < m; i++) {
        const float w = 0.5f - 0.5f * cosf(2.0f * (float)M_PI * i / (m - 1));
        r[i] = 0.5f * w * sinf(2.0f * (float)M_PI * 2000.0f * i / fs);
    }
}

int latencia_retardo(const float *x, size_t n, const float *r, size_t m, float *calidad)
{
    float mejor = 0.0f;
    size_t im = 0;
    double suma = 0;
    for (size_t l = 0; l + m <= n; l++) {
        float acc = 0.0f;
        for (size_t i = 0; i < m; i++) acc += x[l + i] * r[i];
        acc = fabsf(acc);
        suma += acc;
        if (acc > mejor) { mejor = acc; im = l; }
    }
    const double med = suma / (double)(n - m + 1);
    const float q = (float)(mejor / (med + 1e-20));
    if (calidad) *calidad = q;
    return q > 8.0f ? (int)im : -1;
}

/* ======================= 12(c): recursos ======================= */

void recursos_imprimir(float segundos)
{
    const int fs = s_fs;
    printf("#RECURSOS fs = %d Hz | CPU %d MHz | %s\n", fs, (int)mhz(),
#if CONFIG_SPIRAM
           "con PSRAM"
#else
           "sin PSRAM (ESP32-WROOM-32)"
#endif
    );
    printf("  heap interna: libre %u B, minima historica %u B, bloque mayor %u B | capaz de DMA libre %u B\n",
           (unsigned)heap_caps_get_free_size(MALLOC_CAP_INTERNAL), (unsigned)heap_caps_get_minimum_free_size(MALLOC_CAP_INTERNAL),
           (unsigned)heap_caps_get_largest_free_block(MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT),
           (unsigned)heap_caps_get_free_size(MALLOC_CAP_DMA));
    printf("  bufers fijos: captura/anillo de grabacion %d B (heap) | anillo de reproduccion %d B (heap) | escritor WAV %u B, "
           "lector %u B, PCM %u B (estaticos)\n", CAPTURA_BLOQUE * 4, REP_ANILLO_BYTES, (unsigned)sizeof(wav_escritor_t),
           (unsigned)sizeof(wav_lector_t), (unsigned)(2 * 2 * 1152));
    printf("  solo mientras se usan: Helix ~23.9 kB + entrada %d B (MP3) | grabacion en RAM (comando 'ram') | wavelet %u B\n",
           MP3_ENTRADA_BYTES, (unsigned)(3.5 * WV_N * sizeof(float)));
    printf("  DMA del I2S: %d descriptores x %d tramas: RX %d B (32 bits x 2), TX %d B (16 bits x 2) -> %.1f ms por cola\n",
           DMA_DESCRIPTORES, DMA_TRAMAS, DMA_DESCRIPTORES * DMA_TRAMAS * 8, DMA_DESCRIPTORES * DMA_TRAMAS * 4,
           1000.0 * DMA_DESCRIPTORES * DMA_TRAMAS / fs);
    const uint32_t bl = g_dsp.bloques;
    if (bl) {
        const double cb = (double)g_dsp.ciclos_suma / bl, disp = mhz() * 1e6 * BLOQUE_AUDIO / fs;
        printf("  tarea de audio: media %.1f ciclos/muestra (%.1f %% del nucleo 1), peor bloque %.1f %% desde el ultimo reinicio de cuentas\n",
               cb / BLOQUE_AUDIO, 100.0 * cb / disp, 100.0 * g_dsp.ciclos_max / disp);
    }
#if CONFIG_FREERTOS_USE_TRACE_FACILITY && CONFIG_FREERTOS_GENERATE_RUN_TIME_STATS
    const UBaseType_t nmax = uxTaskGetNumberOfTasks() + 4;
    TaskStatus_t *a = malloc(nmax * sizeof(TaskStatus_t)), *b = malloc(nmax * sizeof(TaskStatus_t));
    if (!a || !b) { free(a); free(b); printf("#ERROR sin memoria\n"); return; }
    configRUN_TIME_COUNTER_TYPE t1 = 0, t2 = 0, i1[2], i2[2];
    const UBaseType_t na = uxTaskGetSystemState(a, nmax, &t1);
    for (int c = 0; c < 2; c++) i1[c] = ulTaskGetIdleRunTimeCounterForCore(c);
    vTaskDelay(pdMS_TO_TICKS((uint32_t)(segundos * 1000)));
    const UBaseType_t nb = uxTaskGetSystemState(b, nmax, &t2);
    for (int c = 0; c < 2; c++) i2[c] = ulTaskGetIdleRunTimeCounterForCore(c);
    const double dt = (double)(configRUN_TIME_COUNTER_TYPE)(t2 - t1);
    printf("  CPU en %.1f s: nucleo 0 %.1f %%, nucleo 1 %.1f %% (100 %% - tiempo de la tarea IDLE)\n", segundos,
           100.0 - 100.0 * (configRUN_TIME_COUNTER_TYPE)(i2[0] - i1[0]) / dt, 100.0 - 100.0 * (configRUN_TIME_COUNTER_TYPE)(i2[1] - i1[1]) / dt);
    printf("  %-14s %-6s %-4s %8s %14s\n", "tarea", "nucleo", "prio", "CPU %", "pila libre min");
    for (UBaseType_t k = 0; k < nb; k++) {
        configRUN_TIME_COUNTER_TYPE r0 = b[k].ulRunTimeCounter;
        for (UBaseType_t j = 0; j < na; j++) if (a[j].xHandle == b[k].xHandle) { r0 = a[j].ulRunTimeCounter; break; }
        const BaseType_t c = xTaskGetCoreID(b[k].xHandle);
        char nc[4];
        snprintf(nc, sizeof nc, "%s", c == 0 ? "0" : (c == 1 ? "1" : "-"));
        printf("  %-14s %-6s %-4u %8.2f %12u B\n", b[k].pcTaskName, nc, (unsigned)b[k].uxCurrentPriority,
               100.0 * (configRUN_TIME_COUNTER_TYPE)(b[k].ulRunTimeCounter - r0) / dt, (unsigned)b[k].usStackHighWaterMark);
    }
    free(a); free(b);
#else
    printf("  (CPU por tarea: activar CONFIG_FREERTOS_USE_TRACE_FACILITY y CONFIG_FREERTOS_GENERATE_RUN_TIME_STATS;\n"
           "   vienen en sdkconfig.defaults: borrar sdkconfig y compilar de nuevo)\n");
    TaskHandle_t h[3] = { s_h_audio, s_h_ui, rep_tarea() };
    const char *nom[3] = { "audio", "ui", "sd_io" };
    for (int k = 0; k < 3; k++) {
        if (h[k]) printf("  %-8s pila libre minima %u B\n", nom[k], (unsigned)uxTaskGetStackHighWaterMark(h[k]));
    }
#endif
    printf("  pilas reservadas: audio %d B, ui %d B, sd_io %d B\n#FIN_RECURSOS\n", PILA_AUDIO, PILA_UI, PILA_SD);
}

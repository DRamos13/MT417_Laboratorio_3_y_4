/*
 * MT417 - firmware "sistema": Problema 10(f) (optativo). LC3 (ETSI TS 103 634) con esp_audio_codec de Espressif
 * (componente espressif/esp_audio_codec, biblioteca precompilada para el ESP32; ver idf_component.yml).
 *
 * Configuracion: mono, 16 bits, trama de 10 ms (frame_dms = 100), CBR. A 44.1 kHz el LC3 trabaja como a 48 kHz
 * con la trama alargada a 10.88 ms (480 muestras), y los bytes por trama salen de nbyte = kbps*1000*100/73500
 * (a 8/16/24/32/48 kHz: /80000), como indica esp_lc3_enc.h.
 */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <math.h>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "freertos/semphr.h"
#include "esp_cpu.h"
#include "esp_rom_sys.h"
#include "esp_heap_caps.h"

#include "esp_audio_types.h"
#include "esp_lc3_enc.h"
#include "esp_lc3_dec.h"

#include "config_sistema.h"
#include "sistema.h"
#include "lc3_prueba.h"
#include "almacen.h"
#include "reproductor.h"
#include "wav_io.h"
#include "senal_prueba.h"

#define LC3_PILA 16384

typedef struct {
    void   *enc, *dec;
    int     in_bytes, out_bytes, n;        /* bytes de PCM por trama, bytes LC3 recomendados, muestras por trama */
    int     nbyte;                         /* bytes LC3 reales por trama */
    size_t  mem_enc, mem_dec;              /* heap que reservo cada uno */
    uint8_t *bits;
    int16_t *pcm_dec;
} lc3_par_t;

static int lc3_nbyte(int fs, int kbps)
{
    const double div = (fs == 44100) ? 73500.0 : 80000.0;
    int nb = (int)lround(kbps * 1000.0 * 100.0 / div);
    if (nb < 21) nb = 21;
    if (nb > 399) nb = 399;
    return nb;
}

static void lc3_cerrar(lc3_par_t *p)
{
    if (p->enc) esp_lc3_enc_close(p->enc);
    if (p->dec) esp_lc3_dec_close(p->dec);
    free(p->bits);
    free(p->pcm_dec);
    memset(p, 0, sizeof *p);
}

static int lc3_abrir(lc3_par_t *p, int fs, int kbps)
{
    memset(p, 0, sizeof *p);
    if (fs != 8000 && fs != 16000 && fs != 24000 && fs != 32000 && fs != 44100 && fs != 48000) {
        printf("#ERROR LC3: fs = %d Hz no admitida (8000 16000 24000 32000 44100 48000)\n", fs);
        return -1;
    }
    p->nbyte = lc3_nbyte(fs, kbps);
    esp_lc3_enc_config_t ce = ESP_LC3_ENC_CONFIG_DEFAULT();
    ce.sample_rate = (uint32_t)fs;
    ce.bits_per_sample = 16;
    ce.channel = 1;
    ce.frame_dms = 100;
    ce.nbyte = (uint16_t)p->nbyte;
    ce.len_prefixed = false;
    size_t h0 = heap_caps_get_free_size(MALLOC_CAP_8BIT);
    if (esp_lc3_enc_open(&ce, sizeof ce, &p->enc) != ESP_AUDIO_ERR_OK || !p->enc) {
        printf("#ERROR LC3: no se pudo abrir el codificador\n");
        return -1;
    }
    p->mem_enc = h0 - heap_caps_get_free_size(MALLOC_CAP_8BIT);
    esp_lc3_enc_get_frame_size(p->enc, &p->in_bytes, &p->out_bytes);
    p->n = p->in_bytes / (int)sizeof(int16_t);

    esp_lc3_dec_cfg_t cd = { 0 };
    cd.sample_rate = (uint32_t)fs;
    cd.channel = 1;
    cd.bits_per_sample = 16;
    cd.frame_dms = 100;
    cd.nbyte = (uint16_t)p->nbyte;
    cd.is_cbr = 1;
    cd.len_prefixed = 0;
    cd.enable_plc = 0;
    h0 = heap_caps_get_free_size(MALLOC_CAP_8BIT);
    if (esp_lc3_dec_open(&cd, sizeof cd, &p->dec) != ESP_AUDIO_ERR_OK || !p->dec) {
        printf("#ERROR LC3: no se pudo abrir el decodificador\n");
        lc3_cerrar(p);
        return -1;
    }
    p->mem_dec = h0 - heap_caps_get_free_size(MALLOC_CAP_8BIT);
    p->bits = malloc((size_t)(p->out_bytes > p->nbyte ? p->out_bytes : p->nbyte) + 16);
    p->pcm_dec = malloc((size_t)p->in_bytes * 2);
    if (!p->bits || !p->pcm_dec) { printf("#ERROR LC3: sin memoria en buffers del codec (linea 104)\n"); lc3_cerrar(p); return -1; }
    return 0;
}

/* Una trama: n muestras de x -> bits -> y. Devuelve los ciclos de codificar y decodificar. */
static int lc3_trama(lc3_par_t *p, const int16_t *x, int16_t *y, uint32_t *c_enc, uint32_t *c_dec, int *muestras_y)
{
    esp_audio_enc_in_frame_t in = { .buffer = (uint8_t *)x, .len = (uint32_t)p->in_bytes };
    esp_audio_enc_out_frame_t out = { .buffer = p->bits, .len = (uint32_t)(p->out_bytes > p->nbyte ? p->out_bytes : p->nbyte) };
    uint32_t t0 = esp_cpu_get_cycle_count();
    esp_audio_err_t e = esp_lc3_enc_process(p->enc, &in, &out);
    *c_enc = esp_cpu_get_cycle_count() - t0;
    if (e != ESP_AUDIO_ERR_OK) return -1;
    esp_audio_dec_in_raw_t raw = { .buffer = p->bits, .len = out.encoded_bytes, .consumed = 0,
                                   .frame_recover = ESP_AUDIO_DEC_RECOVERY_NONE };
    esp_audio_dec_out_frame_t od = { .buffer = (uint8_t *)y, .len = (uint32_t)p->in_bytes * 2 };
    esp_audio_dec_info_t info;
    t0 = esp_cpu_get_cycle_count();
    e = esp_lc3_dec_decode(p->dec, &raw, &od, &info);
    *c_dec = esp_cpu_get_cycle_count() - t0;
    if (e != ESP_AUDIO_ERR_OK) return -2;
    *muestras_y = (int)(od.decoded_size / sizeof(int16_t));
    return (int)out.encoded_bytes;
}

/* SNR con el mejor retardo entero (el decodificador puede entregar la salida desplazada): el retardo se busca
 * por correlacion en float sobre 4096 muestras y la SNR se calcula en doble sobre toda la senal. */
static double snr_alineada(const int16_t *x, const int16_t *y, int n, int maxlag, int *lag)
{
    const int i0 = n / 4, L = 4096;
    float mejor = -1e30f;
    *lag = 0;
    if (i0 + L + maxlag > n) maxlag = n - i0 - L;
    for (int d = 0; d <= maxlag; d++) {
        float c = 0.0f;
        for (int i = i0; i < i0 + L; i++) c += (float)x[i] * (float)y[i + d];
        if (c > mejor) { mejor = c; *lag = d; }
        if ((d & 63) == 63) vTaskDelay(1);
    }
    double s = 0, e = 0;
    for (int i = 0; i + *lag < n; i++) { const double v = x[i], r = v - y[i + *lag]; s += v * v; e += r * r; }
    return 10.0 * log10(s / (e + 1e-9));
}

/* ---------------- tarea temporal ---------------- */

typedef struct { int modo; int kbps; char ruta[SD_NOMBRE_MAX + 8]; SemaphoreHandle_t fin; } lc3_orden_t;

static void bench_cuerpo(int kbps)
{
    const int fs = 44100;
    lc3_par_t p;
    if (lc3_abrir(&p, fs, kbps) != 0) return;
    const int nfr = 20, n = nfr * p.n;
    printf("#LC3_MEM n=%d, muestras/trama=%d\n", n, p.n);
    printf("  RAM libre antes de reservar: %u B\n",
           (unsigned)heap_caps_get_free_size(MALLOC_CAP_8BIT));
    printf("  Bloque contiguo mayor: %u B\n",
           (unsigned)heap_caps_get_largest_free_block(MALLOC_CAP_8BIT));
    printf("  Memoria codificador: %u B | decodificador: %u B\n",
           (unsigned)p.mem_enc, (unsigned)p.mem_dec);

    int16_t *x = malloc((size_t)n * sizeof(int16_t));
    int16_t *y = calloc((size_t)n + (size_t)p.n, sizeof(int16_t));
    if (!x || !y) {
        printf("#ERROR LC3: sin memoria en buffers del benchmark | x=%s | y=%s\n",
               x ? "OK" : "FALLO", y ? "OK" : "FALLO");
        free(x);
        free(y);
        lc3_cerrar(&p);
        return;
    }
    senal_prueba(x, (size_t)n);
    uint32_t emin = UINT32_MAX, dmin = UINT32_MAX;
    uint64_t esum = 0, dsum = 0;
    int ny = 0, bytes = 0;
    for (int f = 0; f < nfr; f++) {
        uint32_t ce, cd;
        int m = 0;
        const int b = lc3_trama(&p, x + f * p.n, y + ny, &ce, &cd, &m);
        if (b < 0) { printf("#ERROR LC3: fallo en la trama %d (%d)\n", f, b); break; }
        bytes += b; ny += m;
        if (ce < emin) emin = ce;
        if (cd < dmin) dmin = cd;
        esum += ce; dsum += cd;
        if ((f & 7) == 7) vTaskDelay(1);
    }
    int lag = 0;
    const double snr = snr_alineada(x, y, ny < n ? ny : n, 2 * p.n, &lag);
    const double mhz = esp_rom_get_cpu_ticks_per_us(), tr = 1e6 * p.n / fs;   /* us por trama */
    const double kb_real = 8.0 * p.nbyte * fs / p.n / 1000.0;
    printf("#BENCH_LC3 %d kbit/s pedidos -> %d B por trama de %d muestras (%.2f ms) = %.1f kbit/s reales | fs %d Hz, CPU %.0f MHz\n",
           kbps, p.nbyte, p.n, tr / 1000.0, kb_real, fs, mhz);
    printf("  codificacion:   min %.1f, media %.1f ciclos/muestra -> %.1f %% de un nucleo a 44.1 kHz\n", (double)emin / p.n,
           (double)esum / nfr / p.n, 100.0 * esum / nfr / mhz / tr);
    printf("  decodificacion: min %.1f, media %.1f ciclos/muestra -> %.1f %% de un nucleo a 44.1 kHz\n", (double)dmin / p.n,
           (double)dsum / nfr / p.n, 100.0 * dsum / nfr / mhz / tr);
    printf("  memoria (heap): codificador %u B, decodificador %u B | SNR codificar->decodificar %.2f dB (retardo %d muestras)\n",
           (unsigned)p.mem_enc, (unsigned)p.mem_dec, snr, lag);
    printf("  comparar con 'bench adpcm' (IMA, 178 kbit/s). Calidad (NMR) de cada tasa: p10f_lc3_opus.m en MATLAB\n");
    free(x); free(y);
    lc3_cerrar(&p);
}

static void archivo_cuerpo(const char *ruta, int kbps)
{
    static wav_lector_t lec;
    static wav_escritor_t esc;
    if (wav_lector_abrir(&lec, ruta) != 0) { printf("#ERROR LC3: no se pudo abrir %s como WAV PCM 16\n", ruta); return; }
    if (lec.info.formato != WAV_FORMATO_PCM) { printf("#ERROR LC3: %s no es PCM de 16 bits\n", ruta); wav_lector_cerrar(&lec); return; }
    const int fs = (int)lec.info.fs;
    lc3_par_t p;
    if (lc3_abrir(&p, fs, kbps) != 0) { wav_lector_cerrar(&lec); return; }
    char sal[SD_NOMBRE_MAX + 8];
    int16_t *x = malloc((size_t)p.in_bytes);
    if (!x || sd_nombre_nuevo("LC3_", sal, sizeof sal) != 0 || wav_escritor_abrir(&esc, sal, WAV_FORMATO_PCM, (uint32_t)fs, NULL) != 0) {
        printf("#ERROR LC3: no se pudo crear el WAV de salida\n");
        free(x); lc3_cerrar(&p); wav_lector_cerrar(&lec); return;
    }
    printf("#LC3 %s (%d Hz, %s, %.2f s) -> %d B por trama de %d muestras -> %s\n", ruta, fs,
           lec.info.canales == 1 ? "mono" : "estereo mezclado a mono", (double)lec.info.muestras / fs, p.nbyte, p.n, sal);
    uint64_t esum = 0, dsum = 0;
    uint32_t emax = 0, dmax = 0, nfr = 0, bytes = 0;
    for (;;) {
        size_t m = wav_lector_muestras(&lec, x, (size_t)p.n);
        if (m == 0) break;
        if ((int)m < p.n) memset(x + m, 0, (size_t)(p.n - (int)m) * 2);
        uint32_t ce, cd;
        int my = 0;
        const int b = lc3_trama(&p, x, p.pcm_dec, &ce, &cd, &my);
        if (b < 0) { printf("#ERROR LC3: fallo en la trama %lu\n", (unsigned long)nfr); break; }
        wav_escritor_muestras(&esc, p.pcm_dec, (size_t)my);
        esum += ce; dsum += cd; bytes += (uint32_t)b; nfr++;
        if (ce > emax) emax = ce;
        if (cd > dmax) dmax = cd;
        if ((nfr & 7) == 7) vTaskDelay(1);
    }
    wav_escritor_cerrar(&esc);
    wav_lector_cerrar(&lec);
    const double mhz = esp_rom_get_cpu_ticks_per_us(), tr = 1e6 * p.n / fs;
    if (nfr > 0) {
        printf("#LC3_FIN %lu tramas, %lu B de LC3 = %.1f kbit/s | codificar media %.1f (peor %.1f) ciclos/muestra = %.1f %% de CPU |"
               " decodificar media %.1f (peor %.1f) = %.1f %%\n", (unsigned long)nfr, (unsigned long)bytes,
               8.0 * bytes / (nfr * tr * 1e-6) / 1000.0, (double)esum / nfr / p.n, (double)emax / p.n, 100.0 * esum / nfr / mhz / tr,
               (double)dsum / nfr / p.n, (double)dmax / p.n, 100.0 * dsum / nfr / mhz / tr);
        printf("  Para MATLAB: copiar %s a datos/p10f/ como <senal>_lc3esp_%d.wav (p. ej. musica_densa_lc3esp_%d.wav)"
               " y correr p10f_lc3_opus\n", sal, kbps, kbps);
    }
    free(x);
    lc3_cerrar(&p);
}

static void lc3_tarea(void *arg)
{
    lc3_orden_t *o = (lc3_orden_t *)arg;
    if (o->modo == 0) bench_cuerpo(o->kbps);
    else archivo_cuerpo(o->ruta, o->kbps);
    printf("  pila de la tarea LC3: %d B reservados, %u B sin usar nunca\n#FIN_LC3\n", LC3_PILA,
           (unsigned)uxTaskGetStackHighWaterMark(NULL));
    xSemaphoreGive(o->fin);
    vTaskDelete(NULL);
}

static void lanzar(int modo, const char *ruta, int kbps)
{
    if (es_ocupado()) { printf("La tarea de E/S esta ocupada: 'parar' primero\n"); return; }
    if (kbps < 16 || kbps > 290) { printf("kbps de 16 a 290\n"); return; }
    static lc3_orden_t o;
    o.modo = modo;
    o.kbps = kbps;
    snprintf(o.ruta, sizeof o.ruta, "%s", ruta ? ruta : "");
    o.fin = xSemaphoreCreateBinary();
    if (!o.fin || xTaskCreatePinnedToCore(lc3_tarea, "lc3", LC3_PILA, &o, PRIORIDAD_UI, NULL, 0) != pdPASS) {
        printf("#ERROR LC3: no se pudo crear la tarea (heap libre %u B)\n", (unsigned)heap_caps_get_free_size(MALLOC_CAP_8BIT));
        if (o.fin) vSemaphoreDelete(o.fin);
        return;
    }
    xSemaphoreTake(o.fin, portMAX_DELAY);
    vSemaphoreDelete(o.fin);
}

void lc3_bench(int kbps) { lanzar(0, NULL, kbps); }
void lc3_archivo(const char *ruta, int kbps) { lanzar(1, ruta, kbps); }

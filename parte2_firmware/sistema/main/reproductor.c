/*
 * MT417 - firmware "sistema": tarea de E/S en el nucleo 0 (P10 grabacion, P11 reproduccion, P10(e) RAM).
 * Ver reproductor.h. Todo lo que imprime empieza con '#' + palabra clave para poder filtrarlo en la PC.
 */
#include <stdio.h>
#include <string.h>
#include <strings.h>
#include <stdlib.h>
#include <math.h>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "freertos/queue.h"
#include "freertos/stream_buffer.h"
#include "esp_timer.h"
#include "esp_heap_caps.h"
#include "esp_cpu.h"
#include "esp_rom_sys.h"
#include "esp_memory_utils.h"
#include "sdkconfig.h"

#include "sistema.h"
#include "reproductor.h"
#include "almacen.h"
#include "ima_adpcm.h"
#include "wav_io.h"
#include "mp3dec.h"

rep_info_t  g_rep;
grab_info_t g_grab;

typedef enum { ORD_REPRODUCIR = 0, ORD_GRABAR, ORD_RAM_GRABAR, ORD_RAM_REPRODUCIR } orden_tipo_t;
typedef struct {
    orden_tipo_t   tipo;
    grab_formato_t formato;
    grab_fuente_t  fuente;
    float          seg;
    char           ruta[SD_NOMBRE_MAX + 8];
} orden_t;

typedef struct {
    uint8_t       *datos;
    size_t         bytes;              /* reservados */
    size_t         usados;
    grab_formato_t formato;
    uint32_t       fs, muestras, capacidad;
    float          ciclos_cod, ciclos_dec;   /* ciclos por muestra medidos en la grabacion y la reproduccion */
} ram_t;

static StreamBufferHandle_t s_sb_rep = NULL, s_sb_grab = NULL;
static StaticStreamBuffer_t s_sb_grab_est;
static QueueHandle_t s_cola = NULL;
static TaskHandle_t  s_h_sd = NULL;
static volatile bool s_parar = false;
static volatile bool s_grab_cap = false;
static volatile int  s_pendientes = 0;
static ram_t s_ram;

/* Buffers de la tarea de E/S (estaticos: su tamano entra en el presupuesto de memoria del 12(c)). */
static wav_escritor_t s_esc;                                   /* ~5.1 kB */
static wav_lector_t   s_lec;                                   /* ~1.3 kB */
static int16_t s_frag[MAX_NCHAN * MAX_NGRAN * MAX_NSAMP];      /* 4.6 kB: PCM del MP3 o fragmento */
static int16_t s_blk[IMA_MUESTRAS_BLOQUE];

static uint32_t reloj_us(void) { return (uint32_t)esp_timer_get_time(); }
static uint32_t us_desde(int64_t t0) { return (uint32_t)(esp_timer_get_time() - t0); }

static const char *base(const char *ruta)
{
    const char *b = strrchr(ruta, '/');
    return b ? b + 1 : ruta;
}

/* ======================= Lado de la tarea de audio (nucleo 1) ======================= */

size_t rep_leer(int16_t *y, size_t n)
{
    if (g_rep.estado != REP_SONANDO || s_sb_rep == NULL) return 0;
    const size_t m = xStreamBufferReceive(s_sb_rep, y, n * sizeof(int16_t), 0) / sizeof(int16_t);
    g_rep.sonadas = g_rep.sonadas + (uint32_t)m;
    if (m < n && !g_rep.fin_archivo) {
        g_rep.subdesbordes = g_rep.subdesbordes + 1;
        g_rep.faltantes = g_rep.faltantes + (uint32_t)(n - m);
    }
    return m;
}

void grab_escribir(const int16_t *x, size_t n)
{
    if (!g_grab.activa || s_sb_grab == NULL) return;
    const size_t b = n * sizeof(int16_t);
    if (xStreamBufferSpacesAvailable(s_sb_grab) < b) {          /* todo o nada: el anillo queda alineado a 2 B */
        g_grab.perdidas = g_grab.perdidas + (uint32_t)n;
        return;
    }
    xStreamBufferSend(s_sb_grab, x, b, 0);
    g_grab.enviadas = g_grab.enviadas + (uint32_t)n;
}

/* ======================= Ayudas de la tarea de E/S ======================= */

static bool pedir_fs(uint32_t fs)
{
    if (!fs_admitida((int)fs)) {
        printf("#ERROR fs = %lu Hz no admitida (16000 22050 24000 32000 44100 48000)\n", (unsigned long)fs);
        return false;
    }
    if (s_fs == (int)fs) return true;
    printf("Cambio de fs: %d -> %lu Hz (rampa, I2S reconfigurado y coeficientes recalculados, 11(d))\n", s_fs, (unsigned long)fs);
    s_fs_pedida = (int)fs;
    for (int k = 0; k < 200 && (s_fs != (int)fs || s_fs_pedida != 0); k++) vTaskDelay(pdMS_TO_TICKS(5));
    return s_fs == (int)fs;
}

static void rep_preparar(const char *nombre, const char *tipo)
{
    g_rep.estado = REP_INACTIVO;
    vTaskDelay(pdMS_TO_TICKS(20));                              /* la tarea de audio deja de leer el anillo */
    xStreamBufferReset(s_sb_rep);
    const uint32_t sec = g_rep.fin_secuencia;
    memset((void *)&g_rep, 0, sizeof g_rep);
    g_rep.fin_secuencia = sec;
    snprintf(g_rep.nombre, sizeof g_rep.nombre, "%s", nombre);
    snprintf(g_rep.tipo, sizeof g_rep.tipo, "%s", tipo);
    g_rep.canales = 1;
    g_dsp.reiniciar = true;
    g_rep.estado = REP_PREPARANDO;
}

/* Entrega n muestras a la tarea de audio. Devuelve false si se pidio parar. */
static bool empujar(const int16_t *x, size_t n)
{
    const uint8_t *p = (const uint8_t *)x;
    size_t b = n * sizeof(int16_t);
    while (b > 0) {
        if (s_parar) return false;
        const size_t libre = xStreamBufferSpacesAvailable(s_sb_rep) & ~(size_t)1;
        if (libre == 0) {
            if (g_rep.estado == REP_PREPARANDO) g_rep.estado = REP_SONANDO;
            vTaskDelay(pdMS_TO_TICKS(5));
            continue;
        }
        const size_t k = (b < libre) ? b : libre;
        xStreamBufferSend(s_sb_rep, p, k, 0);
        p += k;
        b -= k;
    }
    if (g_rep.estado == REP_PREPARANDO && xStreamBufferBytesAvailable(s_sb_rep) >= REP_PREBUFFER_BYTES) {
        g_rep.estado = REP_SONANDO;
    }
    return true;
}

static void rep_resumen(void)
{
    const double fs = g_rep.fs ? (double)g_rep.fs : (double)s_fs;
    const double mhz = (double)esp_rom_get_cpu_ticks_per_us();
    const double t_trama_us = 1e6 * (g_rep.muestras_trama ? g_rep.muestras_trama : 1152) / fs;
    const double tr = g_rep.tramas ? (double)g_rep.tramas : 1.0;
    const double dec_med = g_rep.t_dec_us / tr, lec_med = g_rep.t_lec_us / tr;
    const bool mp3 = strcmp(g_rep.tipo, "MP3") == 0;
    printf("#REP_FIN %s | %s %.0f Hz %lu canal(es)%s | %lu kbit/s | %.2f s sonados\n", g_rep.nombre, g_rep.tipo, fs,
           (unsigned long)g_rep.canales, g_rep.canales == 2 ? " (mezclado a mono antes del filtro y el EQ)" : "",
           (unsigned long)g_rep.kbps, g_rep.sonadas / fs);
    printf("  por trama de %lu muestras (%.2f ms): %s media %.0f us, peor %lu us (%.1f %% de la trama)",
           (unsigned long)g_rep.muestras_trama, t_trama_us / 1000.0, mp3 ? "decodificacion" : "lectura+decodificacion",
           dec_med, (unsigned long)g_rep.t_dec_max_us, 100.0 * g_rep.t_dec_max_us / t_trama_us);
    if (mp3) printf(" | lectura microSD media %.0f us, peor %lu us", lec_med, (unsigned long)g_rep.t_lec_max_us);
    printf("\n  CPU del nucleo 0 para %s: %.1f %% en promedio | tramas %lu, errores de decodificacion %lu\n",
           mp3 ? "decodificar" : "leer y decodificar", 100.0 * (dec_med + lec_med) / t_trama_us,
           (unsigned long)g_rep.tramas, (unsigned long)g_rep.errores);
    const uint32_t bl = g_dsp.bloques;
    if (bl > 0) {
        const double cb = (double)g_dsp.ciclos_suma / bl, disp = mhz * 1e6 * BLOQUE_AUDIO / fs;
        printf("  tarea de audio (nucleo 1): media %.1f, peor %.1f ciclos/muestra = %.1f %% de CPU (peor bloque %.1f %%)\n",
               cb / BLOQUE_AUDIO, (double)g_dsp.ciclos_max / BLOQUE_AUDIO, 100.0 * cb / disp, 100.0 * g_dsp.ciclos_max / disp);
    }
    printf("  subdesbordes del I2S: %lu bloques (%lu muestras de silencio) | errores de lectura I2S: %lu\n",
           (unsigned long)g_rep.subdesbordes, (unsigned long)g_rep.faltantes, (unsigned long)g_dsp.errores_i2s);
}

static void rep_terminar(bool interrumpida)
{
    g_rep.fin_archivo = true;
    if (g_rep.estado == REP_PREPARANDO) g_rep.estado = REP_SONANDO;   /* archivo corto: que suene igual */
    if (!interrumpida) {
        while (xStreamBufferBytesAvailable(s_sb_rep) > 0 && !s_parar) vTaskDelay(pdMS_TO_TICKS(10));
    }
    vTaskDelay(pdMS_TO_TICKS(40));                              /* deja terminar la rampa de salida */
    g_rep.estado = REP_INACTIVO;
    rep_resumen();
    g_rep.fin_secuencia = g_rep.fin_secuencia + 1;
}

/* ======================= Reproduccion: MP3 (Helix, punto fijo) ======================= */

static void trabajo_mp3(const char *ruta)
{
    FILE *f = fopen(ruta, "rb");
    if (!f) { printf("#ERROR no se pudo abrir %s\n", ruta); return; }
    uint8_t *in = heap_caps_malloc(MP3_ENTRADA_BYTES, MALLOC_CAP_8BIT);
    const size_t libre0 = heap_caps_get_free_size(MALLOC_CAP_8BIT);
    HMP3Decoder dec = MP3InitDecoder();
    if (!in || !dec) {
        printf("#ERROR MP3: sin memoria (Helix reserva ~24 kB y la entrada %d B; libres %u B)\n", MP3_ENTRADA_BYTES,
               (unsigned)libre0);
        if (dec) MP3FreeDecoder(dec);
        free(in);
        fclose(f);
        return;
    }
    const size_t mem_helix = libre0 - heap_caps_get_free_size(MALLOC_CAP_8BIT);
    /* Etiqueta ID3v2 al inicio (puede tener la caratula: cientos de kB): se salta con fseek. */
    uint8_t h[10];
    if (fread(h, 1, 10, f) == 10 && memcmp(h, "ID3", 3) == 0) {
        uint32_t sz = ((uint32_t)(h[6] & 0x7F) << 21) | ((uint32_t)(h[7] & 0x7F) << 14) |
                      ((uint32_t)(h[8] & 0x7F) << 7) | (uint32_t)(h[9] & 0x7F);
        if (h[5] & 0x10) sz += 10;
        fseek(f, (long)(10 + sz), SEEK_SET);
        printf("MP3: etiqueta ID3v2 de %lu B saltada\n", (unsigned long)(10 + sz));
    } else {
        fseek(f, 0, SEEK_SET);
    }
    rep_preparar(base(ruta), "MP3");
    g_rep.muestras_trama = MAX_NGRAN * MAX_NSAMP;

    const uint8_t *p = in;
    size_t quedan = 0;
    bool eof = false, primera = true, vbr = false;
    MP3FrameInfo fi;
    while (!s_parar) {
        if (quedan < MP3_RELLENO_BYTES && !eof) {
            memmove(in, p, quedan);
            p = in;
            const int64_t t0 = esp_timer_get_time();
            const size_t r = fread(in + quedan, 1, MP3_ENTRADA_BYTES - quedan, f);
            const uint32_t dt = us_desde(t0);
            g_rep.t_lec_us += dt;
            if (dt > g_rep.t_lec_max_us) g_rep.t_lec_max_us = dt;
            if (r == 0) eof = true;
            quedan += r;
        }
        if (quedan == 0) break;
        const int off = MP3FindSyncWord(p, (int)quedan);
        if (off < 0) {                                          /* no hay sincronia en lo que queda */
            if (eof) break;
            p += quedan;
            quedan = 0;
            continue;
        }
        p += off;
        quedan -= (size_t)off;
        const int64_t t0 = esp_timer_get_time();
        const int e = MP3Decode(dec, &p, &quedan, s_frag, 0);
        const uint32_t dt = us_desde(t0);
        if (e == ERR_MP3_INDATA_UNDERFLOW) { if (eof) break; continue; }
        if (e == ERR_MP3_MAINDATA_UNDERFLOW) continue;          /* primeras tramas: falta el deposito de bits */
        if (e != ERR_MP3_NONE) {
            g_rep.errores++;
            if (quedan > 0) { p++; quedan--; }
            continue;
        }
        MP3GetLastFrameInfo(dec, &fi);
        if (fi.nChans < 1 || fi.outputSamps <= 0) continue;
        if (primera) {
            primera = false;
            g_rep.fs = (uint32_t)fi.samprate;
            g_rep.canales = (uint32_t)fi.nChans;
            g_rep.kbps = (uint32_t)(fi.bitrate / 1000);
            g_rep.muestras_trama = (uint32_t)(fi.outputSamps / fi.nChans);   /* 1152 (MPEG-1) o 576 (MPEG-2) */
            printf("#REP %s | MP3 MPEG-%s capa %d, %d kbit/s, %d Hz, %s | Helix reservo %u B\n", g_rep.nombre,
                   fi.version == 0 ? "1" : (fi.version == 1 ? "2" : "2.5"), fi.layer, fi.bitrate / 1000, fi.samprate,
                   fi.nChans == 2 ? "estereo" : "mono", (unsigned)mem_helix);
            if (!pedir_fs((uint32_t)fi.samprate)) break;
        }
        if ((uint32_t)(fi.bitrate / 1000) != g_rep.kbps) vbr = true;
        g_rep.t_dec_us += dt;
        if (dt > g_rep.t_dec_max_us) g_rep.t_dec_max_us = dt;
        g_rep.tramas++;
        const int n = fi.outputSamps / fi.nChans;
        if (fi.nChans == 2) {
            for (int i = 0; i < n; i++) s_frag[i] = (int16_t)(((int32_t)s_frag[2 * i] + s_frag[2 * i + 1]) >> 1);
        }
        if (!empujar(s_frag, (size_t)n)) break;
    }
    if (vbr) snprintf(g_rep.tipo, sizeof g_rep.tipo, "MP3 VBR");
    rep_terminar(s_parar);
    MP3FreeDecoder(dec);
    free(in);
    fclose(f);
}

/* ======================= Reproduccion: WAV PCM 16 e IMA ADPCM ======================= */

static void trabajo_wav(const char *ruta)
{
    const int r = wav_lector_abrir(&s_lec, ruta);
    if (r != 0) {
        static const char *msg[] = { "", "no es RIFF/WAVE", "falta fmt o data", "formato no soportado (solo PCM 16 o IMA mono)",
                                     "no se pudo abrir" };
        printf("#ERROR WAV %s: %s (%d)\n", ruta, (r <= -1 && r >= -4) ? msg[-r] : "?", r);
        return;
    }
    const wav_info_t *wi = &s_lec.info;
    const bool ima = wi->formato == WAV_FORMATO_IMA;
    rep_preparar(base(ruta), ima ? "WAV IMA ADPCM" : "WAV PCM 16");
    g_rep.fs = wi->fs;
    g_rep.canales = wi->canales;
    g_rep.kbps = ima ? (uint32_t)((uint64_t)wi->block_align * 8 * wi->fs / wi->muestras_bloque / 1000)
                     : wi->fs * 16u * wi->canales / 1000u;
    g_rep.muestras_trama = REP_FRAGMENTO;
    printf("#REP %s | %s %lu Hz %s, %lu kbit/s, %.2f s\n", g_rep.nombre, g_rep.tipo, (unsigned long)wi->fs,
           wi->canales == 1 ? "mono" : "estereo", (unsigned long)g_rep.kbps, (double)wi->muestras / wi->fs);
    if (pedir_fs(wi->fs)) {
        while (!s_parar) {
            const int64_t t0 = esp_timer_get_time();
            const size_t m = wav_lector_muestras(&s_lec, s_frag, REP_FRAGMENTO);
            const uint32_t dt = us_desde(t0);
            if (m == 0) break;
            g_rep.t_dec_us += dt;
            if (dt > g_rep.t_dec_max_us) g_rep.t_dec_max_us = dt;
            g_rep.tramas++;
            if (!empujar(s_frag, m)) break;
        }
    }
    wav_lector_cerrar(&s_lec);
    rep_terminar(s_parar);
}

/* ======================= Grabacion ======================= */

static void grab_arrancar(grab_fuente_t fu)
{
    g_grab.activa = false;
    s_grab_cap = true;                                          /* desde aqui s_cap_buf es el anillo */
    vTaskDelay(pdMS_TO_TICKS(20));
    xStreamBufferReset(s_sb_grab);
    g_grab.fuente = fu;
    g_grab.enviadas = 0;
    g_grab.perdidas = 0;
    g_grab.max_ocupado = 0;
    g_grab.activa = true;
}

static size_t grab_sacar(int16_t *x, size_t nmax, TickType_t espera)
{
    const size_t oc = xStreamBufferBytesAvailable(s_sb_grab);
    if (oc > g_grab.max_ocupado) g_grab.max_ocupado = (uint32_t)oc;
    return xStreamBufferReceive(s_sb_grab, x, nmax * sizeof(int16_t), espera) / sizeof(int16_t);
}

static void grab_detener(void)
{
    g_grab.activa = false;
    vTaskDelay(pdMS_TO_TICKS(20));
}

static void trabajo_grabar(const orden_t *o)
{
    const uint32_t fs = (uint32_t)s_fs;
    const uint16_t formato = (o->formato == GRAB_ADPCM) ? WAV_FORMATO_IMA : WAV_FORMATO_PCM;
    const uint32_t objetivo = (o->seg > 0.0f) ? (uint32_t)(o->seg * fs) : (uint32_t)GRAB_SEG_MAX * fs;
    if (wav_escritor_abrir(&s_esc, o->ruta, formato, fs, reloj_us) != 0) {
        printf("#ERROR no se pudo crear %s (microSD llena o protegida?)\n", o->ruta);
        return;
    }
    printf("#GRABAR %s | %s %lu Hz mono | fuente: %s | %s (escribir 'parar' para terminar antes)\n", base(o->ruta),
           formato == WAV_FORMATO_IMA ? "IMA ADPCM 4 bits" : "PCM 16 bits", (unsigned long)fs,
           o->fuente == GRAB_MIC ? "microfono (tras el HPF)" : "salida procesada",
           o->seg > 0 ? "duracion fija" : "hasta 'parar'");
    grab_arrancar(o->fuente);
    uint32_t total = 0, aviso = 10 * fs;
    int error = 0;
    while (total < objetivo && !s_parar) {
        size_t m = grab_sacar(s_frag, GRAB_LECTURA_BYTES / sizeof(int16_t), pdMS_TO_TICKS(100));
        if (m > objetivo - total) m = objetivo - total;
        if (m > 0 && wav_escritor_muestras(&s_esc, s_frag, m) != 0) { error = 1; break; }
        total += (uint32_t)m;
        if (total >= aviso) {
            aviso += 10 * fs;
            printf("grabando: %.0f s | escrituras %lu, peor %.1f ms | anillo max %lu B | perdidas %lu\n", (double)total / fs,
                   (unsigned long)s_esc.lat.escrituras, s_esc.lat.peor_us / 1000.0, (unsigned long)g_grab.max_ocupado,
                   (unsigned long)g_grab.perdidas);
        }
    }
    grab_detener();
    if (s_parar && !error) {                                    /* lo que quedo en el anillo tambien se guarda */
        size_t m;
        while ((m = grab_sacar(s_frag, GRAB_LECTURA_BYTES / sizeof(int16_t), 0)) > 0) {
            if (wav_escritor_muestras(&s_esc, s_frag, m) != 0) { error = 1; break; }
            total += (uint32_t)m;
        }
    }
    s_grab_cap = false;
    const int ec = wav_escritor_cerrar(&s_esc);
    const wav_latencia_t *L = &s_esc.lat;
    const double peor_ms = L->peor_us / 1000.0;
    printf("#GRAB_FIN %s | %.2f s, %lu muestras, %lu B de audio | perdidas %lu muestras%s\n", base(o->ruta), (double)total / fs,
           (unsigned long)total, (unsigned long)s_esc.bytes_datos, (unsigned long)g_grab.perdidas,
           (error || ec) ? " | ERROR DE ESCRITURA" : "");
    printf("  escrituras de %u B en la microSD: %lu, media %.2f ms, peor %.2f ms\n", (unsigned)WAV_BUFFER_BYTES,
           (unsigned long)L->escrituras, L->escrituras ? L->total_us / 1000.0 / L->escrituras : 0.0, peor_ms);
    printf("  histograma (ms):");
    double lim = 0.5;
    for (int b = 0; b < WAV_HIST_N; b++) {
        if (b < WAV_HIST_N - 1) printf(" [%g,%g) %lu |", b ? lim / 2 : 0.0, lim, (unsigned long)L->hist[b]);
        else printf(" >=%g %lu\n", lim / 2, (unsigned long)L->hist[b]);
        if (b < WAV_HIST_N - 1) lim *= 2;
    }
    const double tasa = fs * (formato == WAV_FORMATO_IMA ? 256.0 / IMA_MUESTRAS_BLOQUE : 2.0);   /* B/s en la tarjeta */
    const uint32_t nec = (uint32_t)ceil(L->peor_us * 1e-6 * fs * 2.0);   /* el anillo lleva PCM de 16 bits */
    const uint32_t rec = ((2 * nec + GRAB_LECTURA_BYTES + 4095) / 4096) * 4096;
    printf("  anillo de entrada: ocupacion maxima %lu B = %.1f ms de audio (capacidad %d B = %.0f ms)\n",
           (unsigned long)g_grab.max_ocupado, 1000.0 * g_grab.max_ocupado / (2.0 * fs), GRAB_ANILLO_BYTES - 1,
           1000.0 * (GRAB_ANILLO_BYTES - 1) / (2.0 * fs));
    printf("  10(a): peor escritura %.1f ms -> llegan %lu B mientras tanto; con margen x2 + un bloque de lectura: %lu B "
           "(%.0f ms). Tasa en la tarjeta: %.1f kB/s\n", peor_ms, (unsigned long)nec, (unsigned long)rec,
           1000.0 * rec / (2.0 * fs), tasa / 1000.0);
}

/* ======================= RAM (10(e)) ======================= */

static void trabajo_ram_grabar(const orden_t *o)
{
    if (!s_ram.datos) return;
    printf("#RAM_GRABAR %.2f s a %lu Hz en %s (fuente: %s)...\n", (double)s_ram.capacidad / s_ram.fs, (unsigned long)s_ram.fs,
           s_ram.formato == GRAB_ADPCM ? "IMA ADPCM" : "PCM 16", o->fuente == GRAB_MIC ? "microfono" : "salida");
    grab_arrancar(o->fuente);
    ima_estado_t st;
    ima_iniciar(&st);
    size_t nb = 0, off = 0;
    uint32_t total = 0;
    uint64_t ciclos = 0;
    while (total < s_ram.capacidad && !s_parar) {
        size_t m = grab_sacar(s_frag, 1024, pdMS_TO_TICKS(100));
        if (m > s_ram.capacidad - total) m = s_ram.capacidad - total;
        if (s_ram.formato == GRAB_WAV) {
            memcpy(s_ram.datos + (size_t)total * 2, s_frag, m * 2);
        } else {
            for (size_t i = 0; i < m; i++) {
                s_blk[nb++] = s_frag[i];
                if (nb == IMA_MUESTRAS_BLOQUE) {
                    const uint32_t c0 = esp_cpu_get_cycle_count();
                    ima_codificar_bloque(&st, s_blk, nb, s_ram.datos + off);
                    ciclos += esp_cpu_get_cycle_count() - c0;
                    off += IMA_BLOQUE_BYTES;
                    nb = 0;
                }
            }
        }
        total += (uint32_t)m;
    }
    grab_detener();
    s_grab_cap = false;
    if (s_ram.formato == GRAB_ADPCM && nb > 0) {
        ima_codificar_bloque(&st, s_blk, nb, s_ram.datos + off);
        off += IMA_BLOQUE_BYTES;
    }
    s_ram.muestras = total;
    s_ram.usados = (s_ram.formato == GRAB_ADPCM) ? off : (size_t)total * 2;
    s_ram.ciclos_cod = (s_ram.formato == GRAB_ADPCM && total) ? (float)ciclos / (float)(total - nb) : 0.0f;
    printf("#RAM_FIN %.2f s grabados (%lu muestras) en %u B | perdidas %lu", (double)total / s_ram.fs,
           (unsigned long)total, (unsigned)s_ram.usados, (unsigned long)g_grab.perdidas);
    if (s_ram.formato == GRAB_ADPCM) printf(" | codificacion IMA: %.1f ciclos/muestra", s_ram.ciclos_cod);
    printf("\n  Siguiente: 'eq ...' y luego 'ram reproducir' (pasa por filtro + EQ + limitador, 10(e))\n");
}

static void trabajo_ram_reproducir(void)
{
    if (!s_ram.datos || s_ram.muestras == 0) { printf("#ERROR no hay grabacion en RAM ('ram grabar')\n"); return; }
    rep_preparar("RAM", s_ram.formato == GRAB_ADPCM ? "RAM IMA ADPCM" : "RAM PCM 16");
    g_rep.fs = s_ram.fs;
    g_rep.kbps = (s_ram.formato == GRAB_ADPCM) ? (uint32_t)(s_ram.fs * 2048.0 / IMA_MUESTRAS_BLOQUE / 1000) : s_ram.fs * 16 / 1000;
    if (pedir_fs(s_ram.fs)) {
        uint32_t quedan = s_ram.muestras;
        uint64_t ciclos = 0;
        uint32_t dec = 0;
        if (s_ram.formato == GRAB_ADPCM) {
            g_rep.muestras_trama = IMA_MUESTRAS_BLOQUE;
            for (size_t off = 0; quedan > 0 && off < s_ram.usados && !s_parar; off += IMA_BLOQUE_BYTES) {
                const uint32_t c0 = esp_cpu_get_cycle_count();
                size_t n = ima_decodificar_bloque(s_ram.datos + off, IMA_BLOQUE_BYTES, s_frag);
                const uint32_t c = esp_cpu_get_cycle_count() - c0;
                if (n == 0) { g_rep.errores++; break; }
                ciclos += c;
                dec += (uint32_t)n;
                const uint32_t us = c / esp_rom_get_cpu_ticks_per_us();
                g_rep.t_dec_us += us;
                if (us > g_rep.t_dec_max_us) g_rep.t_dec_max_us = us;
                g_rep.tramas++;
                if (n > quedan) n = quedan;
                quedan -= (uint32_t)n;
                if (!empujar(s_frag, n)) break;
            }
            s_ram.ciclos_dec = dec ? (float)ciclos / dec : 0.0f;
        } else {
            g_rep.muestras_trama = REP_FRAGMENTO;
            const int16_t *x = (const int16_t *)s_ram.datos;
            while (quedan > 0 && !s_parar) {
                const size_t n = quedan > REP_FRAGMENTO ? REP_FRAGMENTO : quedan;
                if (!empujar(x, n)) break;
                x += n;
                quedan -= (uint32_t)n;
                g_rep.tramas++;
            }
        }
    }
    rep_terminar(s_parar);
    if (s_ram.formato == GRAB_ADPCM && s_ram.ciclos_dec > 0) {
        printf("  decodificacion IMA en el ESP32: %.1f ciclos/muestra (codificacion: %.1f)\n", s_ram.ciclos_dec, s_ram.ciclos_cod);
    }
}

/* ======================= Tarea de E/S ======================= */

static void tarea_sd(void *arg)
{
    orden_t o;
    for (;;) {
        if (xQueueReceive(s_cola, &o, portMAX_DELAY) != pdTRUE) continue;
        s_parar = false;
        switch (o.tipo) {
        case ORD_REPRODUCIR: {
            const size_t l = strlen(o.ruta);
            if (l > 4 && strcasecmp(o.ruta + l - 4, ".mp3") == 0) trabajo_mp3(o.ruta);
            else trabajo_wav(o.ruta);
            break; }
        case ORD_GRABAR:         trabajo_grabar(&o); break;
        case ORD_RAM_GRABAR:     trabajo_ram_grabar(&o); break;
        case ORD_RAM_REPRODUCIR: trabajo_ram_reproducir(); break;
        }
        __atomic_sub_fetch(&s_pendientes, 1, __ATOMIC_SEQ_CST);
    }
}

void rep_iniciar(void)
{
    s_sb_rep = xStreamBufferCreate(REP_ANILLO_BYTES, 1);
    s_sb_grab = xStreamBufferCreateStatic(GRAB_ANILLO_BYTES, 1, (uint8_t *)s_cap_buf, &s_sb_grab_est);
    s_cola = xQueueCreate(2, sizeof(orden_t));
    if (!s_sb_rep || !s_sb_grab || !s_cola) { printf("#ERROR sin memoria para la tarea de E/S\n"); abort(); }
    xTaskCreatePinnedToCore(tarea_sd, "sd_io", PILA_SD, NULL, PRIORIDAD_SD, &s_h_sd, 0);
}

TaskHandle_t rep_tarea(void) { return s_h_sd; }

bool es_ocupado(void) { return __atomic_load_n(&s_pendientes, __ATOMIC_SEQ_CST) > 0; }
bool grab_usa_cap(void) { return s_grab_cap; }

void rep_parar(void) { s_parar = true; }

static int encargar(const orden_t *o)
{
    if (es_ocupado()) {
        rep_parar();
        for (int k = 0; k < 200 && es_ocupado(); k++) vTaskDelay(pdMS_TO_TICKS(10));
        if (es_ocupado()) { printf("#ERROR la tarea de E/S no termino el trabajo anterior\n"); return -1; }
    }
    __atomic_add_fetch(&s_pendientes, 1, __ATOMIC_SEQ_CST);
    if (xQueueSend(s_cola, o, 0) != pdTRUE) {
        __atomic_sub_fetch(&s_pendientes, 1, __ATOMIC_SEQ_CST);
        return -1;
    }
    return 0;
}

int rep_reproducir(const char *ruta)
{
    orden_t o = { .tipo = ORD_REPRODUCIR };
    snprintf(o.ruta, sizeof o.ruta, "%s", ruta);
    return encargar(&o);
}

int rep_ram(void)
{
    if (!s_ram.datos || s_ram.muestras == 0) { printf("No hay grabacion en RAM ('ram grabar [s]')\n"); return -1; }
    orden_t o = { .tipo = ORD_RAM_REPRODUCIR };
    return encargar(&o);
}

int grab_archivo(float segundos, grab_formato_t f, grab_fuente_t fu, const char *ruta)
{
    orden_t o = { .tipo = ORD_GRABAR, .formato = f, .fuente = fu, .seg = segundos };
    if (segundos > GRAB_SEG_MAX) o.seg = GRAB_SEG_MAX;
    if (ruta) snprintf(o.ruta, sizeof o.ruta, "%s", ruta);
    else if (sd_nombre_nuevo(f == GRAB_ADPCM ? "ADPC" : "GRAB", o.ruta, sizeof o.ruta) != 0) {
        printf("#ERROR microSD no disponible\n");
        return -1;
    }
    return encargar(&o);
}

void ram_liberar(void)
{
    if (es_ocupado()) { rep_parar(); for (int k = 0; k < 200 && es_ocupado(); k++) vTaskDelay(pdMS_TO_TICKS(10)); }
    if (s_ram.datos) heap_caps_free(s_ram.datos);
    memset(&s_ram, 0, sizeof s_ram);
}

int grab_ram(float segundos, grab_formato_t f, grab_fuente_t fu)
{
    if (segundos <= 0.0f) segundos = 5.0f;
    if (segundos > RAM_SEG_MAX) segundos = RAM_SEG_MAX;
    ram_liberar();
    const uint32_t fs = (uint32_t)s_fs, n = (uint32_t)(segundos * fs);
    const size_t b16 = (size_t)n * 2, bf = (size_t)n * 4;
    const size_t bima = (size_t)((n + IMA_MUESTRAS_BLOQUE - 1) / IMA_MUESTRAS_BLOQUE) * IMA_BLOQUE_BYTES;
    const size_t bytes = (f == GRAB_ADPCM) ? bima : b16;
    printf("10(e): %.2f s a %lu Hz = %lu muestras -> int16 %u B | float %u B | IMA ADPCM %u B\n", segundos, (unsigned long)fs,
           (unsigned long)n, (unsigned)b16, (unsigned)bf, (unsigned)bima);
    printf("       SRAM interna libre %u B, bloque contiguo mayor %u B", (unsigned)heap_caps_get_free_size(MALLOC_CAP_INTERNAL),
           (unsigned)heap_caps_get_largest_free_block(MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT));
#if CONFIG_SPIRAM
    printf(" | PSRAM libre %u B", (unsigned)heap_caps_get_free_size(MALLOC_CAP_SPIRAM));
#endif
    printf("\n");
    uint8_t *d = heap_caps_malloc(bytes, MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT);
#if CONFIG_SPIRAM
    if (!d) d = heap_caps_malloc(bytes, MALLOC_CAP_SPIRAM);
#endif
    if (!d) {
        printf("#ERROR no caben %u B en la RAM (este ESP32-WROOM-32 no tiene PSRAM). Usar ADPCM, menos segundos o fs 16000.\n",
               (unsigned)bytes);
        return -1;
    }
    s_ram.datos = d;
    s_ram.bytes = bytes;
    s_ram.formato = f;
    s_ram.fs = fs;
    s_ram.capacidad = n;
    printf("       reservados %u B en %s\n", (unsigned)bytes,
           esp_ptr_internal(d) ? "SRAM interna" : "PSRAM");
    orden_t o = { .tipo = ORD_RAM_GRABAR, .formato = f, .fuente = fu, .seg = segundos };
    return encargar(&o);
}

void ram_info(void)
{
    if (!s_ram.datos) { printf("RAM: sin grabacion\n"); return; }
    printf("RAM: %s, %lu Hz, %.2f s (%lu muestras), %u de %u B%s\n", s_ram.formato == GRAB_ADPCM ? "IMA ADPCM" : "PCM 16",
           (unsigned long)s_ram.fs, s_ram.fs ? (double)s_ram.muestras / s_ram.fs : 0.0, (unsigned long)s_ram.muestras,
           (unsigned)s_ram.usados, (unsigned)s_ram.bytes, es_ocupado() ? " (trabajo en curso)" : "");
}

void rep_imprimir_estado(void)
{
    static const char *E[] = { "inactivo", "preparando", "sonando" };
    printf("E/S: %s | reproduccion %s%s%s | grabacion %s | anillo rep %u/%d B\n", es_ocupado() ? "ocupada" : "libre",
           E[g_rep.estado], g_rep.estado != REP_INACTIVO ? ": " : "", g_rep.estado != REP_INACTIVO ? g_rep.nombre : "",
           g_grab.activa ? "activa" : "no", (unsigned)(s_sb_rep ? xStreamBufferBytesAvailable(s_sb_rep) : 0), REP_ANILLO_BYTES);
    if (g_rep.estado != REP_INACTIVO) {
        printf("     %s %lu Hz, %.1f s sonados, subdesbordes %lu, tramas %lu, decodificacion peor %lu us\n", g_rep.tipo,
               (unsigned long)g_rep.fs, g_rep.fs ? (double)g_rep.sonadas / g_rep.fs : 0.0, (unsigned long)g_rep.subdesbordes,
               (unsigned long)g_rep.tramas, (unsigned long)g_rep.t_dec_max_us);
    }
}

/*
 * MT417 - firmware "sistema": microSD por SPI con FATFS (P10 y P11).
 * Pines nativos del VSPI (SPI3_HOST) 18/19/23/5, DMA automatico, 20 MHz.
 * Nombres: con CONFIG_FATFS_LFN_HEAP (sdkconfig.defaults) se ven los nombres largos; sin LFN, FATFS muestra
 * el alias 8.3 (p. ej. "MITEMA~1.MP3"), que tambien sirve para abrir el archivo.
 */
#include <stdio.h>
#include <string.h>
#include <strings.h>
#include <ctype.h>
#include <stdlib.h>
#include <dirent.h>
#include <sys/stat.h>

#include "esp_vfs_fat.h"
#include "sdmmc_cmd.h"
#include "driver/sdspi_host.h"
#include "driver/spi_common.h"
#include "esp_err.h"

#include "almacen.h"
#include "wav_io.h"

static sdmmc_card_t *s_tarjeta = NULL;
static bool s_bus_listo = false;
static arch_t s_lista[SD_MAX_ARCHIVOS];
static int s_n = 0;

bool sd_montada(void) { return s_tarjeta != NULL; }

int sd_montar(void)
{
    if (s_tarjeta) return 0;
    sdmmc_host_t host = SDSPI_HOST_DEFAULT();
    host.slot = SD_SPI_HOST;
    host.max_freq_khz = SD_FREQ_KHZ;
    if (!s_bus_listo) {
        spi_bus_config_t bus = {
            .mosi_io_num = PIN_SD_MOSI, .miso_io_num = PIN_SD_MISO, .sclk_io_num = PIN_SD_SCK,
            .quadwp_io_num = -1, .quadhd_io_num = -1, .max_transfer_sz = 4096,
        };
        esp_err_t e = spi_bus_initialize(host.slot, &bus, SDSPI_DEFAULT_DMA);
        if (e != ESP_OK && e != ESP_ERR_INVALID_STATE) {
            printf("microSD: spi_bus_initialize fallo (%s)\n", esp_err_to_name(e));
            return -1;
        }
        s_bus_listo = true;
    }
    sdspi_device_config_t dev = SDSPI_DEVICE_CONFIG_DEFAULT();
    dev.gpio_cs = PIN_SD_CS;
    dev.host_id = host.slot;
    esp_vfs_fat_sdmmc_mount_config_t mc = {
        .format_if_mount_failed = false,   /* nunca formatear la tarjeta del usuario */
        .max_files = 4,
        .allocation_unit_size = 16 * 1024,
    };
    esp_err_t e = esp_vfs_fat_sdspi_mount(SD_PUNTO, &host, &dev, &mc, &s_tarjeta);
    if (e != ESP_OK) {
        s_tarjeta = NULL;
        printf("microSD: no se pudo montar (%s). Revisar la tarjeta (FAT32), CS=%d SCK=%d MISO=%d MOSI=%d y 3.3 V.\n",
               esp_err_to_name(e), PIN_SD_CS, PIN_SD_SCK, PIN_SD_MISO, PIN_SD_MOSI);
        return -1;
    }
    printf("microSD montada en %s (SPI %d kHz)\n", SD_PUNTO, SD_FREQ_KHZ);
    return 0;
}

void sd_desmontar(void)
{
    if (!s_tarjeta) return;
    esp_vfs_fat_sdcard_unmount(SD_PUNTO, s_tarjeta);
    s_tarjeta = NULL;
    s_n = 0;
    printf("microSD desmontada (ya se puede retirar)\n");
}

void sd_info(void)
{
    if (!s_tarjeta) { printf("microSD no montada (comando 'sd montar')\n"); return; }
    sdmmc_card_print_info(stdout, s_tarjeta);
    uint64_t total = 0, libre = 0;
    if (esp_vfs_fat_info(SD_PUNTO, &total, &libre) == ESP_OK) {
        printf("FAT: %.1f MB en total, %.1f MB libres\n", total / 1048576.0, libre / 1048576.0);
    }
}

static int termina_en(const char *s, const char *ext)
{
    size_t a = strlen(s), b = strlen(ext);
    return a > b && strcasecmp(s + a - b, ext) == 0;
}

static int comparar(const void *a, const void *b)
{
    return strcasecmp(((const arch_t *)a)->nombre, ((const arch_t *)b)->nombre);
}

int sd_escanear(bool imprimir)
{
    s_n = 0;
    if (!s_tarjeta && sd_montar() != 0) return 0;
    DIR *d = opendir(SD_PUNTO);
    if (!d) { printf("microSD: no se pudo abrir %s\n", SD_PUNTO); return 0; }
    struct dirent *e;
    char ruta[SD_NOMBRE_MAX + 8];
    while ((e = readdir(d)) != NULL && s_n < SD_MAX_ARCHIVOS) {
        if (e->d_type == DT_DIR) continue;
        arch_tipo_t t;
        if (termina_en(e->d_name, ".wav")) t = ARCH_WAV;
        else if (termina_en(e->d_name, ".mp3")) t = ARCH_MP3;
        else continue;
        if (strlen(e->d_name) >= SD_NOMBRE_MAX) { printf("(se omite un nombre de mas de %d letras)\n", SD_NOMBRE_MAX - 1); continue; }
        arch_t *a = &s_lista[s_n++];
        const size_t ln = strlen(e->d_name);          /* < SD_NOMBRE_MAX (revisado arriba) */
        memcpy(a->nombre, e->d_name, ln + 1);
        a->tipo = t;
        snprintf(ruta, sizeof ruta, "%s/%.*s", SD_PUNTO, (int)(SD_NOMBRE_MAX - 1), e->d_name);
        struct stat st;
        a->bytes = (stat(ruta, &st) == 0) ? (uint32_t)st.st_size : 0;
    }
    closedir(d);
    qsort(s_lista, (size_t)s_n, sizeof(arch_t), comparar);
    if (imprimir) {
        printf("#LISTA %d archivos de audio en %s\n", s_n, SD_PUNTO);
        uint8_t cab[WAV_CABECERA_BYTES];
        for (int i = 0; i < s_n; i++) {
            const arch_t *a = &s_lista[i];
            char desc[80] = "MP3";
            if (a->tipo == ARCH_WAV) {
                snprintf(ruta, sizeof ruta, "%s/%.*s", SD_PUNTO, (int)(SD_NOMBRE_MAX - 1), a->nombre);
                FILE *f = fopen(ruta, "rb");
                size_t n = f ? fread(cab, 1, sizeof cab, f) : 0;
                if (f) fclose(f);
                wav_info_t wi;
                int r = wav_analizar_cabecera(cab, n, &wi);
                if (r == 0) {
                    snprintf(desc, sizeof desc, "WAV %s %lu Hz %s %.1f s",
                             wi.formato == WAV_FORMATO_IMA ? "IMA ADPCM" : "PCM 16", (unsigned long)wi.fs,
                             wi.canales == 1 ? "mono" : "estereo", wi.fs ? (double)wi.muestras / wi.fs : 0.0);
                } else {
                    snprintf(desc, sizeof desc, "WAV no soportado (%d)", r);
                }
            }
            printf("  %2d  %-40s %9lu B  %s\n", i, a->nombre, (unsigned long)a->bytes, desc);
        }
    }
    return s_n;
}

int sd_cantidad(void) { return s_n; }

const arch_t *sd_archivo(int i) { return (i >= 0 && i < s_n) ? &s_lista[i] : NULL; }

int sd_ruta(const char *arg, char *ruta, size_t n)
{
    if (!arg || !*arg) return -1;
    if (!s_tarjeta && sd_montar() != 0) return -1;
    if (s_n == 0) sd_escanear(false);
    bool numero = true;
    for (const char *p = arg; *p; p++) if (!isdigit((unsigned char)*p)) numero = false;
    if (numero) {
        const arch_t *a = sd_archivo(atoi(arg));
        if (!a) return -1;
        snprintf(ruta, n, "%s/%.*s", SD_PUNTO, (int)(SD_NOMBRE_MAX - 1), a->nombre);
        return 0;
    }
    snprintf(ruta, n, "%s/%s", SD_PUNTO, arg);
    struct stat st;
    return stat(ruta, &st) == 0 ? 0 : -1;
}

int sd_nombre_nuevo(const char *prefijo, char *ruta, size_t n)
{
    if (!s_tarjeta && sd_montar() != 0) return -1;
    struct stat st;
    for (int k = 1; k < 10000; k++) {
        snprintf(ruta, n, "%s/%.4s%04d.WAV", SD_PUNTO, prefijo, k);
        if (stat(ruta, &st) != 0) return 0;
    }
    return -1;
}

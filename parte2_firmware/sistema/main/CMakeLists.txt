# Sin REQUIRES a proposito: el componente main de ESP-IDF depende entonces de TODOS los componentes
# (drivers, fatfs, esp-dsp, esp_audio_codec, mt417_codec, mt417_wavelet, helix_mp3). Si se agrega REQUIRES, hay que listarlos todos.
idf_component_register(SRCS "main.c" "dsp_basico.c" "eq3.c" "almacen.c" "reproductor.c" "mediciones.c" "lc3_prueba.c" "oled.c"
                       INCLUDE_DIRS ".")

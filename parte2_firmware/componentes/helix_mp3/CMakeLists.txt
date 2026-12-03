# MT417 - P11(a): decodificador MP3 de punto fijo Helix (RealNetworks, RPSL/RCSL), copia de
# github.com/chmorgan/libhelix-mp3 (commit fb0c06b, 2023-10-08) sin la carpeta real/arm (ensamblador ARM).
# En el ESP32 assembly.h usa la rama __xtensa__: MULSHIFT32 con la instruccion MULSH (32x32 -> 32 bits altos).
# Uso: EXTRA_COMPONENT_DIRS = ../componentes en el proyecto y REQUIRES helix_mp3 en main.
idf_component_register(SRCS "mp3dec.c" "mp3tabs.c"
                            "real/bitstream.c" "real/buffers.c" "real/dct32.c" "real/dequant.c" "real/dqchan.c"
                            "real/huffman.c" "real/hufftabs.c" "real/imdct.c" "real/polyphase.c" "real/scalfact.c"
                            "real/stproc.c" "real/subband.c" "real/trigtabs.c"
                       INCLUDE_DIRS "pub"
                       PRIV_INCLUDE_DIRS "real"
                       REQUIRES xtensa)                     # xtensa/config/core-isa.h (MULSH, ABS)
# El decodificador debe correr en tiempo real aunque el proyecto compile en modo depuracion (-Og):
target_compile_options(${COMPONENT_LIB} PRIVATE -O2 -Wno-unused-but-set-variable)

# MT417 - Laboratorio 3-4 - Parte II - firmware "sistema" (P8(e), P9, P10-P13)
cmake_minimum_required(VERSION 3.16)
# Componentes propios: mt417_codec (IMA ADPCM, WAV), mt417_wavelet (DWT) y helix_mp3 (decodificador MP3).
# main no declara REQUIRES, asi que ESP-IDF le da acceso a todos los componentes (los propios incluidos).
set(EXTRA_COMPONENT_DIRS ${CMAKE_CURRENT_LIST_DIR}/../componentes)
include($ENV{IDF_PATH}/tools/cmake/project.cmake)
project(sistema)

# Arreglo para esp_audio_codec (10(f), LC3): su CMakeLists agrega al enlazador "-L <ruta>" con un espacio despues
# de -L. Como la ruta del proyecto tiene un espacio ("Gianpiero Taipe"), el enlazador la parte en dos y falla con
# "cannot find Taipe/...". Ese -L sobra (las bibliotecas ya se enlazan con su ruta completa), asi que se quita.
idf_build_get_property(componentes_build BUILD_COMPONENTS)
if("espressif__esp_audio_codec" IN_LIST componentes_build)
    idf_component_get_property(lib_acodec espressif__esp_audio_codec COMPONENT_LIB)
    foreach(prop LINK_LIBRARIES INTERFACE_LINK_LIBRARIES)
        get_target_property(valor ${lib_acodec} ${prop})
        if(valor)
            list(FILTER valor EXCLUDE REGEX "^(\\$<LINK_ONLY:)?-L ")
            set_target_properties(${lib_acodec} PROPERTIES ${prop} "${valor}")
        endif()
    endforeach()
endif()

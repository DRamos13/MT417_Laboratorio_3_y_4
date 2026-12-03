# MT417 - componente portable de codecs (P10: IMA ADPCM y WAV). Sin dependencias del ESP32.
# Para usarlo desde un proyecto ESP-IDF, en su CMakeLists.txt (antes de project()):
#   set(EXTRA_COMPONENT_DIRS ${CMAKE_CURRENT_LIST_DIR}/../componentes)
# main sin REQUIRES ya lo ve (si main declara REQUIRES, agregar mt417_codec a la lista)
idf_component_register(SRCS "ima_adpcm.c" "wav_io.c"
                       INCLUDE_DIRS ".")

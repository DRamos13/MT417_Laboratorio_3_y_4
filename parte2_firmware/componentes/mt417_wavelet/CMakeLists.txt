# MT417 - componente portable de wavelets (P13: DWT por lifting Haar/db2). Sin dependencias del ESP32.
# Se usa igual que mt417_codec: EXTRA_COMPONENT_DIRS = ../componentes (main sin REQUIRES ya lo ve).
idf_component_register(SRCS "dwt.c"
                       INCLUDE_DIRS ".")

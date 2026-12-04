# Plan del informe (borrar antes de la entrega)

Estado al 04/12/2026. Estructura exigida: Sección 7 del enunciado (LaTeX en `/informe`, cuerpo ≤ 30 páginas, entrega `MT417_L34_GRUPO.pdf`).

## Hecho
- `parte1_mp3/main_parte1.m`: regenera todas las figuras y tablas de P1 a P6 (40 scripts, ~6 min en MATLAB R2023b). Bitácora: `datos/resultados/main_parte1_log.txt`.
- `informe/main.tex`, `informe/secciones/*.tex` y `informe/referencias.bib` (las 40 referencias del enunciado).
- `informe/secciones/04_parte1_mp3.tex`: capítulo de la Parte I completo.
- P5(c) repetido con ffmpeg 9.1: 0 mensajes de error.
- P6(d): se entrega como limitación declarada. Las corridas que no pasaron el criterio de la referencia oculta están en `datos/resultados/P6_calidad/escucha/descartados/`.
- `informe/NOTAS_SUSTENTACION_P1.md`: notas para la sustentación (no entran al PDF).

## Siguientes pasos
1. Marco teórico de la Parte I (`03_marco_teorico.tex`: psicoacústica, bancos de filtros y MDCT, cuantificación y Huffman).
2. Apéndice A (código MATLAB por bloque) y Apéndice E (tablas completas; lo cita P6(a)) en `10_apendices.tex`.
3. Compilar (MiKTeX u Overleaf): revisar errores y número de páginas.
4. Introducción, Parte II (P7–P12; evidencias en `datos/resultados/P07..P12` y `LEEME_evidencias_parte2.md`), P13, discusión integradora (figura tasa–distorsión común y tabla de costo), conclusiones y resumen.
5. Apéndices B, C, D y F.

## Antes de entregar
- Buscar `\pendiente` en `informe/` (debe quedar en cero).
- Borrar este archivo y `informe/NOTAS_SUSTENTACION_P1.md`.

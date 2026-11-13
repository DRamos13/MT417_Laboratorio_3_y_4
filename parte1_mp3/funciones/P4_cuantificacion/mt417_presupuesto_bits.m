function P = mt417_presupuesto_bits(kbps, fs, nTramas)
%MT417_PRESUPUESTO_BITS Presupuesto de bits de Layer III en mono: por trama y por granulo.
%   P = mt417_presupuesto_bits(kbps, fs, nTramas)        p. ej. mt417_presupuesto_bits(64, 44100, 100)
%
%   Una trama son 1152 muestras = 2 granulos de 576. Bits medios por trama:
%       bits_trama_media = 1152 * kbps*1000 / fs           (64 kbit/s, 44.1 kHz: 1671.84 bits)
%   Como la trama tiene un numero entero de bytes, unas tramas llevan un byte de relleno (padding) y
%   otras no (mt417_longitud_trama, regla de dist10). De cada trama se descuentan:
%       32 bits de cabecera + 136 bits de informacion lateral (side info, mono) = 168 bits
%   y lo que queda se reparte en partes iguales entre los dos granulos:
%       mean_bits = (bitsPorTrama - 168) / 2                (64 kbit/s: ~752 bits por granulo)
%   mean_bits es el presupuesto MEDIO de part2_3_length (factores de escala + Huffman) por granulo.
%   SIN reserva: max_bits = mean_bits en todos los granulos.
%   CON reserva: max_bits lo decide mt417_reservorio('max_bits', st, pe, mean_bits) a partir de la PE.
%   (No se usa CRC: si se activara, restar 16 bits por trama.)
%
%   Salida P: kbps, fs, bits_trama_media, cabecera (32), side_info (136), bitsPorTrama (nTramas x 1),
%   padding (nTramas x 1), mean_bits (nTramas x 1), mean_bits_medio (escalar).
% Autor: Daniel Ramos. Compatible con MATLAB R2021a y Octave.
if nargin < 3, nTramas = 1; end
[bitsPorTrama, mean_bits, padding] = mt417_longitud_trama(kbps, fs, nTramas);
P = struct('kbps', kbps, 'fs', fs, 'bits_trama_media', 1152 * kbps * 1000 / fs, ...
    'cabecera', 32, 'side_info', 136, 'bitsPorTrama', bitsPorTrama(:), 'padding', padding(:), ...
    'mean_bits', mean_bits(:), 'mean_bits_medio', mean(mean_bits));
end

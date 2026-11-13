function T = mt417_recorrer_tramas(bytes)
% MT417_RECORRER_TRAMAS  Recorre un .mp3 trama a trama leyendo solo las cabeceras (5(a), 5(d)).
% Autor: Daniel Ramos
%   T = mt417_recorrer_tramas(bytes)
%   T (struct arreglo, una por trama): pos (byte inicial, base 1), len (bytes), kbps, padding,
%   proteccion (1 = sin CRC), modo, version, capa, iniDatos / finDatos (bytes de la ranura de datos
%   principales, despues de cabecera, CRC e informacion lateral de 17 bytes).
%   Longitud de trama de Layer III: floor(144 R / fs) + padding bytes (R en bit/s).
tasas = [32 40 48 56 64 80 96 112 128 160 192 224 256 320];
bytes = uint8(bytes(:)); nB = numel(bytes); pos = 1;
T = struct('pos', {}, 'len', {}, 'kbps', {}, 'padding', {}, 'proteccion', {}, 'modo', {}, ...
    'version', {}, 'capa', {}, 'iniDatos', {}, 'finDatos', {});
while pos + 3 <= nB
    assert(bytes(pos) == 255 && bitand(bytes(pos+1), 224) == 224, 'sin sincronia en el byte %d', pos);
    b1 = double(bytes(pos+1)); b2 = double(bytes(pos+2)); b3 = double(bytes(pos+3));
    k = numel(T) + 1;
    T(k).version = bitand(bitshift(b1, -3), 3);  T(k).capa = bitand(bitshift(b1, -1), 3);
    T(k).proteccion = bitand(b1, 1);  T(k).kbps = tasas(bitshift(b2, -4));
    T(k).padding = bitand(bitshift(b2, -1), 1);  T(k).modo = bitshift(b3, -6);
    T(k).len = floor(144000 * T(k).kbps / 44100) + T(k).padding;
    T(k).pos = pos;
    cab = 4 + 2*(T(k).proteccion == 0);
    T(k).iniDatos = pos + cab + 17;  T(k).finDatos = min(pos + T(k).len - 1, nB);
    pos = pos + T(k).len;
end
end

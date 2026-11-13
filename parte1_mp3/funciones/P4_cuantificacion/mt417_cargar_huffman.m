function H = mt417_cargar_huffman(rutaDatos, archivo)
%MT417_CARGAR_HUFFMAN Tablas de Huffman de Layer III (ISO 11172-3, Tabla B.7).
%   H = mt417_cargar_huffman(rutaDatos)          lee datos/referencias/huffman_iso.txt
%   H = mt417_cargar_huffman(rutaDatos, archivo) lee otro archivo con el mismo formato
%
%   H es un arreglo de 34 estructuras; la tabla n de la norma esta en H(n+1):
%     n        numero de tabla (0..31 pares; 32 = tabla A y 33 = tabla B de cuadruplas)
%     xlen     tamano en x (16 en las tablas con escape 15..31; 1 en 32 y 33)
%     ylen     tamano en y (16 en las tablas 32 y 33: indice de cuadrupla)
%     linbits  bits de escape (tablas 16..23 y 24..31); linmax = 2^linbits - 1
%     ref      -1 si la tabla tiene codigos propios; si no, tabla de la que los toma
%     hlen     matriz xlen x ylen de longitudes: hlen(x+1, y+1) para el par (x, y)
%     hcod     matriz xlen x ylen con el valor numerico del codigo (MSB primero)
%     vacia    true en las tablas 0, 4 y 14 (sin codigos; la 0 cuesta 0 bits)
%   En las tablas 32 y 33, hlen(1, k+1) y hcod(1, k+1) corresponden al indice
%   k = 8v + 4w + 2x + y de la norma (v = primer valor de la cuadrupla).
%   OJO (hallazgo R): el codificador de dist10 usa k = v + 2w + 4x + 8y.
%
%   Las tablas se extraen AUTOMATICAMENTE de dist10 (lsf/encoder/tables/huffcode)
%   con herramientas/extraer_huffman_iso.py, cotejadas con shine (0 diferencias);
%   ver datos/fuentes_huffman.txt. Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
if nargin < 2, archivo = 'huffman_iso.txt'; end
ruta = fullfile(rutaDatos, archivo);
fid = fopen(ruta, 'r');
if fid < 0
    error('No se encuentra %s (ver herramientas/extraer_huffman_iso.py).', ruta);
end
limpiar = onCleanup(@() fclose(fid));

plantilla = struct('n', 0, 'xlen', 0, 'ylen', 0, 'linbits', 0, 'linmax', 0, ...
                   'ref', -1, 'hlen', [], 'hcod', [], 'vacia', true);
H = repmat(plantilla, 1, 34);
actual = 0;                                       % indice (1..34) de la tabla abierta
while true
    linea = fgetl(fid);
    if ~ischar(linea), break; end
    linea = strtrim(linea);
    if isempty(linea) || linea(1) == '#', continue; end
    if linea(1) == 'T'
        v = sscanf(linea(2:end), '%d');
        actual = v(1) + 1;
        H(actual).n = v(1);   H(actual).xlen = v(2);   H(actual).ylen = v(3);
        H(actual).linbits = v(4);   H(actual).ref = v(5);
        H(actual).linmax = 2^v(4) - 1;
        H(actual).hlen = zeros(max(v(2),1), max(v(3),1));
        H(actual).hcod = zeros(max(v(2),1), max(v(3),1));
    else
        c = textscan(linea, '%d %d %d %s');
        x = double(c{1});  y = double(c{2});  hl = double(c{3});  cod = c{4}{1};
        if numel(cod) ~= hl
            error('%s: codigo de longitud incorrecta en la tabla %d', archivo, actual-1);
        end
        H(actual).hlen(x+1, y+1) = hl;
        H(actual).hcod(x+1, y+1) = bin2dec(cod);
        H(actual).vacia = false;
    end
end
% Tablas que copian los codigos de otra (17..23 -> 16, 25..31 -> 24)
for k = 1:34
    if H(k).ref >= 0
        r = H(k).ref + 1;
        if H(r).xlen ~= H(k).xlen || H(r).ylen ~= H(k).ylen
            error('%s: la tabla %d no coincide en tamano con su referencia %d', ...
                archivo, k-1, r-1);
        end
        H(k).hlen = H(r).hlen;   H(k).hcod = H(r).hcod;   H(k).vacia = H(r).vacia;
    end
end
if any(arrayfun(@(t) t.n, H) ~= 0:33)
    error('%s: faltan tablas (se esperaban 0..33)', archivo);
end
end

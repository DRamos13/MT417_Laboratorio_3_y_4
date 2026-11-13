function C = mt417_contar_bits_huffman(ix, tipo, cfg)
%MT417_CONTAR_BITS_HUFFMAN Bits de Huffman de un espectro cuantificado, con las tablas y regiones elegidas.
%   C = mt417_contar_bits_huffman(ix, tipo)
%   C = mt417_contar_bits_huffman(ix, tipo, cfg)
%     ix    576 x 1 (o 18 x 32: se usa ix(:)) valores cuantificados, con o sin signo, orden de dist10
%           (indice 18*sb + k; en bloque corto 3*m + l dentro de cada subbanda = 3*k + w global)
%     tipo  0 normal, 1 inicio, 2 corto, 3 parada
%     cfg.orden_count1  'iso' (por defecto, la norma) o 'dist10' (hallazgo R)
%   Salida C: la de mt417_count_bits (big_values, count1, table_select, region0_count, region1_count,
%   count1table_select, address1..3, bits_big, bits_count1, bits) mas el desglose:
%     C.bits_codigos   bits de los codigos de Huffman de big_values (sin linbits ni signos)
%     C.bits_linbits   bits de escape (tablas 16..31, valores >= 15)
%     C.bits_signos_big  bits de signo de big_values
%     (bits_big = bits_codigos + bits_linbits + bits_signos_big; bits = bits_big + bits_count1)
% Autor: Daniel Ramos. Compatible con MATLAB R2021a y Octave.
if nargin < 3, cfg = struct(); end
if ~isfield(cfg, 'orden_count1'), cfg.orden_count1 = 'iso'; end
[H, B] = mt417_p4_tablas();
ix = abs(double(ix(:)));
assert(numel(ix) == 576, 'mt417_contar_bits_huffman: ix debe tener 576 valores');
C = mt417_count_bits(ix, tipo, H, B, cfg);
[X, Y, T] = mt417_p4d_pares(ix, C, tipo, B);
cod = 0; lin = 0; sig = 0;
for m = 1:numel(T)
    t = T(m); x = X(m); y = Y(m);
    if t > 15
        if x > 14, lin = lin + H(t+1).linbits; x = 15; end
        if y > 14, lin = lin + H(t+1).linbits; y = 15; end
    end
    sig = sig + (X(m) ~= 0) + (Y(m) ~= 0);
    cod = cod + H(t+1).hlen(x+1, y+1);
end
C.bits_codigos = cod; C.bits_linbits = lin; C.bits_signos_big = sig;
end

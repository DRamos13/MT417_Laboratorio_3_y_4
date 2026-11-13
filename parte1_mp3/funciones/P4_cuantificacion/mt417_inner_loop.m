function [paso, ix, gi, nq] = mt417_inner_loop(xr, max_bits, paso0, block_type, H, B, cfg)
%MT417_INNER_LOOP Lazo interno de Layer III: el paso mas fino (global_gain menor) que cabe en max_bits.
%   [paso, ix, gi, nq] = mt417_inner_loop(xr, max_bits, paso0, block_type, H, B, cfg)
%     xr        576 x 1, ya con los factores de escala aplicados (mt417_aplicar_escalas)
%     max_bits  bits disponibles para Huffman (huff_bits = max_bits - part2_length)
%     paso0     paso inicial (quantanf, o el que deja la busqueda binaria)
%     cfg.orden_count1  'iso' (por defecto) o 'dist10'
%     cfg.tope_ix       8205 = 8191 + 14 (rango de las tablas con escape; por defecto)
%   Salida: paso (= global_gain - 210), ix (magnitudes), gi (mt417_count_bits), nq = veces que se
%   cuantifico (misma cuenta que n_inner de dist10).
%   Algoritmo (inner_loop, loop.c): paso = paso0 - 1; repetir { repetir { paso++; cuantificar }
%   mientras max(ix) > 8205; contar bits } mientras bits > max_bits. Solo SUBE el paso.
%   Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
if nargin < 7, cfg = struct(); end
if ~isfield(cfg, 'tope_ix'), cfg.tope_ix = 8191 + 14; end
assert(max_bits >= 0, 'mt417_inner_loop: max_bits negativo');
paso = paso0 - 1; nq = 0;
while true
    while true
        paso = paso + 1;
        ix = mt417_quantize(xr, paso, block_type);
        nq = nq + 1;
        if max(ix) <= cfg.tope_ix, break; end
    end
    gi = mt417_count_bits(ix, block_type, H, B, cfg);
    if gi.bits <= max_bits, break; end
end
end

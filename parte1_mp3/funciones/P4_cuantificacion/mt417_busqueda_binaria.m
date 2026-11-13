function [paso, n, traza] = mt417_busqueda_binaria(xr, deseado, inicio, block_type, H, B, cfg)
%MT417_BUSQUEDA_BINARIA bin_search_StepSize de dist10: paso "bueno" para empezar el lazo interno.
%   [paso, n, traza] = mt417_busqueda_binaria(xr, deseado, inicio, block_type, H, B, cfg)
%     deseado   bits objetivo (dist10 pasa max_bits, no huff_bits)
%     inicio    quantanf (limite inferior del intervalo; el superior es 200)
%     n         numero de pruebas (cuantificar + contar bits)
%     traza     n x 3: [paso probado, bits contados, bits > deseado]
%   Algoritmo (loop.c): top = inicio; bot = 200; repetir: next = aint((top+bot)/2); cuantificar con
%   next; bits = count_bits (100000 si ix_max > 8192); si bits > deseado top = next si no bot = next;
%   hasta bits == deseado o |last - next| <= 1. Devuelve el ULTIMO paso probado, que puede quedar
%   por encima del optimo (hallazgo U): el lazo interno solo sube.
%   Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
if nargin < 7, cfg = struct(); end
top = inicio; bot = 200; next = inicio; n = 0; traza = zeros(0, 3);
while true
    last = next;
    next = fix((top + bot) / 2);
    ix = mt417_quantize(xr, next, block_type);
    if max(ix) > 8192
        bits = 100000;
    else
        bits = mt417_count_bits(ix, block_type, H, B, cfg).bits;
    end
    n = n + 1;
    traza(n, :) = [next bits bits > deseado]; %#ok<AGROW>
    if bits > deseado, top = next; else, bot = next; end
    if bits == deseado || abs(last - next) <= 1, break; end
end
paso = next;
end

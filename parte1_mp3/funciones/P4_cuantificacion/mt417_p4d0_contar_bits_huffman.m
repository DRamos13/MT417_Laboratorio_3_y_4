function bits = mt417_p4d0_contar_bits_huffman(ix, gi, H, B, orden)
% Bits de Huffman de un granulo (region big_values + region count1) dadas la
% salida ix (576, orden dist10) y la informacion lateral. Reproduce
% bigv_bitcount, count1_bitcount y HuffmanCode de dist10 (loop.c,
% l3bitstream.c) para granulos de un solo tipo de bloque (sin bloques mixtos).
ix = ix(:);
bits = 0;
if gi.block_type == 2
    % Bloque corto: dentro de cada banda sfb corta, ventana 0, 1 y 2; pares
    % de lineas consecutivas de la misma ventana (ix en orden 3*k + w)
    for sfb = 0:12
        k0 = B.corto(sfb+1);  k1 = B.corto(sfb+2);
        if k0 < 12, t = gi.table_select(1); else, t = gi.table_select(2); end
        for w = 0:2
            for k = k0:2:k1-1
                bits = bits + mt417_p4d0_bits_par(H, t, ix(3*k + w + 1), ix(3*(k+1) + w + 1));
            end
        end
    end
    return;                                      % en bloque corto count1 = 0
end
% Bloque largo, inicio o parada: tres (o dos) regiones de big_values
fin = 2 * gi.big_values;
if gi.block_type == 0
    a1 = B.largo(gi.region0_count + 2);
    a2 = B.largo(gi.region0_count + gi.region1_count + 3);
    lim = [0 a1; a1 a2; a2 fin];
else                                             % inicio/parada (window_switching): 36 lineas + resto
    lim = [0 36; 36 fin; fin fin];
end
for r = 1:3
    t = gi.table_select(r);
    if t == 0, continue; end
    for k = lim(r,1):2:lim(r,2)-1
        bits = bits + mt417_p4d0_bits_par(H, t, ix(k+1), ix(k+2));
    end
end
% Region count1: cuadruplas con |ix| <= 1, tabla A (32) o B (33)
T = H(33 + gi.count1table_select);
for q = 0:gi.count1-1
    v = abs(ix(fin + 4*q + (1:4)));
    if strcmp(orden, 'iso')
        idx = 8*v(1) + 4*v(2) + 2*v(3) + v(4);
    else
        idx = v(1) + 2*v(2) + 4*v(3) + 8*v(4);  % codificador de dist10 (hallazgo R)
    end
    bits = bits + T.hlen(1, idx+1) + sum(v ~= 0);
end
end

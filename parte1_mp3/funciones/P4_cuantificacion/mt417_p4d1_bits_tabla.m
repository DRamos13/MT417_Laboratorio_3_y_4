function b = mt417_p4d1_bits_tabla(ix, ini, fin, t, H)
b = 0; T = H(t+1);
for k = ini:2:fin-1
    x = ix(k+1); y = ix(k+2); lx = 0; ly = 0;
    if t > 15
        if x > 14, lx = T.linbits; x = 15; end
        if y > 14, ly = T.linbits; y = 15; end
    end
    b = b + T.hlen(x+1, y+1) + lx + ly + (x ~= 0) + (y ~= 0);
end
end

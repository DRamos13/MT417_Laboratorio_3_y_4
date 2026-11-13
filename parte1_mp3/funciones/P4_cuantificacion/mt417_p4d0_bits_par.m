function b = mt417_p4d0_bits_par(H, t, x, y)
% Bits de un par (x, y) con la tabla t: codigo + signos + linbits (HuffmanCode).
T = H(t + 1);
x = abs(x);  y = abs(y);
lx = 0;  ly = 0;
if t > 15
    if x > 14, lx = T.linbits; x = 15; end
    if y > 14, ly = T.linbits; y = 15; end
end
b = T.hlen(x+1, y+1) + lx + ly + (x ~= 0) + (y ~= 0);
end

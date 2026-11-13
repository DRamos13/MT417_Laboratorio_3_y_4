function m = mt417_p4d1_mejor_tabla(ix, ini, fin, H)
% Minimo de bits entre todas las tablas que pueden codificar la region (xlen > max o linmax >= max-15)
mx = max(ix(ini+1:fin)); m = inf;
if mx == 0, m = 0; return; end
for t = 1:31
    if H(t+1).vacia, continue; end
    if t <= 15 && H(t+1).xlen <= mx, continue; end
    if t > 15 && (mx - 15 > H(t+1).linmax), continue; end
    m = min(m, mt417_p4d1_bits_tabla(ix, ini, fin, t, H));
end
end

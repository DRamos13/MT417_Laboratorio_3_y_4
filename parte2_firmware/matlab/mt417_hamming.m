function w = mt417_hamming(L)
%MT417_HAMMING Ventana de Hamming simetrica de L puntos (sustituto de hamming(L)).
n = (0:L-1).';
w = 0.54 - 0.46 * cos(2 * pi * n / (L - 1));
end

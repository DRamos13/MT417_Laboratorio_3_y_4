function h = mt417_fir_pasabajo(fc, fs, N)
% MT417_FIR_PASABAJO  FIR pasa bajos por ventana de Hamming (N impar), ganancia 1 en continua.
% Autor: Daniel Ramos.  Se usa para el ancla de 3.5 kHz de la prueba MUSHRA (6(d)).
n = (-(N-1)/2:(N-1)/2)';  wc = 2*fc/fs;
s = ones(size(n));  i = n ~= 0;  s(i) = sin(pi*wc*n(i)) ./ (pi*wc*n(i));
h = wc * s .* (0.54 + 0.46*cos(2*pi*n/(N-1)));  h = h / sum(h);
end

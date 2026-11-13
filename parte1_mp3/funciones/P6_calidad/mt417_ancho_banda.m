function fc = mt417_ancho_banda(x, y, fs)
% MT417_ANCHO_BANDA  Frecuencia de corte efectiva de una senal codificada y frente a la original x (6(c), 6(e)).
% Autor: Daniel Ramos
%   fc = mt417_ancho_banda(x, y, fs)
%   Con el espectro medio (mt417_espectrograma) de ambas, d(f) = Py - Px en dB. El corte es la primera frecuencia
%   sobre 5 kHz a partir de la cual d se mantiene en promedio 20 dB por debajo (media movil de 1 kHz): ahi el
%   codificador dejo de transmitir. (Mirar solo "donde Py se acerca a Px" falla arriba de 19 kHz, donde la
%   original casi no tiene energia.)
[Sx, f] = mt417_espectrograma(x, fs);  Sy = mt417_espectrograma(y, fs);
d = 10*log10(mean(10.^(Sy/10), 2)) - 10*log10(mean(10.^(Sx/10), 2));
n = round(1000/(f(2) - f(1)));  dm = filter(ones(n,1)/n, 1, [d; repmat(d(end), n, 1)]);  dm = dm(n+1:end);   % media hacia adelante
k = find(f > 5000 & dm < -20, 1);
if isempty(k), fc = f(end); else, fc = f(k); end
end

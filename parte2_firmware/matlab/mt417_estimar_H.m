function [H, f, coh] = mt417_estimar_H(x, y, fs, nfft)
%MT417_ESTIMAR_H Estimador H(f) = Sxy(f) / Sxx(f) por Welch (Hann, 50 % de solape).
%   [H, f, coh] = mt417_estimar_H(x, y, fs, nfft)   x: entrada, y: salida (mismo largo, alineadas)
%   coh: coherencia |Sxy|^2/(Sxx Syy); cerca de 1 indica que la estimacion es confiable.
%   Este estimador es insesgado ante ruido aditivo en la SALIDA (no correlacionado con x).
if nargin < 4, nfft = 4096; end
x = x(:); y = y(:); n = min(numel(x), numel(y)); x = x(1:n); y = y(1:n);
w = 0.5 - 0.5 * cos(2*pi*(0:nfft-1).'/nfft);
paso = nfft / 2; nb = floor((n - nfft) / paso) + 1;
assert(nb >= 2, 'Senal demasiado corta para nfft = %d', nfft);
Sxx = zeros(nfft/2+1, 1); Syy = Sxx; Sxy = Sxx;
for k = 0:nb-1
    i = k*paso + (1:nfft);
    X = fft(w .* x(i)); Y = fft(w .* y(i));
    X = X(1:nfft/2+1); Y = Y(1:nfft/2+1);
    Sxx = Sxx + abs(X).^2; Syy = Syy + abs(Y).^2; Sxy = Sxy + conj(X) .* Y;
end
H = Sxy ./ Sxx;
coh = abs(Sxy).^2 ./ (Sxx .* Syy);
f = (0:nfft/2).' * fs / nfft;
end

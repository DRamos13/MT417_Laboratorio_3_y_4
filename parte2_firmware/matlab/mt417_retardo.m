function [d, rho] = mt417_retardo(x, y, maxlag)
%MT417_RETARDO Retardo entero de y respecto de x por correlacion cruzada (FFT), sin toolboxes.
%   [d, rho] = mt417_retardo(x, y, maxlag)  ->  y(n + d) ~ x(n), con 0 <= d <= maxlag.
%   rho = correlacion normalizada en ese retardo (1 = identicas salvo ganancia).
%   Se usa para alinear las salidas de codecs con retardo propio (LC3, Opus) antes de medir SNR y NMR.
%   Compatible con MATLAB R2021a.
x = double(x(:)); y = double(y(:));
n = min(numel(x), numel(y));
L = 2^nextpow2(n + maxlag);
r = real(ifft(conj(fft(x(1:n), L)) .* fft(y(1:n), L)));     % r(k+1) = sum x(m) y(m + k)
[~, i] = max(r(1:maxlag + 1));
d = i - 1;
m = n - d;
rho = sum(x(1:m) .* y(d + (1:m))) / sqrt(sum(x(1:m).^2) * sum(y(d + (1:m)).^2) + eps);
end

function r = mt417_error_borde(x, y, N, b)
%MT417_ERROR_BORDE Error cuadratico medio en los bordes de trama (b muestras a cada lado de cada multiplo de N)
%   dividido por el del resto. r ~ 1: sin artefacto de borde; r >> 1: el procesamiento por tramas deja marcas.
%   r = mt417_error_borde(x, y, N)  (b = 32 por defecto). Compatible con MATLAB R2021a.
if nargin < 4, b = 32; end
e2 = (x(:) - y(:)).^2; n = (0:numel(e2)-1).';
d = mod(n, N); borde = d < b | d >= N - b;
r = mean(e2(borde)) / max(mean(e2(~borde)), eps);
end

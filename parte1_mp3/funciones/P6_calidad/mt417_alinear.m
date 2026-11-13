function lag = mt417_alinear(y, x, maxLag)
% MT417_ALINEAR  Retardo (en muestras) de y respecto de x por correlacion cruzada.
% Autor: Daniel Ramos
%   lag = mt417_alinear(y, x, maxLag)   y(n + lag) ~ x(n). Busca en 0..maxLag sobre un tramo de 2 s.
x = x(:); y = y(:);
a = min(5000, max(1, floor(numel(x)/4)));  m = (a : min(numel(x), a + 88200)).';
m = m(m + maxLag <= numel(y));
mejor = -Inf; lag = 0;
for d = 0:maxLag
    c = sum(x(m) .* y(m + d));
    if c > mejor, mejor = c; lag = d; end
end
end

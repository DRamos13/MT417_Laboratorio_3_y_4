function y = mt417_limitador(x, umbral, rel)
%MT417_LIMITADOR Limitador de picos muestra a muestra: ataque instantaneo, liberacion exponencial.
%   y = mt417_limitador(x, umbral, rel); umbral lineal (p. ej. 10^(-1/20)); rel = exp(-1/(T_rel fs)).
%   La ganancia baja de inmediato lo necesario para que |y| <= umbral y vuelve a 1 con constante T_rel.
g = 1; y = zeros(size(x));
for n = 1:numel(x)
    a = abs(x(n));
    gn = 1; if a > umbral, gn = umbral / a; end
    if gn < g, g = gn; else, g = gn + (g - gn) * rel; end
    y(n) = g * x(n);
end
end

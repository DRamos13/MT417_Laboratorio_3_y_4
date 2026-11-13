function XR = mt417_analizar_xr(x, tipos, C)
% MT417_ANALIZAR_XR  MDCT de una senal con una secuencia de tipos de bloque dada (P1 + P3, sin modelo).
% Autor: Daniel Ramos
%   XR = mt417_analizar_xr(x, tipos, C)     x en +-1; tipos 1 x G; C ventana de analisis
%   XR : 576 x G, xr(:) de cada granulo (escala de dist10). Se usa para llevar el ERROR de un codec al
%   dominio MDCT con los mismos bloques que el original y compararlo con la mascara (NMR, Problema 6).
G = numel(tipos);  x = x(:);  x = [x; zeros(max(0, 576*G - numel(x)), 1)];
XR = zeros(576, G);  stA = [];  stM = [];
for g = 1:G
    [S, stA] = mt417_polyphase_analysis(x((g-1)*576 + (1:576)), C, stA);
    [X, stM] = mt417_mdct_hibrida(S, tipos(g), stM);
    X = mt417_antialias(X, tipos(g), false);
    XR(:, g) = X(:);
end
end

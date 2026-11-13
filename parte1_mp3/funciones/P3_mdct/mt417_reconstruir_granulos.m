function y = mt417_reconstruir_granulos(XR, tipos, D)
% MT417_RECONSTRUIR_GRANULOS  Decodificador a partir de los xr de cada granulo (P3 + P1).
% Autor: Daniel Ramos
%   y = mt417_reconstruir_granulos(XR, tipos, D)
%   XR    : 576 x G (xr(:) de cada granulo, escala de dist10; cuantificado o no)
%   tipos : 1 x G (0..3)
%   D     : ventana de sintesis (512 x 1)
%   y     : (576 G) x 1 en +-1. Retardo respecto de la entrada: 481 + 576 = 1057 muestras.
% Por granulo: mariposas inversas -> IMDCT con solape y suma (incluye deshacer la inversion de
% frecuencia) -> banco polifasico de sintesis.
G = size(XR, 2);  y = zeros(576*G, 1);  stI = [];  stS = [];
for g = 1:G
    X = reshape(XR(:, g), 18, 32);
    X = mt417_antialias(X, tipos(g), true);
    [S, stI] = mt417_imdct_hibrida(X, tipos(g), stI);
    [y((g-1)*576 + (1:576)), stS] = mt417_polyphase_synthesis(S, D, stS);
end
end

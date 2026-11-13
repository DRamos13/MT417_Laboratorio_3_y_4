function Z = mt417_codificar_cadena(x, P, C, cfg)
% MT417_CODIFICAR_CADENA  Analisis completo de una senal, granulo a granulo (P1 + P2 + P3).
% Autor: Daniel Ramos
%   Z = mt417_codificar_cadena(x, P, C, cfg)
%   x   : senal mono en +-1, 44.1 kHz (audioread). Se completa con ceros hasta G granulos.
%   P   : tablas del modelo (mt417_cargar_psy_data);  C : ventana de analisis (512 x 1)
%   cfg.forzar_largos  false (por defecto): tipos por PE (mt417_conmutacion);
%                      true: todos los granulos con tipo 0 (caso "solo bloques largos" del 3(f))
%   cfg.umbralPE       1800
%   cfg.G              numero de granulos (por defecto ceil(numel(x)/576)); se redondea a par (2 por trama)
%   cfg.adelanto       1 (por defecto) o 0 (como p3f0): la MDCT del granulo g usa el modelo psicoacustico
%                      (PE, tipo y ratios) calculado con las muestras del granulo g + 1. Con 1 el centro de
%                      la FFT larga queda alineado con el bloque MDCT (el banco polifasico retrasa la senal),
%                      como hace dist10, y la ventana corta llega a tiempo al ataque.
% Por granulo g (mismas convenciones que p3f0 y mt417_analizar_senal):
%   1) modelo psicoacustico sobre el buffer de 1344 muestras en escala +-32768 (las 576 nuevas del
%      granulo g mas las 768 previas): impredictibilidad, tonalidad, umbral largo (ratio_l, 21 x 1),
%      umbral corto (ratio_s, 12 x 3, mt417_umbral_corto) y PE;
%   2) tipo de bloque con la maquina de estados (o 0 si forzar_largos);
%   3) banco polifasico -> MDCT hibrida -> mariposas: xr (18 x 32, escala de dist10);
%   4) xmin = ratio * en_xr / bw con mt417_calc_xmin (cierra el pendiente de 2(d)).
% Z.G, Z.tipo (1 x G), Z.pe (1 x G), Z.xr (576 x G, xr(:) del granulo), Z.xmin (1 x G cell: 21 x 1 o 12 x 3),
% Z.ratio_l (21 x G), Z.ratio_s (12 x 3 x G).
if nargin < 4, cfg = struct(); end
if ~isfield(cfg, 'forzar_largos'), cfg.forzar_largos = false; end
if ~isfield(cfg, 'umbralPE'), cfg.umbralPE = 1800; end
if ~isfield(cfg, 'adelanto'), cfg.adelanto = 1; end
x = x(:);
if ~isfield(cfg, 'G'), cfg.G = ceil(numel(x) / 576); end
G = cfg.G + mod(cfg.G, 2);                       % numero par de granulos: tramas completas
x = [x; zeros(max(0, G*576 - numel(x)), 1)];  x = x(1:G*576);
[~, B] = mt417_p4_tablas();
Z = struct('G', G, 'tipo', zeros(1,G), 'pe', zeros(1,G), 'xr', zeros(576,G), ...
    'ratio_l', zeros(21,G), 'ratio_s', zeros(12,3,G));
Z.xmin = cell(1, G);
savebuf = zeros(1344,1);  stC = [];  stU = [];  tipoOld = 0;  stA = [];  stM = [];
a = cfg.adelanto;
xa = [x; zeros(576*a, 1)];
pe = zeros(1, G+a);  rl = zeros(21, G+a);  rs = zeros(12, 3, G+a);
% 1) modelo psicoacustico de todos los granulos (escala de 16 bits)
for g = 1:G+a
    savebuf(1:768) = savebuf(577:1344);
    savebuf(769:1344) = xa((g-1)*576 + (1:576)) * 32768;
    [cw, info, stC] = mt417_impredictibilidad(savebuf, stC, 'dist10');
    T = mt417_tonalidad(info.energia, cw, P);
    [U, stU] = mt417_umbral(T, P, stU);
    Us = mt417_umbral_corto(info.energia_s, P);
    pe(g) = mt417_pe(T.eb, U.thr, P);  rl(:, g) = U.ratio(:);  rs(:, :, g) = Us.ratio;
end
for g = 1:G
    k = g + a;                                   % granulo del modelo que corresponde a esta MDCT
    % 2) tipo de bloque
    [t, tipoOld] = mt417_conmutacion(pe(k), tipoOld, cfg.umbralPE);
    if cfg.forzar_largos, t = 0; end
    Z.tipo(g) = t;  Z.pe(g) = pe(k);
    % 3) P1 + P3
    [S, stA] = mt417_polyphase_analysis(x((g-1)*576 + (1:576)), C, stA);
    [X, stM] = mt417_mdct_hibrida(S, t, stM);
    X = mt417_antialias(X, t, false);
    Z.xr(:, g) = X(:);
    % 4) xmin
    Z.ratio_l(:, g) = rl(:, k);  Z.ratio_s(:, :, g) = rs(:, :, k);
    Z.xmin{g} = mt417_calc_xmin(X(:), rl(:, k), rs(:, :, k), t, B);
end
end

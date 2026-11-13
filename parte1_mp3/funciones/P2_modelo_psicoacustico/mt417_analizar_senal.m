function R = mt417_analizar_senal(x, P, umbralPE)
% MT417_ANALIZAR_SENAL  Modelo psicoacustico II + PE + conmutacion, granulo a granulo.
% Autor: Daniel Ramos
%   R = mt417_analizar_senal(x, P, umbralPE)
%   x : senal mono en escala de enteros de 16 bits (+-32768), 44.1 kHz
%   P : tablas (mt417_cargar_psy_data);  umbralPE : 1800 en la norma
% Variante 'dist10' de la impredictibilidad (la del software de referencia).
% R.pe, R.peD10, R.tipo (1 x nGr), R.eb, R.thr, R.tbb (nB x nGr), R.energia (513 x nGr).
% El granulo g usa las muestras (g-1)*576+1 ... g*576 mas las 768 previas del buffer.
if nargin < 3 || isempty(umbralPE), umbralPE = 1800; end
x = x(:);
nGr = floor((numel(x) - 768)/576) + 1;
nGr = max(nGr, 1);
nB = numel(P.largo.numlines);
R.pe = zeros(1,nGr);  R.peD10 = zeros(1,nGr);  R.tipo = zeros(1,nGr);
R.eb = zeros(nB,nGr);  R.thr = zeros(nB,nGr);  R.tbb = zeros(nB,nGr);
R.energia = zeros(513,nGr);
savebuf = zeros(1344,1);  stC = [];  stU = [];  tipoOld = 0;
xp = [x; zeros(nGr*576 - numel(x), 1)];
for g = 1:nGr
    savebuf(1:768)    = savebuf(577:1344);
    savebuf(769:1344) = xp((g-1)*576 + (1:576));
    [cw, info, stC] = mt417_impredictibilidad(savebuf, stC, 'dist10');
    T = mt417_tonalidad(info.energia, cw, P);
    [U, stU] = mt417_umbral(T, P, stU);
    [R.pe(g), R.peD10(g)] = mt417_pe(T.eb, U.thr, P);
    [R.tipo(g), tipoOld] = mt417_conmutacion(R.pe(g), tipoOld, umbralPE);
    R.eb(:,g) = T.eb;  R.thr(:,g) = U.thr;  R.tbb(:,g) = T.tbb;
    R.energia(:,g) = info.energia(:);
end
end

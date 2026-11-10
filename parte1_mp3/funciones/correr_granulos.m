function c = correr_granulos(x, variante, nGr)
% CORRER_GRANULOS  Pasa la senal x por mt417_impredictibilidad granulo a granulo
% (buffer de 1344 muestras, 576 nuevas por granulo) y devuelve cw del ultimo.
% Autor: Daniel Ramos
savebuf = zeros(1344,1);
st = [];
for g = 1:nGr
    savebuf(1:768)    = savebuf(577:1344);
    savebuf(769:1344) = x((g-1)*576 + (1:576));
    [c, ~, st] = mt417_impredictibilidad(savebuf, st, variante);
end
end

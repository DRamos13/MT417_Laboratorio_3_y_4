function [xmin, en] = mt417_calc_xmin(xr, ratio_l, ratio_s, tipo, B)
%MT417_CALC_XMIN Distorsion admisible por banda de factores de escala
%   (dist10 loop.c, calc_xmin):  xmin(sfb) = ratio(sfb) * en(sfb) / bw(sfb)
%   con en = suma de xr^2 en la banda y bw = numero de lineas de la banda.
%   [xmin, en] = mt417_calc_xmin(xr, ratio_l, ratio_s, tipo, B)
%     xr      : 576 x 1 coeficientes MDCT del granulo (mt417_hybrid_mdct)
%     ratio_l : 21 x 1, ratio_s : 12 x 3 (mt417_psymodel2: psy.ratio_l, psy.ratio_s)
%     tipo    : tipo de bloque del granulo (0..3); 2 = corto
%     B       : mt417_cargar_sfb
%     xmin    : 21 x 1 (bloque largo) o 12 x 3 (corto: banda x ventana)
%   La distorsion de cuantificacion de cada banda debe quedar por debajo de
%   xmin (Problema 4, lazo externo). Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
xr = xr(:);
if tipo ~= 2
    n = numel(B.largo) - 2;                       % 21 bandas
    xmin = zeros(n,1); en = zeros(n,1);
    for sfb = 1:n
        idx = B.largo(sfb)+1 : B.largo(sfb+1);
        en(sfb) = sum(xr(idx).^2);
        xmin(sfb) = ratio_l(sfb) * en(sfb) / numel(idx);
    end
else
    n = numel(B.corto) - 2;                       % 12 bandas
    xs = reshape(xr, 3, 192);                     % xs(w+1, l+1) = xr(3*l + w + 1)
    xmin = zeros(n,3); en = zeros(n,3);
    for sfb = 1:n
        idx = B.corto(sfb)+1 : B.corto(sfb+1);
        for w = 1:3
            en(sfb,w) = sum(xs(w, idx).^2);
            xmin(sfb,w) = ratio_s(sfb,w) * en(sfb,w) / numel(idx);
        end
    end
end
end

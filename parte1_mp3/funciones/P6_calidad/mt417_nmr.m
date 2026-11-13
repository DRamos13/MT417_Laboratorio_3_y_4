function R = mt417_nmr(XRe, xmin, tipos, B)
% MT417_NMR  Relacion ruido/mascara por banda de factores de escala (Problema 6(b), 6(e)).
% Autor: Daniel Ramos
%   R = mt417_nmr(XRe, xmin, tipos, B)
%   XRe  : 576 x G, MDCT del ERROR de codificacion (mt417_analizar_xr con los tipos del original)
%   xmin : 1 x G cell, ruido permitido por linea en cada banda (mt417_codificar_cadena: ratio*en/bw)
%   Como calc_noise de dist10: ruido de la banda = suma(e^2)/bw; NMR_b = ruido_b / xmin_b.
%   R.nmr_g   (1 x G) NMR del granulo = 10 log10(media de NMR_b en las bandas con xmin > 0)
%   R.media   NMR media = promedio de nmr_g en los granulos con mascara (dB)
%   R.pctSobre porcentaje de bandas con NMR_b > 0 dB (ruido audible segun el modelo)
G = size(XRe, 2);  R.nmr_g = NaN(1, G);  nSobre = 0;  nTot = 0;
for g = 1:G
    e = XRe(:, g);  xm = xmin{g};
    if tipos(g) ~= 2
        n = numel(B.largo) - 2;  r = NaN(n, 1);
        for b = 1:n
            idx = B.largo(b)+1 : B.largo(b+1);
            if xm(b) > 0, r(b) = (sum(e(idx).^2)/numel(idx)) / xm(b); end
        end
    else
        es = reshape(e, 3, 192);  n = numel(B.corto) - 2;  r = NaN(n, 3);
        for b = 1:n
            idx = B.corto(b)+1 : B.corto(b+1);
            for w = 1:3
                if xm(b, w) > 0, r(b, w) = (sum(es(w, idx).^2)/numel(idx)) / xm(b, w); end
            end
        end
    end
    r = r(~isnan(r));
    if ~isempty(r)
        R.nmr_g(g) = 10*log10(mean(r));  nSobre = nSobre + sum(r > 1);  nTot = nTot + numel(r);
    end
end
R.media = mean(R.nmr_g(~isnan(R.nmr_g)));
R.pctSobre = 100 * nSobre / max(nTot, 1);
end

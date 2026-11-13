function [pe, peD10] = mt417_pe(eb, thr, P)
% MT417_PE  Entropia perceptual de un granulo (ecuacion (5) del enunciado).
% Autor: Daniel Ramos
%   [pe, peD10] = mt417_pe(eb, thr, P)
%   pe   = -sum_b numlines[b] * min(0, ln((thr[b]+1)/(eb[b]+1)))
%          con numlines de la tabla LARGA (lo que dice la ecuacion (5)).
%   peD10: igual, pero con el arreglo numlines como lo deja dist10, que lo
%          sobrescribe con el de la tabla corta en las particiones 1..39.
nl  = P.largo.numlines(:);
nlD = nl;  nlD(1:numel(P.corto.numlines)) = P.corto.numlines(:);
t = min(0, log((thr(:) + 1) ./ (eb(:) + 1)));
pe    = -sum(nl  .* t);
peD10 = -sum(nlD .* t);
end

function paso0 = mt417_quantanf(xr)
%MT417_QUANTANF Paso de cuantificacion inicial del lazo (quantanf_init de dist10, loop.c).
%   paso0 = mt417_quantanf(xr)    xr: 576 x 1 (escala +-1 del codificador)
%   Usa la planitud espectral (spectral flatness) del granulo:
%       sfm  = exp( sum(log xr^2) / 576 ) / ( sum(xr^2) / 576 )     (solo xr ~= 0 en las sumas)
%       tp   = nint( 8 ln(sfm) ), acotado por abajo en -100
%       paso0 = tp - 70                                               (SS 19-12-96 en dist10)
%   Un espectro plano (ruido) da sfm cercano a 1 -> tp ~ 0; uno con picos (tono) da sfm << 1 -> tp
%   negativo: pasos iniciales mas finos. Si xr es todo cero, tp = 0 y paso0 = -70.
%   OJO: el log del producto usa solo las lineas distintas de cero pero se divide entre 576, como
%   en dist10. Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
xr = xr(:);
assert(numel(xr) == 576, 'mt417_quantanf: xr debe tener 576 lineas');
tpd = xr(xr ~= 0).^2;
tp = 0;
if sum(tpd) ~= 0
    sfm = exp(sum(log(tpd)) / 576) / (sum(tpd) / 576);
    tp = round(8 * log(sfm));                    % nint de C: mitades hacia afuera, igual que round
    if tp < -100, tp = -100; end
end
paso0 = tp - 70;
end

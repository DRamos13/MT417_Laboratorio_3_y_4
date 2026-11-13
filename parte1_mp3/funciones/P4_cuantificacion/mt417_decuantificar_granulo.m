function [xr_hat, X_hat] = mt417_decuantificar_granulo(Q)
%MT417_DECUANTIFICAR_GRANULO Ecuacion (10) del decodificador: de la salida de mt417_cuantificar_granulo a xr.
%   [xr_hat, X_hat] = mt417_decuantificar_granulo(Q)
%     xr_hat  576 x 1, mismo orden y escala que el xr de entrada (18*sb + k; corto 3*m + l)
%     X_hat   18 x 32 (= reshape(xr_hat, 18, 32)), para pasarlo a tu decodificador:
%             mt417_antialias(X_hat, tipo, true) -> mt417_imdct_hibrida -> mt417_polyphase_synthesis
%   Largo: xr = sgn(is) |is|^(4/3) 2^((global_gain-210)/4) 2^(-sfm (scalefac_l + preflag pretab))
%   Corto: xr = sgn(is) |is|^(4/3) 2^((global_gain-210-8 sbg(w))/4) 2^(-sfm scalefac_s(sfb, w))
%   con sfm = 0.5 (scalefac_scale = 0) o 1.
% Autor: Daniel Ramos. Compatible con MATLAB R2021a y Octave.
[~, B] = mt417_p4_tablas();
xr_hat = mt417_dequantize(Q.is, Q.global_gain, Q.scalefac_l, Q.scalefac_s, Q.preflag, ...
    Q.scalefac_scale, Q.tipo, B, Q.subblock_gain);
xr_hat = xr_hat(:);
X_hat = reshape(xr_hat, 18, 32);
end

function xr = mt417_dequantize(is, global_gain, scalefac_l, scalefac_s, preflag, scalefac_scale, block_type, B, subblock_gain)
%MT417_DEQUANTIZE Recuantificacion del decodificador, ecuacion (10) del enunciado.
%   xr = mt417_dequantize(is, global_gain, scalefac_l, scalefac_s, preflag, scalefac_scale, ...
%                         block_type, B, subblock_gain)
%   Largo:  xr = sgn(is) |is|^(4/3) 2^((global_gain-210)/4) 2^(-sfm (scalefac_l + preflag pretab))
%   Corto:  xr = sgn(is) |is|^(4/3) 2^((global_gain-210-8 sbg(w))/4) 2^(-sfm scalefac_s(sfb,w))
%   is: 576 x 1 con signo, orden de dist10 (corto: 3*k + w). sfm = 0.5 (scalefac_scale = 0) o 1.
%   Las lineas de la ultima banda no llevan factor de escala. Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
if nargin < 9 || isempty(subblock_gain), subblock_gain = [0 0 0]; end
sfm = 0.5 * (1 + scalefac_scale);
is = is(:);
xr = sign(is) .* abs(is).^(4/3);
if block_type ~= 2
    xr = xr * 2^((global_gain - 210) / 4);
    pt = mt417_pretab();
    for sfb = 0:20
        idx = B.largo(sfb+1)+1 : B.largo(sfb+2);
        xr(idx) = xr(idx) * 2^(-sfm * (scalefac_l(sfb+1) + preflag * pt(sfb+1)));
    end
else
    for sfb = 0:11
        k = B.corto(sfb+1) : B.corto(sfb+2) - 1;
        for w = 0:2
            idx = 3*k + w + 1;
            xr(idx) = xr(idx) * 2^((global_gain - 210 - 8*subblock_gain(w+1)) / 4) * 2^(-sfm * scalefac_s(sfb+1, w+1));
        end
    end
    k = B.corto(13) : B.corto(14) - 1;                  % banda 12: sin factor de escala
    for w = 0:2
        idx = 3*k + w + 1;
        xr(idx) = xr(idx) * 2^((global_gain - 210 - 8*subblock_gain(w+1)) / 4);
    end
end
end

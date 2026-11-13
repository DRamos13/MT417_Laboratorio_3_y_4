function xa = mt417_aplicar_escalas(xr, scalefac_l, scalefac_s, preflag, scalefac_scale, block_type, B)
%MT417_APLICAR_ESCALAS Amplifica xr por banda con los factores de escala (lo que hace el lazo externo).
%   xa = mt417_aplicar_escalas(xr, scalefac_l, scalefac_s, preflag, scalefac_scale, block_type, B)
%
%   Bloque largo, banda sfb = 0..20 (base 0):
%       xa(linea) = xr(linea) * 2^( sfm * (scalefac_l(sfb) + preflag*pretab(sfb)) )
%   Bloque corto, banda sfb = 0..11 y ventana w = 0..2:
%       xa(3*k+w) = xr(3*k+w) * 2^( sfm * scalefac_s(sfb, w) )
%   con sfm = 0.5 si scalefac_scale = 0 y sfm = 1 si scalefac_scale = 1 (ifqstep = 2^sfm,
%   2^0.5 = sqrt(2) en dist10). La ultima banda (sfb 21 en largo, 12 en corto) no tiene factor
%   de escala y no se amplifica. xr y xa: 576 x 1, orden de dist10.
%   scalefac_l: 21 x 1; scalefac_s: 12 x 3; B: salida de mt417_cargar_sfb.
%   Es la inversa, en el codificador, de la ecuacion (10) del decodificador:
%       xr = sgn(is) |is|^(4/3) 2^((global_gain-210)/4) 2^(-sfm (scalefac + preflag pretab)).
%   Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
sfm = 0.5 * (1 + scalefac_scale);
xa = xr(:);
if block_type ~= 2
    pt = mt417_pretab();
    for sfb = 0:20
        idx = B.largo(sfb+1)+1 : B.largo(sfb+2);
        xa(idx) = xa(idx) * 2^(sfm * (scalefac_l(sfb+1) + preflag * pt(sfb+1)));
    end
else
    for sfb = 0:11
        k = B.corto(sfb+1) : B.corto(sfb+2) - 1;          % lineas por ventana (base 0)
        for w = 0:2
            idx = 3*k + w + 1;
            xa(idx) = xa(idx) * 2^(sfm * scalefac_s(sfb+1, w+1));
        end
    end
end
end

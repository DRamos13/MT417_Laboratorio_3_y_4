function W = p7_ponderacion(f, tipo)
%P7_PONDERACION Ganancia en dB de las curvas de ponderacion A, C o Z (IEC 61672).
%   W = p7_ponderacion(f, 'A')   f en Hz (vector o escalar); devuelve W en dB,
%   normalizada a 0 dB en 1 kHz. 'Z' devuelve ceros (sin ponderar).
%   A(f) = 20 log10(RA(f)) + 2.00,  C(f) = 20 log10(RC(f)) + 0.06
%   Compatible con MATLAB R2021a.
f2 = f.^2;
switch upper(tipo)
    case 'A'
        RA = (12194^2 * f2.^2) ./ ((f2 + 20.6^2) .* sqrt((f2 + 107.7^2) .* (f2 + 737.9^2)) .* (f2 + 12194^2));
        W = 20*log10(RA) + 2.00;
    case 'C'
        RC = (12194^2 * f2) ./ ((f2 + 20.6^2) .* (f2 + 12194^2));
        W = 20*log10(RC) + 0.06;
    case 'Z'
        W = zeros(size(f));
    otherwise
        error('p7_ponderacion: tipo "%s" no reconocido (usar A, C o Z)', tipo);
end
end

function [h, g, og] = mt417_filtros_wavelet(tipo)
%MT417_FILTROS_WAVELET Filtros de analisis equivalentes al lifting de mt417_dwt (Problema 13).
%   [h, g, og] = mt417_filtros_wavelet('haar' | 'db2')
%   a[n] = sum_m h(m+1) x[2n+m],   d[n] = sum_m g(m+1) x[2n+og+m]   (indices modulo N)
%   h: paso-bajo (funcion de escala), g: paso-alto (wavelet), og: desplazamiento del paso-alto.
%   Condiciones de reconstruccion perfecta de un banco ortogonal de dos canales:
%     sum h^2 = 1,  sum h = sqrt(2),  sum h(m) h(m+2k) = 0 (k ~= 0),  g = filtro espejo en cuadratura de h.
switch lower(tipo)
    case 'haar'
        h = [1 1] / sqrt(2); g = [-1 1] / sqrt(2); og = 0;
    case 'db2'
        r3 = sqrt(3);
        h = [1 + r3, 3 + r3, 3 - r3, 1 - r3] / (4*sqrt(2));
        g = [-h(4), h(3), -h(2), h(1)]; og = -2;
    otherwise
        error('tipo: ''haar'' o ''db2''');
end
end

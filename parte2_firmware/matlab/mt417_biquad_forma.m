function [y, wmax] = mt417_biquad_forma(b, a, x, forma, prec)
%MT417_BIQUAD_FORMA Filtra x con un biquad en la forma de realizacion indicada y la precision dada.
%   forma: 'DF1' | 'DF2' | 'TDF1' | 'TDF2';  prec: 'single' | 'double'
%   Toda la aritmetica (coeficientes, estados, sumas) se hace en la precision pedida.
%   wmax: maximo valor absoluto alcanzado por las variables de estado (nodos internos).
%   'DF2' es la forma que usa dsps_biquad_f32 de esp-dsp:  d = x - a1 w1 - a2 w2;  y = b0 d + b1 w1 + b2 w2.
cv = str2func(prec);
b = cv(b); a = cv(a); x = cv(x(:));
b0 = b(1); b1 = b(2); b2 = b(3); a1 = a(2); a2 = a(3);
y = zeros(size(x), prec);
s1 = cv(0); s2 = cv(0); s3 = cv(0); s4 = cv(0);
wmax = cv(0);
switch upper(forma)
    case 'DF1'       % s1 = x[n-1], s2 = x[n-2], s3 = y[n-1], s4 = y[n-2]
        for n = 1:numel(x)
            yn = b0*x(n) + b1*s1 + b2*s2 - a1*s3 - a2*s4;
            s2 = s1; s1 = x(n); s4 = s3; s3 = yn; y(n) = yn;
        end
        wmax = max(abs(y));
    case 'DF2'       % s1 = w[n-1], s2 = w[n-2]
        for n = 1:numel(x)
            d = x(n) - a1*s1 - a2*s2;
            y(n) = b0*d + b1*s1 + b2*s2;
            s2 = s1; s1 = d;
            if abs(d) > wmax, wmax = abs(d); end
        end
    case 'TDF1'      % transpuesta de la DF1: primero los polos, luego los ceros; 4 estados
        for n = 1:numel(x)
            v = x(n) + s1;
            s1 = -a1*v + s2;  s2 = -a2*v;
            y(n) = b0*v + s3;
            s3 = b1*v + s4;   s4 = b2*v;
            if abs(v) > wmax, wmax = abs(v); end
        end
    case 'TDF2'      % s1, s2: estados de la transpuesta
        for n = 1:numel(x)
            yn = b0*x(n) + s1;
            s1 = b1*x(n) - a1*yn + s2;
            s2 = b2*x(n) - a2*yn;
            y(n) = yn;
            m = max(abs(s1), abs(s2)); if m > wmax, wmax = m; end
        end
    otherwise
        error('forma desconocida');
end
y = double(y); wmax = double(wmax);
end

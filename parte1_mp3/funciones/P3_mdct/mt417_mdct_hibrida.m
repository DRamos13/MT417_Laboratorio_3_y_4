function [xr, st] = mt417_mdct_hibrida(S, tipo, st, mixto)
% MT417_MDCT_HIBRIDA  MDCT de 32 subbandas de un granulo (analisis, sin mariposas).
% Autor: Daniel Ramos
%   [xr, st] = mt417_mdct_hibrida(S, tipo, st, mixto)
%   S    : 18 x 32, salida del banco polifasico del granulo actual
%   tipo : 0 normal, 1 inicio, 2 corta, 3 parada (ventana de este bloque de 36 muestras)
%   st   : st.prev (18 x 32) = granulo anterior ya con la inversion de signo; [] al inicio
%   mixto: true -> las subbandas 0 y 1 usan ventana normal y el resto corta (opcional)
%   xr   : 18 x 32; xr(k+1, sb+1) = linea k de la subbanda sb (xr[18 sb + k] de la norma).
%          En bloque corto: indice 3 m + l (linea m = 0..5, ventana l = 0..2).
% Como dist10 (mdct.c): (1) se invierte el signo de las muestras impares (n impar) de las
% subbandas impares; (2) bloque de 36 = [granulo anterior; actual]; (3) la MDCT ya incluye
% el factor 2/N (cos/(N/4) en dist10): X = (2/N) K (w .* z).
if nargin < 4 || isempty(mixto), mixto = false; end
persistent sgn Kl Ks W
if isempty(Kl)
    sgn = ones(18,32);  sgn(2:2:18, 2:2:32) = -1;
    Kl = (2/18) * mt417_mdct_matriz(18);        % 18 x 36
    Ks = (2/6)  * mt417_mdct_matriz(6);         %  6 x 12
    W  = mt417_ventanas_mdct();
end
if nargin < 3 || isempty(st), st.prev = zeros(18,32); end
S = S .* sgn;
bloque = [st.prev; S];                          % 36 x 32
xr = zeros(18,32);
for sb = 1:32
    t = tipo;
    if mixto && sb <= 2, t = 0; end
    if t == 2
        for l = 0:2
            seg = bloque(6*l + 6 + (1:12), sb);
            xr(3*(0:5)' + l + 1, sb) = Ks * (W.t2 .* seg);
        end
    else
        xr(:,sb) = Kl * (W.largas(:,t+1) .* bloque(:,sb));
    end
end
st.prev = S;
end

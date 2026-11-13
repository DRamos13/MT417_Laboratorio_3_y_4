function xr = mt417_antialias(xr, tipo, inversa, mixto)
% MT417_ANTIALIAS  Mariposas de reduccion de alias (ec. 9) o su transpuesta (decodificador).
% Autor: Daniel Ramos
%   xr = mt417_antialias(xr, tipo, inversa, mixto)
%   xr     : 18 x 32 (fila k+1, columna sb+1)
%   tipo   : tipo de bloque del granulo; con tipo 2 no se aplican (salvo mixto)
%   inversa: false = codificador (rotacion R); true = decodificador (R' = R^-1)
%   mixto  : true -> en bloque corto solo la frontera entre las subbandas 0 y 1
% Para la frontera s (s = 1..31, entre la subbanda s-1 y la s) e i = 0..7:
%   u = xr[s-1][17-i],  d = xr[s][i]
%   codif.: u' =  cs u + ca d ,  d' = cs d - ca u      (R = [cs ca; -ca cs])
%   decod.: u' =  cs u - ca d ,  d' = cs d + ca u      (R')
if nargin < 3 || isempty(inversa), inversa = false; end
if nargin < 4 || isempty(mixto), mixto = false; end
persistent cs ca
if isempty(cs)
    c  = [-0.6 -0.535 -0.33 -0.185 -0.095 -0.041 -0.0142 -0.0037];   % tabla B.9
    cs = 1 ./ sqrt(1 + c.^2);
    ca = c  ./ sqrt(1 + c.^2);
end
if tipo == 2 && ~mixto, return; end
fronteras = 1:31;
if tipo == 2 && mixto, fronteras = 1; end
for s = fronteras
    for i = 0:7
        u = xr(18-i, s);                 % subbanda s-1, linea 17-i
        d = xr(i+1,  s+1);               % subbanda s,   linea i
        if ~inversa
            xr(18-i, s) = cs(i+1)*u + ca(i+1)*d;
            xr(i+1,  s+1) = cs(i+1)*d - ca(i+1)*u;
        else
            xr(18-i, s) = cs(i+1)*u - ca(i+1)*d;
            xr(i+1,  s+1) = cs(i+1)*d + ca(i+1)*u;
        end
    end
end
end

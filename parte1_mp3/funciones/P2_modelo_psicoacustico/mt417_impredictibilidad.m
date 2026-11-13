function [cw, info, st] = mt417_impredictibilidad(savebuf, st, variante)
% MT417_IMPREDICTIBILIDAD  Medida de impredictibilidad c (ecuacion (4)) por gran.
% Autor: Daniel Ramos
%   [cw, info, st] = mt417_impredictibilidad(savebuf, st, variante)
%   savebuf  : 1344 muestras en escala de enteros de 16 bits (+-32768)
%   st       : estado con r y fase de los dos granulos previos (lineas 0-5);
%              [] en el primer granulo
%   variante : 'dist10' (por defecto) o 'temporal' (ver nota abajo)
%   cw       : 513 x 1, impredictibilidad de las lineas 0..512 de la FFT de 1024
%   info     : energia y fase de la FFT larga (513 x 1) para pasos posteriores;
%              energia_s y fase_s de las 3 FFT cortas (129 x 3), para mt417_umbral_corto
%
% Esquema de Layer III (software de referencia ISO dist10, l3psy.c):
%   lineas   0..5   : FFT larga de 1024; prediccion con los 2 granulos previos
%   lineas   6..205 : FFT cortas de 256 (3 bloques, salto de 128); un valor por
%                     cada 4 lineas largas, k = (j+2)/4
%   lineas 206..512 : c = 0.4
% Variante 'dist10': predice el bloque corto 1 con los bloques 0 y 2 (como el codigo).
% Variante 'temporal': predice el bloque 2 con los bloques 1 y 0 (orden temporal).
if nargin < 3 || isempty(variante), variante = 'dist10'; end
if nargin < 2 || isempty(st)
    st.r1 = zeros(6,1); st.p1 = zeros(6,1);   % granulo t-1
    st.r2 = zeros(6,1); st.p2 = zeros(6,1);   % granulo t-2
end
assert(numel(savebuf) == 1344, 'savebuf debe tener 1344 muestras.');
savebuf = double(savebuf(:));

% Ventanas de Hann con desfase de media muestra (como dist10)
wL = 0.5*(1 - cos(2*pi*((0:1023)' - 0.5)/1024));
wS = 0.5*(1 - cos(2*pi*((0:255)'  - 0.5)/256));

% FFT larga (lineas 0..512)
[E, P] = fft_ep(wL .* savebuf(1:1024), 1024);
cw = zeros(513,1);

% Lineas 0..5: prediccion con los dos granulos previos
rn = sqrt(E(1:6));  pn = P(1:6);
rp = 2*st.r1 - st.r2;  pp = 2*st.p1 - st.p2;
cw(1:6) = cfun(rn, pn, rp, pp);
st.r2 = st.r1;  st.p2 = st.p1;
st.r1 = rn;     st.p1 = pn;

% FFT cortas: tres bloques que empiezan en 256, 384 y 512 (base 0)
Es = zeros(129,3);  Ps = zeros(129,3);
for s = 0:2
    ini = 128*(2+s);
    [Es(:,s+1), Ps(:,s+1)] = fft_ep(wS .* savebuf(ini+1:ini+256), 256);
end

% Lineas 6..205: un valor por cada 4 lineas
for j = 6:4:202
    k = (j+2)/4 + 1;                         % indice base 1
    if strcmp(variante,'dist10')
        rp = 2*sqrt(Es(k,1)) - sqrt(Es(k,3));  pp = 2*Ps(k,1) - Ps(k,3);
        rn = sqrt(Es(k,2));                     pn = Ps(k,2);
    else
        rp = 2*sqrt(Es(k,2)) - sqrt(Es(k,1));  pp = 2*Ps(k,2) - Ps(k,1);
        rn = sqrt(Es(k,3));                     pn = Ps(k,3);
    end
    cw(j+1:j+4) = cfun(rn, pn, rp, pp);
end

% Lineas 206..512
cw(207:513) = 0.4;
info.energia = E;  info.fase = P;
info.energia_s = Es;  info.fase_s = Ps;   % FFT cortas (129 x 3): umbral de bloque corto (3(f), P5)
end

function c = cfun(r, p, rp, pp)
% Ecuacion (4): c = |X - Xhat| / (r + |rhat|), 0 si el denominador es 0
t1 = r.*cos(p) - rp.*cos(pp);
t2 = r.*sin(p) - rp.*sin(pp);
t3 = r + abs(rp);
c = zeros(size(r));
nz = t3 ~= 0;
c(nz) = sqrt(t1(nz).^2 + t2(nz).^2) ./ t3(nz);
end

function [E, P] = fft_ep(x, N)
% Energia |X|^2 sin normalizar y fase de las lineas 0..N/2 (como fft() de dist10:
% piso de 0.0005 y fase 0 en las lineas 0..N/2-1)
X = fft(x, N);  X = X(1:N/2+1);
E = abs(X).^2;  P = atan2(imag(X), real(X));
piso = E(1:N/2) <= 0.0005;
E(find(piso)) = 0.0005;  P(find(piso)) = 0;
end

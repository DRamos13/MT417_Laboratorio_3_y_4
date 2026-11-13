function W = mt417_ventanas_mdct()
% MT417_VENTANAS_MDCT  Las cuatro ventanas de Layer III (ISO/IEC 11172-3; dist10 mdct.c).
% Autor: Daniel Ramos
%   W.t0 : normal (larga, 36 muestras)   sin(pi/36 (i+1/2))
%   W.t1 : inicio (36)  i=0..17 seno largo; 18..23 = 1; 24..29 sin(pi/12 (i-18+1/2)); 30..35 = 0
%   W.t3 : parada (36)  i=0..5 = 0; 6..11 sin(pi/12 (i-6+1/2)); 12..17 = 1; 18..35 seno largo
%   W.t2 : corta (12 muestras)  sin(pi/12 (i+1/2));  se aplica 3 veces por bloque
%   W.largas : matriz 36 x 4, columna (tipo+1) = ventana del tipo 0,1,3 (la col. 3 es ceros)
i = (0:35)';
W.t0 = sin(pi/36*(i+0.5));
W.t1 = [sin(pi/36*((0:17)'+0.5)); ones(6,1); sin(pi/12*((24:29)'+0.5-18)); zeros(6,1)];
W.t3 = [zeros(6,1); sin(pi/12*((6:11)'+0.5-6)); ones(6,1); sin(pi/36*((18:35)'+0.5))];
W.t2 = sin(pi/12*((0:11)'+0.5));
W.largas = [W.t0 W.t1 zeros(36,1) W.t3];
end

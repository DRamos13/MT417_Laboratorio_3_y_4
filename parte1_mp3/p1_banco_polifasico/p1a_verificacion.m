%% MT417 - Problema 1(a): equivalencia polifasica = filtrado directo + diezmado
% Autor: Daniel Ramos
% Compara dos formas de calcular las 32 subbandas:
%   (A) Directa:   S[m] = sum_i h_m[i] x[n-i],  h_m[i] = h[i] cos((2m+1)(i-16)pi/64),
%                  h[i] = (-1)^floor(i/64) C[i]   (filtrar y diezmar por 32)
%   (B) Polifasica de la norma, ecuacion (1): Z=C.*X, Y[k]=sum_j Z[k+64j], S=M*Y
% C aqui es una ventana de PRUEBA (aleatoria): la identidad no depende de C.
clc; clear; close all;

rutaScript = fileparts(mfilename('fullpath'));
if isempty(rutaScript), rutaScript = pwd; end
raiz = rutaScript;                      % sube hasta la carpeta que contiene datos/
while ~exist(fullfile(raiz,'datos'),'dir') && ~strcmp(raiz, fileparts(raiz))
    raiz = fileparts(raiz);
end
addpath(genpath(fullfile(raiz,'parte1_mp3','funciones')));   % incluye las subcarpetas por problema
rutaDatos = fullfile(raiz,'datos');
rutaAudio = fullfile(rutaDatos,'audio');
rutaRef   = fullfile(rutaDatos,'referencias');
rutaRes   = fullfile(rutaDatos,'resultados','P1_banco_polifasico');
if ~exist(rutaRes,'dir'), mkdir(rutaRes); end


rng(417);
C = randn(512,1);                 % ventana de prueba, C[0..511]
nBloques = 40;
x = randn(512 + 32*nBloques, 1);  % senal de prueba
i = (0:511)';                     % indice i = 0..511
m = 0:31;                         % subbandas

%% (A) Forma directa: h[i] y h_m[i]
h  = ((-1).^floor(i/64)) .* C;
hm = h .* cos((2*m+1).*(i-16)*pi/64);          % 512 x 32

%% (B) Forma polifasica y comparacion bloque a bloque
k = (0:63)';
M = cos((2*m+1)' .* (k'-16) * pi/64);          % 32 x 64
S_dir = zeros(nBloques,32);
S_pol = zeros(nBloques,32);
for b = 1:nBloques
    n = 512 + 32*(b-1);                        % instante (indice MATLAB, base 1)
    X = x(n:-1:n-511);                         % X[i] = x[n-i]
    Z = C .* X;
    Y = sum(reshape(Z,64,8),2);                % Y[k] = sum_j Z[k+64j]
    S_pol(b,:) = (M*Y)';
    S_dir(b,:) = (hm' * X)';                   % sum_i h_m[i] x[n-i]
end
errorMax = max(abs(S_dir(:) - S_pol(:)));
errorRel = errorMax / max(abs(S_pol(:)));
fprintf('Error maximo |directa - polifasica| = %.2e (relativo %.2e)\n', errorMax, errorRel);
assert(errorRel < 1e-10, 'Las dos formas no coinciden.');

%% Multiplicaciones por muestra de entrada
multDirecto = 32*512/32;                       % 32 subbandas x 512 cada 32 muestras
multPoly    = (512 + 32*64)/32;                % enventanado + matriz M
reduccion   = 100*(1 - multPoly/multDirecto);
fprintf('Directa: %d mult/muestra | Polifasica: %d mult/muestra | reduccion: %.1f %%\n', ...
        multDirecto, multPoly, reduccion);

%% Figura y datos
figure('Name','P1(a) - Equivalencia');
semilogy(1:nBloques, max(abs(S_dir-S_pol),[],2) + eps, 'o-b'); grid on;
xlabel('Bloque de 32 muestras'); ylabel('Error maximo |directa - polifasica|');
title('P1(a): equivalencia de la forma polifasica con el filtrado directo');
if exist(rutaDatos,'dir')
    saveas(gcf, fullfile(rutaRes,'p1a_error_equivalencia.png'));
    save(fullfile(rutaRes,'p1a_resultados.mat'), ...
         'errorMax','errorRel','multDirecto','multPoly','reduccion');
end
fprintf('\nP1(a) COMPLETADO\n');

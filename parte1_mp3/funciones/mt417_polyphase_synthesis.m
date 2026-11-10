function [pcm576, state] = mt417_polyphase_synthesis(S, D, state)
% MT417_POLYPHASE_SYNTHESIS Banco de sintesis de 32 subbandas (ISO/IEC 11172-3).
% Autor: Daniel Ramos
%   [pcm576, state] = mt417_polyphase_synthesis(S, D, state)
%   S:     18 x 32, filas = instantes de subbanda, columnas = subbandas
%          (mismo formato que entrega mt417_polyphase_analysis).
%   D:     512 coeficientes de la ventana de SINTESIS D[i] (datos/referencias/mpeg_D512.txt).
%   state.V: memoria de 1024 valores; pasar el estado al siguiente granulo.
%   pcm576: 576 muestras reconstruidas (columna).
%
% Algoritmo de la norma, para cada vector de 32 muestras de subbanda S[k]:
%   1) V[i] = V[i-64], i = 1023..64          (desplazamiento)
%   2) V[i] = sum_k N[i][k] S[k], i = 0..63,  N[i][k] = cos((16+i)(2k+1)pi/64)
%   3) U[64j+i] = V[128j+i],  U[64j+32+i] = V[128j+96+i],  j = 0..7, i = 0..31
%   4) W[i] = U[i] D[i], i = 0..511
%   5) salida[j] = sum_{i=0}^{15} W[j+32i], j = 0..31
% Compatible con MATLAB R2021a (solo funciones basicas).

if nargin < 3 || isempty(state)
    state.V = zeros(1024,1);
end
if ~isnumeric(S) || ~isequal(size(S),[18 32]) || any(~isfinite(S(:)))
    error('S debe ser una matriz real 18 x 32.');
end
if numel(D) ~= 512 || any(~isfinite(D(:)))
    error('D debe contener 512 coeficientes reales finitos.');
end
D = double(D(:));

persistent N idxU
if isempty(N)
    N = zeros(64,32);
    for i = 0:63
        for k = 0:31
            N(i+1,k+1) = cos((16+i)*(2*k+1)*pi/64);
        end
    end
    % Indices (base 1) de V que forman U, paso 3 de la norma
    idxU = zeros(512,1);
    for j = 0:7
        for i = 0:31
            idxU(64*j+i+1)    = 128*j+i+1;
            idxU(64*j+32+i+1) = 128*j+96+i+1;
        end
    end
end

pcm576 = zeros(576,1);
for t = 1:18
    state.V = [N*S(t,:).'; state.V(1:960)];        % pasos 1 y 2
    W = state.V(idxU) .* D;                         % pasos 3 y 4
    pcm576((t-1)*32 + (1:32)) = sum(reshape(W,32,16),2);   % paso 5
end
end

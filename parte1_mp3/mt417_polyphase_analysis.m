function [S, state] = mt417_polyphase_analysis(pcm576, C, state)
% MT417_POLYPHASE_ANALYSIS  Banco de analisis polifasico de 32 subbandas.
% Autor: Daniel Ramos
%   [S, state] = mt417_polyphase_analysis(pcm576, C, state)
%   pcm576 : 576 muestras mono (un granulo de Layer III)
%   C      : ventana de analisis C[0..511] de ISO/IEC 11172-3
%   state  : struct con state.fifo (512 muestras); [] en el primer granulo
%   S      : matriz 18 x 32 (filas = bloques de 32 muestras, columnas = subbandas)
% Implementa la ecuacion (1) del enunciado:
%   Z[i] = C[i] X[i];  Y[k] = sum_j Z[k+64j];  S[m] = sum_k M[m][k] Y[k]
% con X[0] = muestra mas reciente de la FIFO.

if nargin < 3 || isempty(state)
    state.fifo = zeros(512,1);
end
assert(numel(pcm576) == 576, 'pcm576 debe tener 576 muestras.');
assert(numel(C) == 512,      'C debe tener 512 coeficientes.');
pcm576 = double(pcm576(:));
C      = double(C(:));
fifo   = state.fifo(:);

% Matriz M[m][k] = cos((2m+1)(k-16)pi/64), m = 0..31, k = 0..63
persistent M
if isempty(M)
    m = (0:31)';
    k = 0:63;
    M = cos((2*m+1) .* (k-16) * pi/64);
end

S = zeros(18,32);
for b = 1:18
    nuevas = pcm576((b-1)*32 + (1:32));
    fifo = [flipud(nuevas); fifo(1:480)];   % entran 32 nuevas; la mas reciente en X[0]
    Z = C .* fifo;                          % enventanado
    Y = sum(reshape(Z,64,8), 2);            % sumas parciales
    S(b,:) = (M*Y).';                       % matrizado
end
state.fifo = fifo;
end

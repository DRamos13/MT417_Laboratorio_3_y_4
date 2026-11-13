%% MT417 - Problema 3(a): MDCT, IMDCT y cancelacion del alias temporal (TDAC)
% Autor: Daniel Ramos
% Prueba numerica (no sustituye la demostracion escrita) de que IMDCT + solapamiento
% y suma reconstruye z[n] si w cumple Princen-Bradley (ec. 7).
% Resultado clave que se verifica: (1/N) K'K = 1/2 [ I-J  0 ; 0  I+J ], con J la
% matriz de inversion de orden (J v)[n] = v[N-1-n]. Es decir, la IMDCT de un bloque
% devuelve, en cada mitad, la senal enventanada MAS/MENOS su version invertida
% en el tiempo (el alias temporal):
%   1a mitad (n = 0..N-1)  : y = a - J a    (alias impar)
%   2a mitad (n = N..2N-1) : y = b + J b    (alias par)
% con a, b las dos mitades de w .* z. El alias de la 2a mitad del bloque m y el de la
% 1a mitad del bloque m+1 coinciden en posicion, son de signo opuesto y se cancelan
% cuando w cumple (7).
clc; clear; close all;

rutaScript = fileparts(mfilename('fullpath'));
if isempty(rutaScript), rutaScript = pwd; end
raiz = rutaScript;                      % sube hasta la carpeta que contiene datos/
while ~exist(fullfile(raiz,'datos'),'dir') && ~strcmp(raiz, fileparts(raiz))
    raiz = fileparts(raiz);
end
addpath(genpath(fullfile(raiz,'parte1_mp3','funciones')));   % incluye las subcarpetas por problema
rutaDatos = fullfile(raiz,'datos');
rutaRes   = fullfile(rutaDatos,'resultados','P3_mdct');
if ~exist(rutaRes,'dir'), mkdir(rutaRes); end

fs = 44100;
Nvalores = [18 6];
fprintf('===== MT417 - PROBLEMA 3(a): MDCT Y TDAC =====\n');
fprintf('%3s | %10s %10s | %12s | %12s %9s | %12s %12s\n', 'N', 'err PB', 'err simetr', ...
    'err K''K/N', 'err recon', 'SNR (dB)', 'sin PB: w=1', 'sin simetria');
resumen = zeros(numel(Nvalores), 7);

for caso = 1:numel(Nvalores)
    N = Nvalores(caso);
    K = mt417_mdct_matriz(N);
    J = fliplr(eye(N));  I = eye(N);  Z = zeros(N);

    % Ventana seno y condiciones (7)
    n = (0:2*N-1)';
    w = sin(pi*(n + 0.5)/(2*N));
    errPB   = max(abs(w(1:N).^2 + w(N+1:2*N).^2 - 1));
    errSim  = max(abs(w - flipud(w)));
    assert(errPB < 1e-12 && errSim < 1e-12);

    % Estructura del alias: (1/N) K'K = 1/2 [I-J 0; 0 I+J]
    errAlias = norm((K.'*K)/N - 0.5*[I-J Z; Z I+J]);
    assert(errAlias < 1e-12, 'La IMDCT no tiene la estructura de alias esperada.');

    % Senal de prueba: dos tonos, ruido leve y un impulso
    L = 400*N;  t = (0:L-1)'/fs;
    rng(417);
    z = 0.5*sin(2*pi*1000*t) + 0.2*sin(2*pi*4700*t) + 0.01*randn(L,1);
    z(round(L/2)) = z(round(L/2)) + 0.25;

    xr = mt417_mdct_reconstruir(z, w, K, N);
    err = xr - z;
    errRec = max(abs(err));
    snr = 20*log10(norm(z)/norm(err));
    assert(errRec < 1e-10, 'No hay reconstruccion perfecta.');

    % Contraejemplos: sin PB (w = 1) y sin simetria (se altera la segunda mitad)
    e1 = max(abs(mt417_mdct_reconstruir(z, ones(2*N,1), K, N) - z));
    wa = w;  wa(N+1:end) = 0.8*wa(N+1:end);
    e2 = max(abs(mt417_mdct_reconstruir(z, wa, K, N) - z));
    assert(e1 > 0.1 && e2 > 0.01);

    fprintf('%3d | %10.1e %10.1e | %12.1e | %12.1e %9.1f | %12.3f %12.3f\n', N, errPB, errSim, ...
        errAlias, errRec, snr, e1, e2);
    resumen(caso,:) = [N errPB errSim errAlias errRec e1 e2];

    % Terminos de alias explicitos en dos bloques consecutivos (solo N = 18, para la figura)
    if N == 18
        zz = z(5*N + (1:3*N));                 % tres tramos de N muestras
        b1 = zz(1:2*N);  b2 = zz(N+1:3*N);
        y1 = (2/N) * K.' * (K*(w.*b1));        % IMDCT del bloque 1 (antes de la ventana de sintesis)
        y2 = (2/N) * K.' * (K*(w.*b2));
        % alias solo (lo que sobra respecto de la senal enventanada), ya con la ventana de sintesis
        alias1 = w(N+1:2*N) .* (J * (w(N+1:2*N) .* b1(N+1:2*N)));     % 2a mitad del bloque 1
        alias2 = -w(1:N)    .* (J * (w(1:N)     .* b2(1:N)));         % 1a mitad del bloque 2
        errAl = max(abs(alias1 + alias2));
        % la suma de las dos salidas enventanadas en el tramo comun es z
        zona = w(N+1:2*N).*y1(N+1:2*N) + w(1:N).*y2(1:N);
        errZona = max(abs(zona - zz(N+1:2*N)));
        assert(errAl < 1e-12 && errZona < 1e-12);
        figDatos = struct('w',w,'N',N,'alias1',alias1,'alias2',alias2,'err',err,'t',t);
    end
end

fprintf('\nAlias en el tramo comun de dos bloques (N = 18): max|alias_1 + alias_2| = %.1e\n', errAl);
fprintf('Suma en el tramo comun frente a z[n]: error maximo %.1e\n', errZona);

%% Figura (N = 18)
D = figDatos;
fig = figure('Name','P3(a) - TDAC','Position',[60 60 1000 800]);
subplot(3,1,1);
plot(0:35, D.w, 'b', 'LineWidth', 1.3); hold on;
plot(0:35, D.w.^2, 'r--', 'LineWidth', 1.1);
plot(0:17, D.w(1:18).^2 + D.w(19:36).^2, 'k:', 'LineWidth', 1.6);
grid on; xlabel('Indice de muestra n'); ylabel('Amplitud');
title('Ventana seno (N = 18): w[n], w^2[n] y w^2[n] + w^2[n+N]');
legend({'w[n]','w^2[n]','w^2[n] + w^2[n+N] = 1'}, 'Location','south');
subplot(3,1,2);
stem(0:17, D.alias1, 'b', 'filled'); hold on;
stem(0:17, D.alias2, 'r');
grid on; xlabel('Posicion n dentro del tramo comun'); ylabel('Alias');
title('Alias temporal: 2a mitad del bloque m (azul) y 1a mitad del bloque m+1 (rojo)');
legend({'bloque m','bloque m+1'}, 'Location','northeast');
subplot(3,1,3);
plot(D.t*1000, D.err, 'k');
grid on; xlabel('Tiempo (ms)'); ylabel('Error de reconstruccion');
title(sprintf('Error de reconstruccion, N = 18 (max = %.1e)', max(abs(D.err))));
saveas(fig, fullfile(rutaRes,'p3a_tdac.png'));
save(fullfile(rutaRes,'p3a_resultados.mat'), 'resumen','Nvalores');
fprintf('\nP3(a) COMPLETADO (falta tu demostracion escrita)\n');

%% MT417 - LABORATORIO 3-4 - PARTE II - PROBLEMA 7: captura desde el ESP32
% Recibe audio del INMP441 a traves del firmware p7_audio_basico (comando
% "captura") y lo guarda en datos/ para los incisos 7(c) y 7(d).
% Compatible con MATLAB R2021a o superior (usa serialport, R2019b+).
%
% ANTES DE EJECUTAR:
%   1) El ESP32 debe tener cargado el firmware p7_audio_basico.
%   2) CERRAR el monitor serie (idf.py monitor / Arduino): el puerto solo
%      puede estar abierto en un programa a la vez.
%   3) Poner abajo el puerto COM (Administrador de dispositivos -> Puertos)
%      o dejar puerto = "" para usar el primero disponible.
%
% SALIDAS (en datos/):
%   p7_captura_<etiqueta>.mat   x (bloque x nbloques, escala +-1 = 0 dBFS de 24 bits), info
%   p7_captura_<etiqueta>.wav   primer bloque, 24 bits (para escucharlo)
%   p7_captura_<etiqueta>.png   forma de onda y espectro promedio
%
% NOTA: cada bloque (16384 muestras = 0.37 s a 44.1 kHz) es continuo, pero
% entre bloques hay un hueco (el ESP32 envia un bloque mientras no guarda
% el siguiente). Para la PSD de Welch se promedia por bloques, lo cual es
% valido para senales estacionarias (ruido, tonos fijos).

clear; close all; clc;

%% Parametros
puerto   = "COM8";
baudios  = 921600;
segundos = 10;
fuente   = "hpf";
etiqueta = "silencio_10s";

%% Rutas
rutaScript = fileparts(mfilename('fullpath'));
if isempty(rutaScript), rutaScript = pwd; end
raiz = fileparts(fileparts(rutaScript));          % .../parte2_firmware/matlab -> raiz
rutaDatos = fullfile(raiz, 'datos');
if ~exist(rutaDatos, 'dir'), mkdir(rutaDatos); end

%% Puerto serie
if puerto == ""
    disponibles = serialportlist("available");
    if isempty(disponibles)
        error(['No hay puertos serie disponibles. Conectar el ESP32, revisar el cable ' ...
               '(debe ser de datos) y el driver CP210x/CH340, y cerrar el monitor serie.']);
    end
    puerto = disponibles(1);
    fprintf('Puertos disponibles: %s -> se usa %s\n', strjoin(disponibles, ', '), puerto);
end
s = serialport(puerto, baudios, "Timeout", 10);
configureTerminator(s, "LF");
limpiar = onCleanup(@() delete(s));               % cierra el puerto aunque haya error

% Abrir el puerto puede reiniciar el ESP32 (circuito de auto-reset de la placa):
% se espera el arranque y se comprueba que responda.
pause(2.5);
flush(s);
writeline(s, "estado");
respondio = false;
t0 = tic;
while toc(t0) < 5
    if s.NumBytesAvailable > 0
        linea = strtrim(readline(s));
        if contains(linea, "fs =")
            fprintf('ESP32: %s\n', linea);
            respondio = true;
            break;
        end
    else
        pause(0.05);
    end
end
if ~respondio
    error('El ESP32 no respondio al comando "estado" en %s a %d baudios.', puerto, baudios);
end

%% Captura
flush(s);
writeline(s, sprintf("captura %g %s", segundos, fuente));
[x, info] = p7_recibir_captura(@() readline(s), @(n) read(s, n, "uint8"));
clear limpiar                                      % cierra el puerto
fs = info.fs;
fprintf('Recibidos %d bloques de %d muestras (fs = %d Hz, fuente = %s, ranura = %d)\n', ...
    info.nbloques, info.bloque, fs, info.fuente, info.ranura);

%% Niveles (en dBFS de 24 bits; 0 dBFS = amplitud 1)
media = mean(x(:));
rmsv  = sqrt(mean((x(:) - media).^2));
pico  = max(abs(x(:)));
db = @(v) 20*log10(max(v, 1e-12));
fprintf('Continua: %.2f dBFS | RMS (sin continua): %.2f dBFS | pico: %.2f dBFS\n', ...
    db(abs(media)), db(rmsv), db(pico));
assert(pico > 0, 'Todas las muestras son 0: revisar el microfono (comando diag del firmware)');

%% Espectro promedio (Hann de 4096, solape del 50 por ciento, sin cruzar bloques)
N = 4096; w = 0.5 - 0.5*cos(2*pi*(0:N-1)'/N); paso = N/2;
P = zeros(N/2+1, 1); nseg = 0;
for k = 1:info.nbloques
    xb = x(:, k) - mean(x(:, k));
    for i0 = 1:paso:(info.bloque - N + 1)
        X = fft(w .* xb(i0:i0+N-1));
        P = P + abs(X(1:N/2+1)).^2;
        nseg = nseg + 1;
    end
end
P = P / nseg;
P(2:end-1) = 2*P(2:end-1);
P = P / sum(w.^2) / fs;                        % densidad (unidades^2/Hz)
f = (0:N/2)'*fs/N;
[~, iMax] = max(P(2:end)); fMax = f(iMax+1);
fprintf('Frecuencia dominante: %.1f Hz (resolucion %.1f Hz, %d segmentos)\n', fMax, fs/N, nseg);

%% Figura
fig = figure('Name', 'MT417 - P7 captura', 'Position', [80 80 1000 650]);
subplot(2,1,1);
nVer = min(info.bloque, round(0.05*fs));
t = (0:nVer-1)'/fs*1000;
plot(t, x(1:nVer, 1), 'b'); grid on;
xlabel('Tiempo (ms)'); ylabel('Amplitud (escala completa = 1)');
title(sprintf('Captura %s (%s): primeros %.0f ms del bloque 1', etiqueta, info.fuente, t(end)));
subplot(2,1,2);
semilogx(f(2:end), 10*log10(P(2:end)), 'b'); grid on;
xlim([20 fs/2]);
xlabel('Frecuencia (Hz)'); ylabel('DEP (dB re FS^2/Hz)');
title(sprintf('Espectro promedio (%d segmentos de %d)', nseg, N));
saveas(fig, fullfile(rutaDatos, sprintf('p7_captura_%s.png', etiqueta)));

%% Guardar
save(fullfile(rutaDatos, sprintf('p7_captura_%s.mat', etiqueta)), 'x', 'info', 'fs', 'etiqueta');
audiowrite(fullfile(rutaDatos, sprintf('p7_captura_%s.wav', etiqueta)), x(:,1), fs, 'BitsPerSample', 24);
fprintf('Guardado en datos/: p7_captura_%s.mat, .wav y .png\n', etiqueta);

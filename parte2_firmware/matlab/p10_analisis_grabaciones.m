%% MT417 - LABORATORIO 3-4 - P10: analisis de las grabaciones propias hechas con el ESP32
% Compatible con MATLAB R2021a o superior. Sin toolboxes. Usa mt417_wav_ima, mt417_adpcm_cod y mt417_adpcm_dec
% (misma carpeta). Entrada: datos\P10\microsd\*.WAV (copiados de la microSD).
% Que calcula:
%   1) Para cada archivo: formato, duracion, RMS y pico en dBFS, muestras saturadas (+-32767/-32768).
%      Permite comparar GRAB0003 (ganancia de grabacion x1) con GRAB0004/GRAB0006 (x10 = +20 dB).
%   2) P10(d) con tu voz: GRAB0006 (PCM) codificado y decodificado en IMA ADPCM con la referencia bit a bit
%      del codec en C -> razon de compresion, SNR y SNR segmentada.
%   3) P10(b) con tu voz: coeficiente de correlacion de lag 1 (rho1) y ganancia de prediccion Gp = 1/(1-rho1^2).
% Salidas: datos\P10\p10_analisis_grabaciones.csv, .txt y .png
close all; clear;

aqui = fileparts(mfilename('fullpath'));
carpetaP10 = fullfile(aqui, '..', '..', 'datos', 'P10');
carpetaSD = fullfile(carpetaP10, 'microsd');
lista = dir(fullfile(carpetaSD, '*.WAV'));
if isempty(lista), error('No hay archivos .WAV en %s', carpetaSD); end
diario = fullfile(carpetaP10, 'p10_analisis_grabaciones.txt');
if exist(diario, 'file'), delete(diario); end
diary(diario);

FS16 = 32768;                                   % escala completa de 16 bits
dbfs = @(v) 20*log10(max(v, eps) / FS16);

%% 1) Tabla de todos los archivos
fprintf('P10: grabaciones del ESP32 (%s)\n\n', carpetaSD);
fprintf('%-13s %-8s %6s %7s %10s %10s %10s %9s\n', 'Archivo', 'Formato', 'fs', 'Dur(s)', 'RMS dBFS', 'Pico dBFS', 'Saturadas', 'Sat. %');
T = struct('archivo', {}, 'formato', {}, 'fs', {}, 'dur', {}, 'rms', {}, 'pico', {}, 'sat', {}, 'satp', {});
senal = struct();
for k = 1:numel(lista)
    nombre = lista(k).name;
    [y, fs, I] = mt417_wav_ima('leer', fullfile(carpetaSD, nombre));
    y = double(y(:));
    if I.formato == 17, fmt = 'IMA'; else, fmt = 'PCM16'; end
    nsat = sum(y >= 32767 | y <= -32768);
    fila = struct('archivo', nombre, 'formato', fmt, 'fs', fs, 'dur', numel(y)/fs, ...
                  'rms', dbfs(sqrt(mean((y - mean(y)).^2))), 'pico', dbfs(max(abs(y))), ...
                  'sat', nsat, 'satp', 100*nsat/numel(y));
    T(end+1) = fila; %#ok<SAGROW>
    senal.(strrep(nombre, '.WAV', '')) = struct('y', y, 'fs', fs);
    fprintf('%-13s %-8s %6d %7.2f %10.2f %10.2f %10d %9.4f\n', fila.archivo, fila.formato, fila.fs, fila.dur, ...
            fila.rms, fila.pico, fila.sat, fila.satp);
end
fid = fopen(fullfile(carpetaP10, 'p10_analisis_grabaciones.csv'), 'w');
fprintf(fid, 'archivo,formato,fs,duracion_s,rms_dbfs,pico_dbfs,saturadas,saturadas_pct\n');
for k = 1:numel(T)
    fprintf(fid, '%s,%s,%d,%.3f,%.2f,%.2f,%d,%.4f\n', T(k).archivo, T(k).formato, T(k).fs, T(k).dur, ...
            T(k).rms, T(k).pico, T(k).sat, T(k).satp);
end
fclose(fid);

%% 2) ADPCM sobre tu voz (P10(d))
if ~isfield(senal, 'GRAB0006'), error('Falta GRAB0006.WAV en %s', carpetaSD); end
x = senal.GRAB0006.y; fs = senal.GRAB0006.fs; n = numel(x);
[by, info] = mt417_adpcm_cod(x);
xr = mt417_adpcm_dec(by, n);
e = x - xr(:);
snr = 10*log10(sum(x.^2) / sum(e.^2));
L = round(0.02*fs); nt = floor(n / L); snrk = [];
umbral = 10^(-50/20) * FS16;                    % solo tramas con voz (RMS > -50 dBFS)
for t = 1:nt
    idx = (t-1)*L + (1:L);
    if sqrt(mean(x(idx).^2)) > umbral
        snrk(end+1) = min(max(10*log10(sum(x(idx).^2) / max(sum(e(idx).^2), eps)), -10), 35); %#ok<SAGROW>
    end
end
razon = 2*n / numel(by);
fprintf('\nP10(d) IMA ADPCM sobre GRAB0006 (tu voz, 16.5 cm, +20 dB):\n');
fprintf('  muestras %d | bytes PCM %d | bytes IMA %d (%d bloques) | razon %.4f:1\n', n, 2*n, numel(by), numel(by)/256, razon);
fprintf('  SNR global %.2f dB | SNR segmentada %.2f dB (%d tramas de 20 ms con voz, limitadas a [-10, 35] dB)\n', ...
        snr, mean(snrk), numel(snrk));
fprintf('  Las muestras saturadas de la grabacion no afectan este calculo: se comparan x y su version ADPCM.\n');

%% 3) Correlacion de lag 1 y ganancia de prediccion (P10(b))
xc = x - mean(x);
rho1 = sum(xc(2:end) .* xc(1:end-1)) / sum(xc.^2);
Gp = -10*log10(1 - rho1^2);
fprintf('\nP10(b) tu voz (GRAB0006): rho1 = %.4f -> Gp = 1/(1-rho1^2) = %.2f dB\n', rho1, Gp);
if isfield(senal, 'GRAB0003')
    z = senal.GRAB0003.y - mean(senal.GRAB0003.y);
    r3 = sum(z(2:end) .* z(1:end-1)) / sum(z.^2);
    fprintf('                  GRAB0003 (sin ganancia): rho1 = %.4f -> Gp = %.2f dB\n', r3, -10*log10(1 - r3^2));
end
diary off;

%% Figura
fig = figure('Color', 'w', 'Position', [80 80 1000 760]);
subplot(3, 1, 1);
if isfield(senal, 'GRAB0003')
    s3 = senal.GRAB0003; t3 = (0:numel(s3.y)-1)/s3.fs;
    plot(t3, s3.y / FS16, 'Color', [0.3 0.3 0.3]); grid on; ylim([-1.05 1.05]);
    title('GRAB0003: ganancia de grabacion x1 (antes de la modificacion)');
    ylabel('Amplitud (FS)');
end
subplot(3, 1, 2);
t6 = (0:n-1)/fs; satm = (x >= 32767 | x <= -32768);
plot(t6, x / FS16, 'Color', [0 0.45 0.74]); hold on;
plot(t6(satm), x(satm) / FS16, 'r.', 'MarkerSize', 8);
grid on; ylim([-1.05 1.05]); ylabel('Amplitud (FS)');
title(sprintf('GRAB0006: ganancia x10 (+20 dB), 16.5 cm | %d muestras saturadas (rojo)', sum(satm)));
subplot(3, 1, 3);
plot(t6, e / FS16, 'Color', [0.85 0.33 0.10]); grid on;
xlabel('Tiempo (s)'); ylabel('Error (FS)');
title(sprintf('Error de IMA ADPCM sobre GRAB0006: SNR %.1f dB, SNR segmentada %.1f dB', snr, mean(snrk)));
exportgraphics(fig, fullfile(carpetaP10, 'p10_analisis_grabaciones.png'), 'Resolution', 200);
fprintf('Guardado en %s: p10_analisis_grabaciones.csv, .txt y .png\n', carpetaP10);

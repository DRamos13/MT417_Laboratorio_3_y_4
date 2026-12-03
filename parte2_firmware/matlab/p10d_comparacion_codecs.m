%% MT417 - LABORATORIO 3-4 - PROBLEMA 10(d): WAV PCM frente a IMA ADPCM frente al MP3 de la Parte I
% Compatible con MATLAB R2021a o superior. Sin toolboxes. Requiere la Parte I (parte1_mp3/) y
% datos/p6b_resultados.mat (lo genera p6b_metricas_tasa.m): el MP3 se toma de ahi, con las MISMAS metricas.
% Para cada senal (tono_1k, transitorios, musica_densa, 44.1 kHz mono):
%   - tamano del archivo y tasa efectiva: PCM 16 bits, IMA ADPCM (cabecera de 512 bytes) y MP3 de 64 a 192 kbit/s
%   - SNR global, SNR segmentada (20 ms) y NMR media [25] con mt417_metricas_calidad (modelo psicoacustico II de
%     la Parte I sobre la senal ORIGINAL): asi el ruido de ADPCM y el del MP3 se miden contra la misma mascara.
% Ciclos por muestra en el ESP32 y calidad percibida: se completan con el firmware (bench) y con escucha.
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
addpath(fullfile(raiz, 'parte1_mp3'));
archP6 = fullfile(rutaDatos, 'p6b_resultados.mat');
assert(exist(archP6, 'file') == 2, 'Falta datos/p6b_resultados.mat: correr antes p6b_metricas_tasa (Parte I)');
M6 = load(archP6);
B = mt417_cargar_sfb(rutaDatos); P = mt417_cargar_psy_data(rutaDatos);
Vc = load(fullfile(rutaDatos, 'mpeg_C512_validacion.mat')); C = Vc.C(:);
cfgPsy = struct('modo', 'dist10', 'variante_cw', 'dist10');      % igual que p6b_metricas_tasa
FS = 44100; nombres = M6.nombres; ns = numel(nombres);

A = struct('tam', zeros(1, ns), 'tasa', zeros(1, ns), 'snr', zeros(1, ns), 'snrseg', zeros(1, ns), 'nmr', zeros(1, ns), ...
           'sobre', zeros(1, ns), 'tamPCM', zeros(1, ns));
fprintf('PROBLEMA 10(d): PCM 16 bits, IMA ADPCM y MP3 (Parte I) con las mismas metricas\n\n');
for s = 1:ns
    [x, fs] = audioread(fullfile(rutaDatos, [nombres{s} '.wav']), 'native'); x = double(x(:, 1)); assert(fs == FS);
    dur = numel(x) / FS;
    [by, info] = mt417_adpcm_cod(x);
    Z = mt417_correr_psy(x, P, cfgPsy, C, B);
    Mq = mt417_metricas_calidad(x, info.xr, Z, C, B);
    A.tam(s) = 512 + numel(by); A.tasa(s) = 8 * A.tam(s) / dur / 1000; A.tamPCM(s) = 44 + 2 * numel(x);
    A.snr(s) = Mq.snr; A.snrseg(s) = Mq.snrseg; A.nmr(s) = Mq.nmr; A.sobre(s) = Mq.bandas_sobre;
end

fid = fopen(fullfile(rutaDatos, 'p10d_comparacion.csv'), 'w');
fprintf(fid, 'senal,codec,kbit_s_nominal,bytes,kbit_s_efectiva,razon_vs_pcm,SNR_dB,SNRseg_dB,NMR_dB,bandas_sobre_mascara_pct\r\n');
for s = 1:ns
    fprintf('%s (%.1f s)\n', nombres{s}, M6.dur(s));
    fprintf('  %-22s %9s %10s %7s %8s %8s %8s %9s\n', 'codec', 'bytes', 'kbit/s', 'razon', 'SNR', 'SNRseg', 'NMR', 'sobre m.');
    fprintf('  %-22s %9d %10.1f %7.2f %8s %8s %8s %9s\n', 'PCM 16 bits (WAV)', A.tamPCM(s), 8*A.tamPCM(s)/M6.dur(s)/1000, 1, 'inf', 'inf', '-inf', '0 %');
    fprintf(fid, '%s,PCM16,705.6,%d,%.2f,1.000,,,,0\r\n', nombres{s}, A.tamPCM(s), 8*A.tamPCM(s)/M6.dur(s)/1000);
    fprintf('  %-22s %9d %10.1f %7.2f %7.2f %8.2f %8.2f %8.1f %%\n', 'IMA ADPCM 4 bits', A.tam(s), A.tasa(s), A.tamPCM(s)/A.tam(s), ...
            A.snr(s), A.snrseg(s), A.nmr(s), A.sobre(s));
    fprintf(fid, '%s,IMA_ADPCM,178.85,%d,%.2f,%.3f,%.2f,%.2f,%.2f,%.1f\r\n', nombres{s}, A.tam(s), A.tasa(s), A.tamPCM(s)/A.tam(s), ...
            A.snr(s), A.snrseg(s), A.nmr(s), A.sobre(s));
    for k = 1:numel(M6.tasas)
        et = sprintf('MP3 propio %d kbit/s', M6.tasas(k));
        fprintf('  %-22s %9d %10.1f %7.2f %7.2f %8.2f %8.2f %8.1f %%\n', et, M6.tam(s, k), M6.efect(s, k), A.tamPCM(s)/M6.tam(s, k), ...
                M6.snr(s, k), M6.snrseg(s, k), M6.nmr(s, k), M6.sobre(s, k));
        fprintf(fid, '%s,MP3,%d,%d,%.2f,%.3f,%.2f,%.2f,%.2f,%.1f\r\n', nombres{s}, M6.tasas(k), M6.tam(s, k), M6.efect(s, k), ...
                A.tamPCM(s)/M6.tam(s, k), M6.snr(s, k), M6.snrseg(s, k), M6.nmr(s, k), M6.sobre(s, k));
    end
    k128 = find(M6.tasas == 128, 1); k192 = find(M6.tasas == 192, 1);
    fprintf('  -> ADPCM (%.0f kbit/s) frente a MP3 128: SNR %+.1f dB, NMR %+.1f dB | frente a MP3 192: SNR %+.1f dB, NMR %+.1f dB\n\n', ...
            A.tasa(s), A.snr(s) - M6.snr(s, k128), A.nmr(s) - M6.nmr(s, k128), A.snr(s) - M6.snr(s, k192), A.nmr(s) - M6.nmr(s, k192));
end
fclose(fid);
assert(all(A.tasa > 178.8 & A.tasa < 182), 'La tasa efectiva de ADPCM a 44.1 kHz deberia ser 178.85 kbit/s mas la cabecera');
fprintf('Ciclos por muestra en el ESP32: pendiente (firmware, comando bench). Calidad percibida: pendiente (escucha).\n');

%% Figura
fig = figure('Name', 'P10d comparacion', 'Position', [60 60 1250 430]);
col = [0 0.45 0.74; 0.85 0.33 0.10; 0.47 0.67 0.19];
met = {M6.snr, M6.snrseg, M6.nmr}; metA = {A.snr, A.snrseg, A.nmr};
tit = {'SNR global [dB]', 'SNR segmentada (20 ms) [dB]', 'NMR media [dB] (< 0: ruido bajo la mascara)'};
for p = 1:3
    subplot(1, 3, p); hold on; grid on; h = zeros(1, 2*ns);
    for s = 1:ns
        h(2*s-1) = plot(M6.tasas, met{p}(s, :), 'o-', 'Color', col(s, :), 'LineWidth', 1.3);
        h(2*s)   = plot(A.tasa(s), metA{p}(s), 'p', 'Color', col(s, :), 'MarkerFaceColor', col(s, :), 'MarkerSize', 13);
    end
    if p == 3, plot([50 200], [0 0], 'k--'); end
    xlim([50 200]); xlabel('Tasa [kbit/s]'); title(tit{p});
    if p == 1
        et = {}; for s = 1:ns, et = [et, {['MP3 ' strrep(nombres{s}, '_', ' ')], ['ADPCM ' strrep(nombres{s}, '_', ' ')]}]; end %#ok<AGROW>
        legend(h, et, 'Location', 'northwest');
    end
end
saveas(fig, fullfile(rutaDatos, 'p10d_comparacion_codecs.png'));
save(fullfile(rutaDatos, 'p10d_resultados.mat'), 'A', 'nombres');
fprintf('Guardado: datos/p10d_comparacion.csv, p10d_comparacion_codecs.png, p10d_resultados.mat\n');

%% Para sustentar
% - ADPCM es codificacion de FORMA DE ONDA: intenta que x_r se parezca muestra a muestra a x (minimiza el error
%   cuadratico con una prediccion y un paso adaptativo). No sabe nada del oido: el ruido de cuantizacion es casi
%   blanco y llena tambien las bandas donde la senal es debil (agudos), donde la mascara es baja.
% - El MP3 es codificacion PERCEPTUAL: reparte los bits por banda para que el ruido quede bajo el umbral de
%   enmascaramiento (NMR < 0). Puede tener MENOS SNR que ADPCM y sonar mejor, con menos de la mitad de la tasa.
% - Por eso la comparacion justa no es la SNR sino la NMR (o la escucha): a ~179 kbit/s ADPCM tiene una NMR que el
%   MP3 alcanza con una fraccion de la tasa. A cambio, ADPCM cuesta unas pocas operaciones enteras por muestra, sin
%   memoria de trama ni retardo (el MP3 tiene 1057 muestras de retardo y necesita FFT, MDCT y lazos de cuantizacion).
% - El tono puro es el caso facil para ambos (rho1 ~ 0.99); los transitorios son el dificil para ADPCM: en el ataque
%   el paso tarda unas muestras en crecer (sobrecarga de pendiente) y el error se concentra ahi.

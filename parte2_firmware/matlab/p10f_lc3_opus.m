%% MT417 - LABORATORIO 3-4 - PROBLEMA 10(f) (optativo): LC3 y Opus frente a ADPCM, MP3 propio y wavelet
% Compatible con MATLAB R2021a o superior. Sin toolboxes. Requiere la Parte I (parte1_mp3) y los resultados de
% p6b (MP3 propio) y p13e (wavelet e IMA ADPCM) en datos/.
%
% Codecs perceptuales embebidos del 10(f): LC3 (ETSI TS 103 634, Bluetooth LE Audio) y Opus (RFC 6716).
% Mismas metricas que en el P6(b), el P10(d) y el P13(e): SNR, SNR segmentada y NMR media contra la mascara
% del modelo II, sobre transitorios.wav y musica_densa.wav (44.1 kHz, mono).
%
% De donde salen los datos:
%   * Si en datos/p10f/ hay WAV decodificados con nombre <senal>_<codec>_<kbps>.wav (p. ej.
%     musica_densa_lc3esp_128.wav, que sale del comando 'lc3' del firmware sistema), se miden aqui, se alinean
%     con mt417_retardo y se agregan a datos/p10f_lc3_opus.csv.
%   * Si no, se usan los valores de datos/p10f_lc3_opus.csv, que Claude calculo en la PC (1/11/2026) con
%     liblc3 (Google, la implementacion de referencia; 44.1 kHz como 48 kHz con tramas de 10.88 ms) y libopus
%     1.x via ffmpeg (CBR, 'application audio', decodificado a 48 kHz y llevado a 44.1 kHz).
% Genera datos/p10f_tasa_distorsion.png: la figura de la discusion integradora (Seccion 7 del enunciado).
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
addpath(fullfile(raiz, 'parte1_mp3'));
FS = 44100; nombres = {'transitorios', 'musica_densa'};
archCsv = fullfile(rutaDatos, 'p10f_lc3_opus.csv');
rutaWav = fullfile(rutaDatos, 'p10f');
fprintf('PROBLEMA 10(f): LC3 y Opus frente a IMA ADPCM, MP3 propio y wavelet\n\n');

%% 1) Leer lo que ya esta medido
T = struct('senal', {{}}, 'codec', {{}}, 'kbps', [], 'retardo', [], 'rho', [], 'snr', [], 'snrseg', [], 'nmr', [], 'sobre', []);
if exist(archCsv, 'file') == 2
    f = fopen(archCsv, 'r');
    c = textscan(f, '%s %s %f %f %f %f %f %f %f', 'Delimiter', ',', 'CommentStyle', '#', 'HeaderLines', 1);
    fclose(f);
    T.senal = c{1}; T.codec = c{2}; T.kbps = c{3}; T.retardo = c{4}; T.rho = c{5};
    T.snr = c{6}; T.snrseg = c{7}; T.nmr = c{8}; T.sobre = c{9};
    fprintf('Leido %s: %d filas\n', 'datos/p10f_lc3_opus.csv', numel(T.kbps));
end

%% 2) Medir los WAV decodificados que haya en datos/p10f (reemplazan a la fila de igual senal, codec y tasa)
lista = dir(fullfile(rutaWav, '*.wav'));
if ~isempty(lista)
    B = mt417_cargar_sfb(rutaDatos); P = mt417_cargar_psy_data(rutaDatos);
    Vc = load(fullfile(rutaDatos, 'mpeg_C512_validacion.mat')); C = Vc.C(:);
    cfgPsy = struct('modo', 'dist10', 'variante_cw', 'dist10');
    for s = 1:numel(nombres)
        sel = lista(strncmp({lista.name}, [nombres{s} '_'], numel(nombres{s}) + 1));
        if isempty(sel), continue; end
        [xi, fs] = audioread(fullfile(rutaDatos, [nombres{s} '.wav']), 'native'); assert(fs == FS);
        xi = double(xi(:, 1));
        Z = mt417_correr_psy(xi, P, cfgPsy, C, B);
        for k = 1:numel(sel)
            tk = regexp(sel(k).name, ['^' nombres{s} '_([a-z0-9]+)_(\d+)\.wav$'], 'tokens', 'ignorecase');
            if isempty(tk), fprintf('  (se ignora %s: nombre <senal>_<codec>_<kbps>.wav)\n', sel(k).name); continue; end
            codec = lower(tk{1}{1}); kb = str2double(tk{1}{2});
            [y, fy] = audioread(fullfile(rutaWav, sel(k).name), 'native');
            assert(fy == FS, '%s: debe estar a 44.1 kHz', sel(k).name);
            y = double(y(:, 1));
            [d, rho] = mt417_retardo(xi, y, 4000);
            M = mt417_metricas_calidad(xi, y(d + 1:end), Z, C, B);
            i = find(strcmp(T.senal, nombres{s}) & strcmp(T.codec, codec) & T.kbps == kb);
            if isempty(i), i = numel(T.kbps) + 1; end
            T.senal{i, 1} = nombres{s}; T.codec{i, 1} = codec; T.kbps(i, 1) = kb; T.retardo(i, 1) = d; T.rho(i, 1) = rho;
            T.snr(i, 1) = M.snr; T.snrseg(i, 1) = M.snrseg; T.nmr(i, 1) = M.nmr; T.sobre(i, 1) = M.bandas_sobre;
            fprintf('  medido %-32s retardo %4d muestras, rho %.4f\n', sel(k).name, d, rho);
        end
    end
    f = fopen(archCsv, 'w');
    fprintf(f, 'senal,codec,kbps,retardo_muestras,rho,snr_db,snrseg_db,nmr_db,bandas_sobre_pct\r\n');
    fprintf(f, '# Generado por p10f_lc3_opus.m. lc3 y opus: PC (liblc3 / libopus). lc3esp: decodificado en el ESP32 (comando lc3)\r\n');
    for i = 1:numel(T.kbps)
        fprintf(f, '%s,%s,%g,%d,%.5f,%.3f,%.3f,%.3f,%.2f\r\n', T.senal{i}, T.codec{i}, T.kbps(i), T.retardo(i), T.rho(i), ...
                T.snr(i), T.snrseg(i), T.nmr(i), T.sobre(i));
    end
    fclose(f);
    fprintf('Guardado: datos/p10f_lc3_opus.csv\n');
end
assert(~isempty(T.kbps), 'No hay datos: falta datos/p10f_lc3_opus.csv y no hay WAV en datos/p10f');

%% 3) Tabla frente al MP3 propio, ADPCM y wavelet
M6 = load(fullfile(rutaDatos, 'p6b_resultados.mat'));
R13 = load(fullfile(rutaDatos, 'p13e_resultados.mat'));
codecs = unique(T.codec)';
fprintf('\n%-14s %-8s %7s %8s %8s %8s %9s %8s\n', 'senal', 'codec', 'kbit/s', 'SNR', 'SNRseg', 'NMR', '%>mascara', 'retardo');
for s = 1:numel(nombres)
    for c = codecs
        i = find(strcmp(T.senal, nombres{s}) & strcmp(T.codec, c{1}));
        [~, o] = sort(T.kbps(i)); i = i(o);
        for k = i'
            fprintf('%-14s %-8s %7g %8.2f %8.2f %8.2f %8.1f%% %8d\n', nombres{s}, c{1}, T.kbps(k), T.snr(k), T.snrseg(k), ...
                    T.nmr(k), T.sobre(k), T.retardo(k));
        end
    end
    i6 = find(strcmp(M6.nombres, nombres{s}));
    for k = 1:numel(M6.tasas)
        fprintf('%-14s %-8s %7.1f %8.2f %8.2f %8.2f\n', nombres{s}, 'mp3', M6.efect(i6, k), M6.snr(i6, k), M6.snrseg(i6, k), M6.nmr(i6, k));
    end
    fprintf('%-14s %-8s %7.1f %8.2f %8.2f %8.2f\n\n', nombres{s}, 'adpcm', R13.A.(nombres{s}));
end

% A 128 kbit/s (la tasa del P6 y del P11)
for s = 1:numel(nombres)
    i6 = find(strcmp(M6.nombres, nombres{s})); k6 = find(M6.tasas == 128);
    fprintf('%s a 128 kbit/s: MP3 propio NMR %+.1f dB', nombres{s}, M6.nmr(i6, k6));
    for c = codecs
        i = find(strcmp(T.senal, nombres{s}) & strcmp(T.codec, c{1}) & T.kbps == 128);
        if ~isempty(i), fprintf(' | %s NMR %+.1f dB (SNR %.1f dB)', c{1}, T.nmr(i), T.snr(i)); end
    end
    Rw = R13.W.(nombres{s}).db2;
    fprintf(' | wavelet db2 NMR %+.1f dB\n', interp1(Rw(:, 1), Rw(:, 4), 128));
end

%% 4) Figura tasa-distorsion integradora
estilo = struct('lc3', {{'gd-', [0 0.6 0]}}, 'opus', {{'mv-', [0.75 0 0.75]}}, 'lc3esp', {{'g*--', [0 0.4 0]}});
fig = figure('Name', 'P10f tasa-distorsion', 'Position', [40 40 1250 700]);
tit = {'SNR global [dB]', 'NMR media [dB] (< 0: ruido bajo la mascara)'};
for s = 1:numel(nombres)
    i6 = find(strcmp(M6.nombres, nombres{s}));
    for p = 1:2
        subplot(2, 2, (s - 1)*2 + p); hold on; grid on;
        mp3 = [M6.snr(i6, :); M6.nmr(i6, :)]; cc = [2 4];
        h = plot(M6.efect(i6, :), mp3(p, :), 'ko-', 'LineWidth', 1.4, 'MarkerFaceColor', 'k'); leg = {'MP3 propio (P4-P6)'};
        Rw = R13.W.(nombres{s}).db2;
        h(end + 1) = plot(Rw(:, 1), Rw(:, cc(p)), 'bs-', 'LineWidth', 1.1); leg{end + 1} = 'Wavelet db2 (P13)';
        a = R13.A.(nombres{s});
        h(end + 1) = plot(a(1), a(cc(p)), 'rp', 'MarkerSize', 14, 'MarkerFaceColor', 'r'); leg{end + 1} = 'IMA ADPCM (P10)';
        for c = codecs
            i = find(strcmp(T.senal, nombres{s}) & strcmp(T.codec, c{1}));
            if isempty(i), continue; end
            [~, o] = sort(T.kbps(i)); i = i(o);
            v = [T.snr(i), T.nmr(i)];
            if isfield(estilo, c{1}), e = estilo.(c{1}); else, e = {'x-', [0.4 0.4 0.4]}; end
            h(end + 1) = plot(T.kbps(i), v(:, p), e{1}, 'Color', e{2}, 'LineWidth', 1.3, 'MarkerFaceColor', e{2}); %#ok<SAGROW>
            leg{end + 1} = upper(c{1}); %#ok<SAGROW>
        end
        if p == 2, plot([25 260], [0 0], 'k:'); end
        xlim([25 260]); xlabel('Tasa [kbit/s]'); ylabel(tit{p});
        title(sprintf('%s: %s', strrep(nombres{s}, '_', ' '), tit{p}));
        if s == 1 && p == 1, legend(h, leg, 'Location', 'northwest'); end
    end
end
saveas(fig, fullfile(rutaDatos, 'p10f_tasa_distorsion.png'));
fprintf('\nGuardado: datos/p10f_tasa_distorsion.png\n');

%% MT417 - LABORATORIO 3-4 - DISCUSION INTEGRADORA: curva tasa-distorsion comun
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior. No usa toolboxes.
% Compara, sobre LA MISMA senal (GRAB0006.WAV: voz grabada con el INMP441 del sistema, 10 s, 44.1 kHz) y con LAS
% MISMAS metricas de la Parte I (SNR global, SNR segmentada por granulo y NMR media contra el modelo II):
%   - MP3 propio (Parte I) a 64, 96, 128 y 192 kbit/s
%   - IMA ADPCM (P10), referencia bit a bit del firmware (mt417_adpcm_cod)
%   - LC3 ejecutado en el ESP32 (P10(f)): LC3_0001/2/3.WAV, 128/96/64 kbit/s, decodificados en el ESP32
%   - compresor wavelet db2 (P13(e), mt417_wcomp), barrido del paso delta
% Salidas: datos/resultados/Discusion/discusion_tasa_distorsion.png y .mat
%   V1  El MP3 se decodifica sin errores; las curvas MP3 y wavelet son monotonas en SNR.
clc; clear; close all;
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir'), raiz = fileparts(raiz); end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
addpath(fullfile(raiz, 'parte2_firmware', 'matlab'), '-end');   % al final: su mt417_snr_seg tiene otra firma
rutaRef = fullfile(raiz, 'datos', 'referencias');
rutaSD  = fullfile(raiz, 'datos', 'resultados', 'P10_grabacion_codecs', 'microsd');
rutaRes = fullfile(raiz, 'datos', 'resultados');
P = mt417_cargar_psy_data(rutaRef);
V = load(fullfile(rutaRes, 'P1_banco_polifasico', 'mpeg_C512_validacion.mat'), 'C', 'D');
C = V.C(:);  D = V.D(:);
[H, B] = mt417_p4_tablas(rutaRef);

[x, fs] = audioread(fullfile(rutaSD, 'GRAB0006.WAV'));  x = x(:);  assert(fs == 44100);
L = numel(x);
fprintf('===== DISCUSION INTEGRADORA: tasa-distorsion sobre GRAB0006 (voz, %.1f s) =====\n\n', L/fs);
Z = mt417_codificar_cadena(x, P, C, struct('G', ceil(L/576) + 2));
metr = @(y) metricas(x, y, Z, C, B);

R = struct('codec', {}, 'kbps', {}, 'snr', {}, 'snrseg', {}, 'nmr', {});
% MP3 propio
tasas = [64 96 128 192];  M = zeros(numel(tasas), 4);
for r = 1:numel(tasas)
    E = mt417_codificar_senal(Z, tasas(r), H, B, struct('reserva', true));
    bytes = mt417_escribir_mp3(E, H, B);
    [y, info] = mt417_decodificar_mp3(bytes, H, B, D);
    assert(info.errores == 0, 'V1: errores al decodificar el MP3');
    y = y(1057 + (1:L));
    M(r, :) = [8*numel(bytes)/(info.frames*1152/fs)/1000, metr(y)];
end
R(end+1) = struct('codec', 'MP3 propio', 'kbps', M(:,1), 'snr', M(:,2), 'snrseg', M(:,3), 'nmr', M(:,4));
% IMA ADPCM (bloques de 256 B = 505 muestras)
[by, ia] = mt417_adpcm_cod(round(x*32768));
m = metr(ia.xr(:)/32768);
R(end+1) = struct('codec', 'IMA ADPCM', 'kbps', 8*numel(by)/(L/fs)/1000, 'snr', m(1), 'snrseg', m(2), 'nmr', m(3));
% LC3 del ESP32 (se alinea el retardo por correlacion)
arch = {'LC3_0003.WAV', 'LC3_0002.WAV', 'LC3_0001.WAV'};  kb = [63.9 96.3 127.9];  M = zeros(3, 4);
for k = 1:3
    y = audioread(fullfile(rutaSD, arch{k}));  y = y(:);
    n = min(L, numel(y)) - 600;  c = zeros(601, 1);
    for d = 0:600, c(d+1) = x(1:n)' * y(1+d:n+d); end
    [~, i] = max(c);  d = i - 1;
    ya = zeros(L, 1);  m = min(L, numel(y) - d);  ya(1:m) = y(d + (1:m));
    M(k, :) = [kb(k), metr(ya)];
    fprintf('  %s: retardo %d muestras\n', arch{k}, d);
end
R(end+1) = struct('codec', 'LC3 (ESP32)', 'kbps', M(:,1), 'snr', M(:,2), 'snrseg', M(:,3), 'nmr', M(:,4));
% Compresor wavelet db2
deltas = 2.^-(5:12);  M = zeros(numel(deltas), 4);
for k = 1:numel(deltas)
    inf = mt417_wcomp('bits', x, deltas(k), struct('tipo', 'db2'));
    M(k, :) = [inf.kbps, metr(inf.y(1:L))];
end
R(end+1) = struct('codec', 'Wavelet db2', 'kbps', M(:,1), 'snr', M(:,2), 'snrseg', M(:,3), 'nmr', M(:,4));
assert(all(diff(R(1).snr) > 0) && all(diff(R(4).snr) > 0), 'V1: curva no monotona');
fprintf('\nV1  MP3 sin errores de decodificacion y curvas monotonas: OK\n\n');

fprintf('  %-14s %9s %9s %9s %9s\n', 'codec', 'kbit/s', 'SNR', 'SNRseg', 'NMR');
for c = 1:numel(R)
    for k = 1:numel(R(c).kbps)
        fprintf('  %-14s %9.1f %9.2f %9.2f %9.2f\n', R(c).codec, R(c).kbps(k), R(c).snr(k), R(c).snrseg(k), R(c).nmr(k));
    end
end

%% Figura
fig = figure('Name', 'Tasa-distorsion comun', 'Position', [60 60 1100 400]);
est = {'ko-', 'rp', 'bs-', 'm^-'};  tit = {'SNR global [dB]', 'NMR media [dB]'};  campo = {'snr', 'nmr'};
for p = 1:2
    subplot(1, 2, p); hold on; grid on;
    for c = 1:numel(R)
        h = plot(R(c).kbps, R(c).(campo{p}), est{c}, 'LineWidth', 1.3);
        if c == 2, set(h, 'MarkerSize', 13, 'MarkerFaceColor', 'r'); end
    end
    if p == 2, plot([0 300], [0 0], 'k:'); end
    xlim([0 300]); xlabel('Tasa [kbit/s]'); ylabel(tit{p});
    title(['Voz GRAB0006: ' tit{p}]);
    if p == 1, legend({R.codec}, 'Location', 'southeast'); end
end
rutaDis = fullfile(rutaRes, 'Discusion');  if ~exist(rutaDis, 'dir'), mkdir(rutaDis); end
saveas(fig, fullfile(rutaDis, 'discusion_tasa_distorsion.png'));
save(fullfile(rutaDis, 'discusion_tasa_distorsion.mat'), 'R');
fprintf('\nGuardado: datos/resultados/Discusion/discusion_tasa_distorsion.png y .mat\n');

function m = metricas(x, y, Z, C, B)
[snrG, snrS] = mt417_snr_seg(x, y, 576);
XRe = mt417_analizar_xr(y - x, Z.tipo, C);
Rn = mt417_nmr(XRe, Z.xmin, Z.tipo, B);
m = [snrG, snrS, Rn.media];
end

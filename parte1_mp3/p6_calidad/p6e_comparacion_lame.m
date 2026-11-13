%% MT417 - LABORATORIO 3-4 - PROBLEMA 6(e): comparacion con un codificador maduro (LAME)
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes. Requiere p6a_tasas.m y los .mp3 de LAME en
% datos/referencias/ref_lame/ (ver fuentes_ref_lame.txt). LAME se usa SOLO como referencia, como pide 6(e).
%
% Por que se hace: comparar con un codificador maduro muestra que decisiones pesan en la calidad. Ambos archivos se
% leen con NUESTRO decodificador (P5) y se miden igual: SNR, SNR segmentada, NMR con nuestra mascara y ancho de banda.
% Ademas se cuentan, en la informacion lateral, las herramientas que usa cada codificador.
%
% Pruebas:
%   V1  Los 12 archivos de LAME se decodifican sin errores con nuestro decodificador (interoperabilidad inversa)
%   V2  Retardo de LAME medido por correlacion (nuestro codec: 1057 muestras)
%   V3  Tabla propio frente a LAME: SNR, SNR segmentada, NMR media, % bandas NMR > 0 y ancho de banda
%   V4  Herramientas usadas a 128 kbit/s (informacion lateral): scfsi, scalefac_scale, preflag, bloques cortos
clc; clear; close all;
tic;

%% 1. Rutas (sube hasta la carpeta que contiene datos/)
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaRef = fullfile(raiz, 'datos', 'referencias');
rutaL = fullfile(rutaRef, 'ref_lame');
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P6_calidad');
assert(exist(fullfile(rutaRes, 'p6a_resultados.mat'), 'file') == 2, 'Ejecutar antes p6a_tasas.m');
A = load(fullfile(rutaRes, 'p6a_resultados.mat'));
B6 = load(fullfile(rutaRes, 'p6b_resultados.mat'));                       % metricas del codec propio
V = load(fullfile(raiz, 'datos', 'resultados', 'P1_banco_polifasico', 'mpeg_C512_validacion.mat'), 'C', 'D');
C = V.C(:);  D = V.D(:);
[H, B] = mt417_p4_tablas(rutaRef);
fs = 44100;  nS = numel(A.senales);  nR = numel(A.tasas);
fprintf('===== MT417 - PROBLEMA 6(e): COMPARACION CON LAME =====\n\n');

%% 2. Decodificar LAME y alinear
YL = cell(nS, nR);  pcmL = cell(nS, nR);  infoL = cell(nS, nR);  lags = NaN(nS, nR);  err = 0;
for s = 1:nS
    for r = 1:nR
        f = fopen(fullfile(rutaL, sprintf('%s_%d.mp3', A.senales{s}, A.tasas(r))), 'r');
        by = fread(f, Inf, 'uint8=>uint8'); fclose(f);
        [pcmL{s, r}, infoL{s, r}] = mt417_decodificar_mp3(by, H, B, D);
        err = err + infoL{s, r}.errores;
        if ~strcmp(A.senales{s}, 'tono_1k'), lags(s, r) = mt417_alinear(pcmL{s, r}, A.X{s}, 4000); end
    end
end
lagL = round(median(lags(~isnan(lags))));          % el tono es periodico: su correlacion no fija el retardo
fprintf('V1  Archivos de LAME decodificados con nuestro decodificador: %d, errores: %d\n', nS*nR, err);
assert(err == 0, 'V1: errores al decodificar LAME');
fprintf('V2  Retardo de LAME medido (transitorios y musica, 4 tasas): %s -> se usa %d muestras\n', mat2str(lags(~isnan(lags))'), lagL);
for s = 1:nS
    for r = 1:nR
        p = [pcmL{s, r}; zeros(lagL + numel(A.X{s}), 1)];
        YL{s, r} = p(lagL + (1:numel(A.X{s})));
    end
end

%% V3. Metricas
ML = zeros(nS, nR, 5);  MP = zeros(nS, nR, 5);
for s = 1:nS
    x = A.X{s};  Zi = A.Zinfo{s};
    for r = 1:nR
        [g1, s1] = mt417_snr_seg(x, YL{s, r}, 576);
        R1 = mt417_nmr(mt417_analizar_xr(YL{s, r} - x, Zi.tipo, C), Zi.xmin, Zi.tipo, B);
        bwL = mt417_ancho_banda(x, YL{s, r}, fs);
        bwP = mt417_ancho_banda(x, A.Y{s, r}, fs);
        ML(s, r, :) = [g1, s1, R1.media, R1.pctSobre, bwL/1000];
        MP(s, r, :) = [squeeze(B6.M(s, r, :))', bwP/1000];
    end
end
nom = {'SNR [dB]', 'SNRseg [dB]', 'NMR [dB]', 'NMR>0 [%]', 'BW [kHz]'};
fprintf('\nV3  propio / LAME (mismo decodificador, misma mascara)\n');
fprintf('    %-13s %4s %s\n', 'senal', 'kbps', sprintf('%17s', nom{:}));
for s = 1:nS
    for r = 1:nR
        fprintf('    %-13s %4d %s\n', A.senales{s}, A.tasas(r), sprintf('%8.1f /%7.1f', [squeeze(MP(s, r, :))'; squeeze(ML(s, r, :))']));
    end
end

%% V4. Herramientas usadas (informacion lateral) a 128 kbit/s
r128 = find(A.tasas == 128);
fprintf('\nV4  Informacion lateral a 128 kbit/s (LAME; el codec propio, como dist10, no usa scfsi ni scalefac_scale):\n');
fprintf('    %-13s %14s %16s %10s %16s\n', 'senal', 'scfsi (tramas)', 'scalefac_scale', 'preflag', 'bloques cortos');
for s = 1:nS
    I = infoL{s, r128};
    fprintf('    %-13s %13.1f%% %15.1f%% %9.1f%% %15.1f%%\n', A.senales{s}, 100*mean(any(I.scfsi, 1)), 100*mean(I.scalefac_scale), ...
        100*mean(I.preflag), 100*mean(I.tipo == 2));
end
cortosP = cellfun(@(z) 100*mean(z.tipo == 2), A.Zinfo);
fprintf('    propio: bloques cortos %s %% (tono, transitorios, musica)\n', mat2str(round(cortosP*10)/10));

%% Figura
fig = figure('Name', 'P6e LAME', 'Position', [60 60 1100 380]);
for k = 1:3
    subplot(1, 3, k); hold on; grid on;
    for s = 1:nS
        plot(A.tasas, MP(s, :, k), 'o-', 'LineWidth', 1.3);
        plot(A.tasas, ML(s, :, k), 's--', 'LineWidth', 1.3);
    end
    set(gca, 'XTick', A.tasas); xlabel('Tasa [kbit/s]'); ylabel(nom{k}); title(strrep(nom{k}, ' [dB]', ''));
    if k == 3, plot([A.tasas(1) A.tasas(end)], [0 0], 'k:'); end
end
leg = {};
for s = 1:nS, leg = [leg, {[strrep(A.senales{s}, '_', ' ') ' propio'], [strrep(A.senales{s}, '_', ' ') ' LAME']}]; end %#ok<AGROW>
legend(leg, 'Location', 'southoutside');
saveas(fig, fullfile(rutaRes, 'p6e_propio_vs_lame.png'));
save(fullfile(rutaRes, 'p6e_resultados.mat'), 'YL', 'ML', 'MP', 'lagL', 'lags', '-v7');
fprintf('\nGuardado en datos/resultados/P6_calidad/: p6e_resultados.mat, p6e_propio_vs_lame.png  (%.0f s)\nP6(e) COMPLETADO\n', toc);

%% Para sustentar
% - LAME no esta escrito para maximizar SNR: tiene su propio modelo psicoacustico (GPSYCHO), un paso bajo segun la
%   tasa, "noise shaping" (amplifica las bandas con mas ruido de forma mas fina), y usa herramientas que dist10 y
%   nuestro codec no usan: scfsi (reutiliza factores de escala), scalefac_scale (pasos de 3 dB en vez de 1.5 dB) y
%   una reserva de bits mas agresiva. Eso ahorra bits de informacion lateral y los lleva a las bandas criticas.
% - Por eso puede tener menor SNR y sonar mejor (o peor): la decision la da la escucha (6(d)), no la SNR.
% - La NMR se mide con NUESTRA mascara: favorece a nuestro codec, que optimiza contra esa misma mascara.

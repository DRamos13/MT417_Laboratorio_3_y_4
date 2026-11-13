%% MT417 - LABORATORIO 3-4 - PROBLEMA 6(b): SNR global, SNR segmentada y NMR media frente a la tasa
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes. Requiere p6a_tasas.m.
%
% Por que se hace: la SNR mide cuanto se parece la forma de onda; la NMR mide si el ruido queda bajo la mascara
% del modelo psicoacustico, que es lo que el codec intenta. Comparar ambas muestra por que la SNR predice mal la
% calidad de un codec perceptual.
%
% Metricas (sobre la salida del decodificador, alineada con el original):
%   SNR global     10 log10(sum x^2 / sum e^2)
%   SNR segmentada media de la SNR por granulo (576 muestras), recortada a [-10, 35] dB, sin silencios
%   NMR media      el error se lleva a la MDCT con los MISMOS bloques del original (mt417_analizar_xr) y se
%                  compara banda a banda con el xmin del modelo (mt417_nmr): < 0 dB = ruido enmascarado
% Pruebas:
%   V1  Tabla de las tres metricas para 3 senales x 4 tasas, y % de bandas con NMR > 0 dB
%   V2  Las tres metricas mejoran (o se mantienen) al subir la tasa
clc; clear; close all;

%% 1. Rutas (sube hasta la carpeta que contiene datos/)
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaRef = fullfile(raiz, 'datos', 'referencias');
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P6_calidad');
assert(exist(fullfile(rutaRes, 'p6a_resultados.mat'), 'file') == 2, 'Ejecutar antes p6a_tasas.m');
A = load(fullfile(rutaRes, 'p6a_resultados.mat'));
V = load(fullfile(raiz, 'datos', 'resultados', 'P1_banco_polifasico', 'mpeg_C512_validacion.mat'), 'C');
C = V.C(:);
[~, B] = mt417_p4_tablas(rutaRef);
nS = numel(A.senales);  nR = numel(A.tasas);
M = zeros(nS, nR, 4);                                % SNR global, SNR seg, NMR media, % bandas NMR > 0
fprintf('===== MT417 - PROBLEMA 6(b): METRICAS FRENTE A LA TASA =====\n\n');
fprintf('V1  %-14s %6s %10s %10s %10s %14s\n', 'senal', 'kbit/s', 'SNR [dB]', 'SNRseg', 'NMR [dB]', 'bandas NMR>0');
for s = 1:nS
    x = A.X{s};  Zi = A.Zinfo{s};
    for r = 1:nR
        y = A.Y{s, r};
        [snrG, snrS] = mt417_snr_seg(x, y, 576);
        XRe = mt417_analizar_xr(y - x, Zi.tipo, C);
        R = mt417_nmr(XRe, Zi.xmin, Zi.tipo, B);
        M(s, r, :) = [snrG, snrS, R.media, R.pctSobre];
        fprintf('    %-14s %6d %10.1f %10.1f %10.1f %12.1f %%\n', A.senales{s}, A.tasas(r), snrG, snrS, R.media, R.pctSobre);
    end
end
ok = all(all(diff(M(:,:,1), 1, 2) > -0.5)) && all(all(diff(M(:,:,3), 1, 2) < 0.5));
fprintf('\nV2  SNR crece y NMR baja al subir la tasa (tolerancia 0.5 dB): %s\n', mat2str(ok));

%% Figura
fig = figure('Name', 'P6b metricas', 'Position', [60 60 1100 380]);
tit = {'SNR global', 'SNR segmentada', 'NMR media'};  mk = {'o-', 's-', '^-'};
for k = 1:3
    subplot(1, 3, k); hold on; grid on;
    for s = 1:nS, plot(A.tasas, M(s, :, k), mk{s}, 'LineWidth', 1.3); end
    if k == 3, plot([A.tasas(1) A.tasas(end)], [0 0], 'k--'); end
    set(gca, 'XTick', A.tasas); xlabel('Tasa [kbit/s]'); ylabel([tit{k} ' [dB]']); title(tit{k});
    if k == 3
        legend([strrep(A.senales, '_', ' '), {'NMR = 0'}], 'Location', 'southoutside');
    else
        legend(strrep(A.senales, '_', ' '), 'Location', 'southoutside');
    end
end
saveas(fig, fullfile(rutaRes, 'p6b_metricas_tasa.png'));
save(fullfile(rutaRes, 'p6b_resultados.mat'), 'M');
fprintf('\nGuardado en datos/resultados/P6_calidad/: p6b_resultados.mat, p6b_metricas_tasa.png\nP6(b) COMPLETADO\n');

%% Para sustentar
% - El codec no intenta minimizar el error de forma de onda: reparte el ruido para que quede BAJO LA MASCARA. Puede
%   tener SNR baja (10-15 dB) y sonar bien si NMR < 0 dB, o SNR alta y sonar mal si el ruido cae donde no hay
%   enmascaramiento (por ejemplo, el pre-eco antes de un golpe: poca energia, pero muy audible).
% - La SNR global la dominan los tramos fuertes; la segmentada da igual peso a cada tramo y castiga los tramos
%   suaves con ruido. Ninguna de las dos sabe nada del oido; la NMR si (usa el modelo del P2).
% - Limite de la NMR: usa NUESTRO modelo psicoacustico como juez, el mismo que guio al codificador. Por eso la
%   prueba de escucha (6(d)) o PEAQ siguen siendo necesarias.

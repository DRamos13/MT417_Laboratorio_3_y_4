%% MT417 - LABORATORIO 3-4 - PROBLEMA 9(e): caracterizacion de la no linealidad del ADC1 del ESP32
% Compatible con MATLAB R2021a o superior. Sin toolboxes.
% Entrada: datos\P09\p09e_adc_caracterizacion.txt (salida del comando 'adc' del firmware, una seccion
%          por posicion del potenciometro de graves, GPIO34, con la tension medida con multimetro):
%              === Posicion N: multimetro X,XXX V ===
%              adc: GPIO34 raw 1893 = 1648 mV | GPIO36 ... | GPIO39 ...
% Salida:  tabla en la ventana de comandos y figura datos\P09\p09e_adc_caracterizacion.png
%   (a) codigo raw frente a tension real, con la recta ajustada en la zona media (0,5 a 2,6 V)
%   (b) error de la tension calibrada (mV del firmware - multimetro), con barras de +-1 desviacion estandar
% Rango util que usa el firmware para el EQ (config_sistema.h): POT_MV_MIN = 150 mV, POT_MV_MAX = 2950 mV.
close all; clear;

carpetaScript = fileparts(mfilename('fullpath'));
carpetaP09 = fullfile(carpetaScript, '..', '..', 'datos', 'P09');
archivo = fullfile(carpetaP09, 'p09e_adc_caracterizacion.txt');
if exist(archivo, 'file') ~= 2
    error('No se encontro %s', archivo);
end

lineas = splitlines(fileread(archivo));

% --- Separar las secciones por posicion y promediar las lecturas de GPIO34 ---
V = []; rawMed = []; rawStd = []; mvMed = []; mvStd = []; nLect = [];
vActual = NaN; raws = []; mvs = [];
for i = 1:numel(lineas) + 1
    if i <= numel(lineas), L = lineas{i}; else, L = '=== fin ==='; end
    esCabecera = startsWith(strtrim(L), '===') || ~isempty(regexpi(L, '^\s*posici', 'once'));
    if esCabecera
        if ~isnan(vActual) && ~isempty(raws)          % cerrar la seccion anterior
            V(end+1, 1) = vActual;                      %#ok<SAGROW>
            rawMed(end+1, 1) = mean(raws); rawStd(end+1, 1) = std(raws, 1); %#ok<SAGROW>
            mvMed(end+1, 1) = mean(mvs);   mvStd(end+1, 1) = std(mvs, 1);   %#ok<SAGROW>
            nLect(end+1, 1) = numel(raws);              %#ok<SAGROW>
        end
        raws = []; mvs = []; vActual = NaN;
        t = regexpi(L, '([0-9]+[.,][0-9]+|[0-9]+)\s*V', 'tokens', 'once');
        if ~isempty(t), vActual = str2double(strrep(t{1}, ',', '.')); end
        continue;
    end
    t = regexp(L, 'GPIO34\s+raw\s+(\d+)\s*=\s*(\d+)\s*mV', 'tokens', 'once');
    if ~isempty(t)
        raws(end+1) = str2double(t{1}); %#ok<SAGROW>
        mvs(end+1) = str2double(t{2});  %#ok<SAGROW>
    end
end
if numel(V) < 3, error('Se esperaban al menos 3 posiciones en %s (se leyeron %d)', archivo, numel(V)); end
[V, o] = sort(V); rawMed = rawMed(o); rawStd = rawStd(o); mvMed = mvMed(o); mvStd = mvStd(o); nLect = nLect(o);

Vmv = 1000 * V;                       % tension real en mV
errMv = mvMed - Vmv;                  % error de la calibracion de fabrica

% --- Recta de referencia ajustada en la zona media ---
zona = V > 0.5 & V < 2.6;
p = polyfit(Vmv(zona), rawMed(zona), 1);           % raw = p(1)*mV + p(2)
pend = [NaN; diff(rawMed) ./ diff(Vmv)];           % pendiente local entre posiciones (cuentas/mV)

fprintf('PROBLEMA 9(e): caracterizacion del ADC1 (atenuacion 12 dB), GPIO34\n');
fprintf('Archivo: %s\n\n', archivo);
fprintf(' Pos | V real (mV) | n  | raw medio | sigma raw | mV calibr. | sigma mV | error (mV) | pendiente (cuentas/mV)\n');
for k = 1:numel(V)
    fprintf(' %3d | %11.0f | %2d | %9.1f | %9.1f | %10.1f | %8.1f | %+10.1f | %8.3f\n', ...
        k, Vmv(k), nLect(k), rawMed(k), rawStd(k), mvMed(k), mvStd(k), errMv(k), pend(k));
end
fprintf('\nRecta ajustada en 0,5-2,6 V: raw = %.4f * mV %+.1f\n', p(1), p(2));
fprintf('Rango util del firmware: 150-2950 mV (fuera de el, zona muerta inferior y saturacion en raw 4095)\n');

% --- Figura ---
fig = figure('Color', 'w', 'Position', [100 100 900 650]);
subplot(2, 1, 1);
vv = linspace(0, max(Vmv), 200);
plot(vv, polyval(p, vv), 'k--', 'LineWidth', 1); hold on;
errorbar(Vmv, rawMed, rawStd, 'o-', 'LineWidth', 1.2, 'MarkerFaceColor', [0 0.45 0.74]);
yline(4095, ':', 'saturacion (4095)', 'LabelHorizontalAlignment', 'left', 'LabelVerticalAlignment', 'bottom');
xline(150, ':', '150 mV', 'LabelVerticalAlignment', 'middle');
xline(2950, ':', '2950 mV', 'LabelVerticalAlignment', 'middle', 'LabelHorizontalAlignment', 'left');
grid on; xlim([0 max(Vmv) + 50]); ylim([-100 4500]);
xlabel('Tension real medida con multimetro (mV)'); ylabel('Codigo raw (12 bits)');
title('ADC1 del ESP32, atenuacion 12 dB: codigo raw frente a tension real (GPIO34)');
legend('recta ajustada en 0,5-2,6 V', 'medido (media \pm 1\sigma)', 'Location', 'southeast');

subplot(2, 1, 2);
errorbar(Vmv, errMv, mvStd, 's-', 'LineWidth', 1.2, 'MarkerFaceColor', [0.85 0.33 0.10]); hold on;
yline(0, 'k-');
xline(150, ':', '150 mV', 'LabelVerticalAlignment', 'bottom');
xline(2950, ':', '2950 mV', 'LabelVerticalAlignment', 'bottom', 'LabelHorizontalAlignment', 'left');
grid on; xlim([0 max(Vmv) + 50]);
xlabel('Tension real medida con multimetro (mV)'); ylabel('Error (mV)');
title('Error de la tension calibrada (calibracion de fabrica - multimetro)');

exportgraphics(fig, fullfile(carpetaP09, 'p09e_adc_caracterizacion.png'), 'Resolution', 200);
fprintf('\nFigura guardada en %s\n', fullfile(carpetaP09, 'p09e_adc_caracterizacion.png'));
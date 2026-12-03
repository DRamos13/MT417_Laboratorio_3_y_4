function main_p10()
%MAIN_P10 MT417 Lab 3-4: ejecuta la parte MATLAB del Problema 10 (IMA ADPCM) y resume.
%   Compatible con MATLAB R2021a o superior. Sin toolboxes. Corre desde cualquier carpeta.
%   Requiere la Parte I (parte1_mp3/ y datos/p6b_resultados.mat) para el 10(d).
%   Genera en datos/: figuras p10*.png, resultados p10*.mat, p10d_comparacion.csv, datos/p10/*.wav y la salida
%   de texto completa en datos/main_p10_salida.txt.
%   Lo que falta del P10 se hace en el ESP32: 10(a) latencia de la microSD, 10(d) ciclos por muestra y 10(e) en vivo.
aqui = fileparts(mfilename('fullpath'));
addpath(aqui);
scripts = {'p10c_adpcm_referencia', 'p10b_ganancia_prediccion', 'p10d_comparacion_codecs', 'p10e_memoria_grabacion'};
[~, rutaDatos] = mt417_raiz();
salida = fullfile(rutaDatos, 'main_p10_salida.txt');
if exist(salida, 'file') == 2, delete(salida); end
diary(salida);
estado = cell(numel(scripts), 2);
for i = 1:numel(scripts)
    fprintf('\n==================== %s ====================\n', scripts{i});
    t0 = tic;
    try
        correr(fullfile(aqui, [scripts{i} '.m']));
        estado(i, :) = {'OK', sprintf('%.1f s', toc(t0))};
    catch err
        estado(i, :) = {'FALLO', err.message};
    end
    close all;
end
fprintf('\n==================== RESUMEN P10 ====================\n');
for i = 1:numel(scripts), fprintf('%-28s %-6s %s\n', scripts{i}, estado{i, 1}, estado{i, 2}); end
fprintf('%d/%d correctos. Salida completa en datos/main_p10_salida.txt\n', sum(strcmp(estado(:,1), 'OK')), numel(scripts));
diary off;
end

function correr(ruta)
% Cada script corre en el espacio de trabajo de esta funcion: no pisa las variables del bucle.
run(ruta);
end

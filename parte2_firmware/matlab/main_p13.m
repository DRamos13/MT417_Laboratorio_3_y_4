function main_p13()
%MAIN_P13 MT417 Lab 3-4: ejecuta la parte MATLAB del Problema 13 (wavelets) y resume.
%   Compatible con MATLAB R2021a o superior. Sin toolboxes. Corre desde cualquier carpeta.
%   Usa datos/musica_densa.wav (Parte I). Genera en datos/: figuras p13*.png, resultados p13*.mat y la salida de
%   texto completa en datos/main_p13_salida.txt. El codigo en C equivalente esta en componentes/mt417_wavelet.
%   13(d) y 13(e) usan tambien la Parte I (parte1_mp3, p6b) y el ADPCM del P10. En el ESP32 falta: ciclos por trama
%   (lifting frente a convolucion) y la energia por nivel en vivo.
aqui = fileparts(mfilename('fullpath'));
addpath(aqui);
scripts = {'p13a_plano_tf', 'p13b_dwt_lifting', 'p13c_bandas_niveles', 'p13d_donoho', 'p13e_compresor_wavelet'};
[~, rutaDatos] = mt417_raiz();
salida = fullfile(rutaDatos, 'main_p13_salida.txt');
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
fprintf('\n==================== RESUMEN P13 ====================\n');
for i = 1:numel(scripts), fprintf('%-28s %-6s %s\n', scripts{i}, estado{i, 1}, estado{i, 2}); end
fprintf('%d/%d correctos. Salida completa en datos/main_p13_salida.txt\n', sum(strcmp(estado(:,1), 'OK')), numel(scripts));
diary off;
end

function correr(ruta)
% Cada script corre en el espacio de trabajo de esta funcion: no pisa las variables del bucle.
run(ruta);
end

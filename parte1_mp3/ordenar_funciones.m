%% MT417 - Ordenar funciones/ por problema (se ejecuta UNA vez)
% Autor: Daniel Ramos
% Tras extraer el zip, las funciones quedan en subcarpetas (funciones/P1_..., P2_..., P3_...).
% Este script borra de funciones/ las copias SUELTAS antiguas que ya existen en alguna
% subcarpeta, para que MATLAB no use dos copias. No toca nada mas.
clc; clear;
rutaScript = fileparts(mfilename('fullpath'));
if isempty(rutaScript), rutaScript = pwd; end
carpeta = fullfile(rutaScript, 'funciones');
if ~exist(carpeta, 'dir'), error('No se encuentra %s', carpeta); end
subs = dir(carpeta);  subs = subs([subs.isdir] & ~ismember({subs.name}, {'.','..'}));
nBorrados = 0;
for s = 1:numel(subs)
    L = dir(fullfile(carpeta, subs(s).name, '*.m'));
    for j = 1:numel(L)
        suelto = fullfile(carpeta, L(j).name);
        if exist(suelto, 'file')
            delete(suelto);
            fprintf('Copia suelta eliminada: funciones/%s (queda en %s/)\n', L(j).name, subs(s).name);
            nBorrados = nBorrados + 1;
        end
    end
end
resto = dir(fullfile(carpeta, '*.m'));
fprintf('\nCopias sueltas eliminadas: %d\n', nBorrados);
if isempty(resto)
    fprintf('funciones/ solo contiene subcarpetas por problema. Orden completado.\n');
else
    fprintf('Quedan sueltas en funciones/ (revisar a mano):\n'); fprintf('   %s\n', resto.name);
end

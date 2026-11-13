function p6d_escucha_prueba(oyente)
% P6D_ESCUCHA_PRUEBA  Prueba de escucha MUSHRA simplificada para UN oyente (Problema 6(d)).
% Autor: Daniel Ramos
%   p6d_escucha_prueba('Ana')        (despues de p6d_escucha_preparar)
%   Usar audifonos y un ambiente silencioso. Por fragmento se presentan 6 estimulos (1-6) en orden aleatorio;
%   no se dice cual es cual. Comandos:  0 = referencia abierta, 1..6 = estimulo, s = detener,
%   p = puntuar (0-100 cada uno; 100 = igual a la referencia), q = siguiente fragmento (exige puntuar).
%   Escala: 0-20 mala, 20-40 pobre, 40-60 regular, 60-80 buena, 80-100 excelente.
%   Resultados: datos/resultados/P6_calidad/escucha/resultados/<oyente>.csv. Requiere MATLAB (audioplayer).
if nargin < 1 || isempty(oyente), oyente = input('Nombre u identificador del oyente: ', 's'); end
raiz = fileparts(mfilename('fullpath'));
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/'); end
    raiz = padre;
end
rutaE = fullfile(raiz, 'datos', 'resultados', 'P6_calidad', 'escucha');  rutaR = fullfile(rutaE, 'resultados');
if ~exist(rutaR, 'dir'), mkdir(rutaR); end
S = load(fullfile(rutaE, 'estimulos.mat'));  E = S.E;  cond = S.condiciones;  FS = S.FS;
rng('shuffle');  orden = randperm(numel(E));
archivo = fullfile(rutaR, [regexprep(oyente, '[^A-Za-z0-9_-]', '_') '.csv']);
fid = fopen(archivo, 'w'); fprintf(fid, 'oyente,fragmento,condicion,puntaje\n'); fclose(fid);
fprintf('\nPRUEBA DE ESCUCHA (oyente %s). %d fragmentos.\n', oyente, numel(E));
reprod = [];
for f = orden
    X = E(f).x;  perm = randperm(6);  puntajes = nan(1, 6);
    fprintf('\n--- Fragmento %d de %d ---\n0 = referencia, 1..6 = estimulos, s = detener, p = puntuar, q = siguiente\n', find(orden == f), numel(E));
    while true
        c = strtrim(input('> ', 's'));
        if numel(c) ~= 1, fprintf('Comando no valido.\n'); continue; end
        if ~isempty(reprod) && isplaying(reprod), stop(reprod); end
        if c == 's'
            continue;
        elseif any(c == '0123456')
            k = str2double(c);
            if k == 0, y = X(:, 1); else, y = X(:, perm(k)); end
            reprod = audioplayer(y, FS); play(reprod);
        elseif c == 'p'
            for k = 1:6
                v = NaN;
                while isnan(v) || v < 0 || v > 100, v = str2double(input(sprintf('Puntaje del estimulo %d (0-100): ', k), 's')); end
                puntajes(k) = v;
            end
        elseif c == 'q'
            if any(isnan(puntajes)), fprintf('Primero puntua los 6 estimulos con p.\n'); continue; end
            break;
        end
    end
    fid = fopen(archivo, 'a');
    for k = 1:6, fprintf(fid, '%s,%s,%s,%g\n', oyente, E(f).fragmento, cond{perm(k)}, puntajes(k)); end
    fclose(fid);
end
fprintf('\nGracias. Resultados en %s\n', archivo);
end

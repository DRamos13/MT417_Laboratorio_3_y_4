%% MT417 - Problema 3(b): ventanas de la norma y condicion de transicion (8)
% Autor: Daniel Ramos
% Las cuatro ventanas (ISO/IEC 11172-3; dist10 mdct.c):
%   normal (0): sin(pi/36 (i+1/2)), i = 0..35
%   inicio (1): i=0..17 igual que la normal; 18..23 = 1; 24..29 sin(pi/12 (i-18+1/2)); 30..35 = 0
%   corta  (2): sin(pi/12 (i+1/2)), i = 0..11 (tres por bloque, desplazadas 6 muestras)
%   parada (3): i=0..5 = 0; 6..11 sin(pi/12 (i-6+1/2)); 12..17 = 1; 18..35 igual que la normal
% La condicion (8) se evalua en el solapamiento de 18 muestras entre la cola (2a mitad) del
% bloque anterior y la cabeza (1a mitad) del siguiente. Para el bloque corto se usan su cola y
% su cabeza "efectivas", las que ve un bloque largo vecino:
%   cabeza = [0 x6, sin(pi/12 (j+1/2)), j=0..5, 1 x6]    cola = [1 x6, sin(pi/12 (j+1/2)), j=6..11, 0 x6]
% En el tramo de 6 muestras donde se solapan dos ventanas cortas se cumple w^2 + w^2 = 1
% (se comprueba aparte, con N = 6), por eso su suma vale 1 y se representa como un 1.
% Secuencias legales: 0->0, 0->1, 1->2, 2->2, 2->3, 3->0, 3->1 (la maquina de estados de dist10).
% La pareja inicio -> parada cumple (8) por tener la misma cola/cabeza que inicio -> corta, pero el
% codificador de referencia no la produce; no se afirma si la norma la prohibe.
clc; clear; close all;

rutaScript = fileparts(mfilename('fullpath'));
if isempty(rutaScript), rutaScript = pwd; end
raiz = rutaScript;                      % sube hasta la carpeta que contiene datos/
while ~exist(fullfile(raiz,'datos'),'dir') && ~strcmp(raiz, fileparts(raiz))
    raiz = fileparts(raiz);
end
addpath(genpath(fullfile(raiz,'parte1_mp3','funciones')));   % incluye las subcarpetas por problema
rutaDatos = fullfile(raiz,'datos');
rutaRes   = fullfile(rutaDatos,'resultados','P3_mdct');
if ~exist(rutaRes,'dir'), mkdir(rutaRes); end

W = mt417_ventanas_mdct();
nombre = {'normal','inicio','corta','parada'};

%% 1. Colas y cabezas de 18 muestras para cada tipo
cola = cell(1,4);  cabeza = cell(1,4);
cola{1} = W.t0(19:36);  cabeza{1} = W.t0(1:18);
cola{2} = W.t1(19:36);  cabeza{2} = W.t1(1:18);
cola{4} = W.t3(19:36);  cabeza{4} = W.t3(1:18);
cola{3}   = [ones(6,1); W.t2(7:12); zeros(6,1)];
cabeza{3} = [zeros(6,1); W.t2(1:6); ones(6,1)];

legal = false(4,4);
legal(1,1) = true;  legal(1,2) = true;  legal(2,3) = true;
legal(3,3) = true;  legal(3,4) = true;  legal(4,1) = true;  legal(4,2) = true;

E1 = zeros(4,4);  E2 = zeros(4,4);
for a = 1:4
    for b = 1:4
        [E1(a,b), E2(a,b)] = mt417_cond8(cola{a}, cabeza{b});
    end
end
Emax = max(E1, E2);

fprintf('===== MT417 - PROBLEMA 3(b): CONDICION DE TRANSICION (8) =====\n');
fprintf('Error max de (8) [w^2 + w^2 = 1  y  producto de reflejos], filas = bloque anterior\n');
fprintf('%-8s', ''); fprintf('%12s', nombre{:}); fprintf('\n');
for a = 1:4
    fprintf('%-8s', nombre{a});
    for b = 1:4
        if legal(a,b), marca = ' L'; else, marca = '  '; end
        fprintf('%10.1e%s', Emax(a,b), marca);
    end
    fprintf('\n');
end
fprintf('(L = secuencia legal de la norma)\n');
assert(all(Emax(legal) < 1e-12), 'Una transicion legal incumple (8).');
cumple = Emax < 1e-12;
extra = cumple & ~legal;
fprintf('Las 7 transiciones legales cumplen (8) (error < 1e-12).\n');
fprintf('De las otras %d parejas, %d no cumplen (error >= %.2f)', nnz(~legal), nnz(~legal & ~cumple), ...
    min(Emax(~legal & ~cumple)));
if any(extra(:))
    [fa, fb] = find(extra);
    fprintf('; cumple (8) pero la norma/dist10 no la genera: ');
    for j = 1:numel(fa), fprintf('%s -> %s ', nombre{fa(j)}, nombre{fb(j)}); end
end
fprintf('\n');
assert(nnz(extra) <= 1, 'Mas parejas de las esperadas cumplen (8): revisar.');

%% 2. Solapamiento corta-corta (N = 6) y condicion de Princen-Bradley de cada ventana
[e1cc, e2cc] = mt417_cond8(W.t2(7:12), W.t2(1:6));
fprintf('\nCorta -> corta (N = 6): error (8) = %.1e, %.1e\n', e1cc, e2cc);
assert(max(e1cc,e2cc) < 1e-12);
pb = zeros(1,3);  sim = zeros(1,3);
vent = {W.t0, W.t1, W.t3};
for j = 1:3
    w = vent{j};
    pb(j)  = max(abs(w(1:18).^2 + w(19:36).^2 - 1));      % solo vale para la normal
    sim(j) = max(abs(w - flipud(w)));
end
fprintf('Princen-Bradley (7) de la ventana normal: %.1e;  simetria: %.1e\n', pb(1), sim(1));
fprintf('Inicio y parada NO son simetricas (error %.2f y %.2f): por eso (7) no aplica y hace falta (8).\n', ...
    sim(2), sim(3));

%% 3. Por que existe la ventana de inicio
fprintf('\nSin la ventana de inicio, normal -> corta: error (8) = %.2f (no cumple)\n', Emax(1,3));
fprintf('Con inicio:   normal -> inicio %.1e,  inicio -> corta %.1e (cumplen)\n', Emax(1,2), Emax(2,3));
fprintf('Razon: la cola larga de la ventana normal (seno de 18 muestras) no puede formar par de\n');
fprintf('potencia con la cabeza de la ventana corta (6 muestras de subida, que empieza en 0 y llega a 1\n');
fprintf('solo en 6 muestras); la inicio es una transicion: coincide con la normal en la primera mitad\n');
fprintf('y su cola (1, seno corto, 0) es exactamente la complementaria de la cabeza corta.\n');

%% 4. Figura
fig = figure('Name','P3(b) - ventanas y transiciones','Position',[60 60 1050 780]);
for t = 1:4
    subplot(3,2,t);
    if t == 3
        plot(0:11, W.t2, 'b-o', 'LineWidth', 1.2, 'MarkerSize', 3);
        xlim([-1 36]);
        hold on;
        for l = 1:2
            plot((0:11) + 6*l, W.t2, 'b-o', 'LineWidth', 1.0, 'MarkerSize', 3);
        end
        % las tres ventanas cortas ocupan 6..17, 12..23 y 18..29
        cla;
        for l = 0:2
            plot((0:11) + 6*l + 6, W.t2, 'LineWidth', 1.2); hold on;
        end
    else
        w = [W.t0 W.t1 [] W.t3];
        v = {W.t0, W.t1, [], W.t3};
        plot(0:35, v{t}, 'b', 'LineWidth', 1.3);
    end
    grid on; xlim([0 35]); ylim([-0.05 1.1]);
    xlabel('Indice de muestra i (bloque de 36)'); ylabel('w[i]');
    title(sprintf('Ventana %s (tipo %d)', nombre{t}, t-1));
end
subplot(3,2,[5 6]);
imagesc(log10(max(Emax, 1e-17)));
colormap(gca, flipud(gray)); cb = colorbar; ylabel(cb, 'log_{10} (error de la condicion 8)');
set(gca, 'XTick', 1:4, 'XTickLabel', nombre, 'YTick', 1:4, 'YTickLabel', nombre);
xlabel('Bloque siguiente'); ylabel('Bloque anterior');
title('Condicion (8) por pareja de ventanas (blanco con L = cumple y es legal; negro = no cumple)');
for a = 1:4
    for b = 1:4
        if legal(a,b), text(b, a, 'L', 'HorizontalAlignment','center', 'Color','k', 'FontWeight','bold'); end
    end
end
saveas(fig, fullfile(rutaRes,'p3b_ventanas_transiciones.png'));
save(fullfile(rutaRes,'p3b_resultados.mat'), 'Emax','legal','nombre');
fprintf('\nP3(b) COMPLETADO (falta tu derivacion escrita de (8))\n');

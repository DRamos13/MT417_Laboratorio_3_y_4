%% MT417 - LABORATORIO 3-4 - PROBLEMA 4(f): reserva de bits (P4-5)
% Autor: Daniel Ramos
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
% Compatible con MATLAB R2021a o superior. No usa toolboxes.
%
% La reserva de bits permite que un granulo dificil (ataque, mucha PE) use mas bits que el promedio,
% pagandolos con los bits que sobraron en granulos faciles. Layer III la implementa dejando que los
% datos principales de una trama empiecen antes (main_data_begin, 9 bits: hasta 511 bytes = 4088 bits
% antes de la cabecera). ISO 11172-3, C.1.5.4.2.2; codigo de referencia reservoir.c de dist10.
%
% Archivos nuevos: mt417_reservorio.m (ResvFrameBegin, ResvMaxBits, ResvAdjust, ResvFrameEnd) y
% mt417_longitud_trama.m (padding y bits medios por granulo).
% Referencias: datos/p4_loop_dist10_ref.txt: por granulo (pe, mean_bits, max_bits, resv_antes, resv_max,
% main_data_begin, part2_3_length del lazo) y por trama (bitsPerFrame, mean_bits, part2_3_length final,
% resv_despues, resvDrain) de 3 senales x 4 tasas (64, 96, 128, 192 kbit/s): 2764 tramas, 5528 granulos.
%
% Pruebas:
%   V1  Longitud de trama (padding) y mean_bits en las 2764 tramas
%   V2  Con la PE y el part2_3_length del lazo de dist10 como entrada, el modelo reproduce en TODOS los
%       granulos max_bits, resv_antes, resv_max y main_data_begin, y en todas las tramas el
%       part2_3_length con relleno, resv_despues y resvDrain
%   V3  Invariantes: la reserva nunca pasa de su maximo, es multiplo de 8 al final de cada trama, y se
%       conservan los bits (reserva final = reserva inicial + 2 mean_bits - sum(part2_3_length) + drain)
%   V4  Uso de la reserva: cuantos granulos pasan de mean_bits y cuanto vale la reserva
%   V5  Sin reserva (max_bits = mean_bits) cuantos granulos quedarian cortos de bits
clc; close all; clear;

%% 1. Rutas (sube hasta la carpeta que contiene datos/)
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaAudio = fullfile(raiz, 'datos', 'audio');                                  %#ok<NASGU>
rutaRef = fullfile(raiz, 'datos', 'referencias');
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P4_cuantificacion');
if ~exist(rutaRes, 'dir'), mkdir(rutaRes); end
R = mt417_cargar_ref_loop(rutaRef); G = R.G; F = R.F;
nombreSenal = {'tono_1k', 'transitorios', 'musica_densa'}; tasas = [64 96 128 192];
fprintf('P4(f): reserva de bits\n\n');

%% V1-V3. Simulacion de las 12 secuencias
nFlujos = 12; E = struct('senal', {}, 'tasa', {}, 'pe', {}, 'mean', {}, 'max_bits', {}, 'p23', {}, 'resv_antes', {}, ...
    'resv_despues', {}, 'relleno', {}, 'drain', {}, 'resv_max', {});
mal = struct('bitsPorTrama', 0, 'mean_bits', 0, 'max_bits', 0, 'resv_antes', 0, 'resv_max', 0, 'main_data_begin', 0, ...
    'part2_3_final', 0, 'resv_despues', 0, 'resvDrain', 0, 'invariantes', 0);
nTramas = 0; nGran = 0; e = 0;
for s = 1:3
    for kb = tasas
        jf = find(F.senal == s & F.tasa == kb); [~, o] = sort(F.trama(jf)); jf = jf(o);
        jg = find(G.senal == s & G.tasa == kb); [~, o] = sort(G.g(jg)); jg = jg(o);
        nT = numel(jf); assert(numel(jg) == 2*nT, 'granulos y tramas no concuerdan');
        [bpf, mb] = mt417_longitud_trama(kb, 44100, nT);
        mal.bitsPorTrama = mal.bitsPorTrama + sum(bpf ~= F.bitsPerFrame(jf));
        mal.mean_bits = mal.mean_bits + sum(mb ~= F.mean_bits(jf));
        st = mt417_reservorio('init');
        e = e + 1;
        E(e).senal = s; E(e).tasa = kb; E(e).pe = G.pe(jg); E(e).mean = repmat(mb, 1, 1);
        E(e).max_bits = zeros(2*nT,1); E(e).p23 = G.part2_3_length(jg); E(e).resv_antes = zeros(2*nT,1);
        E(e).resv_despues = zeros(nT,1); E(e).relleno = zeros(nT,1); E(e).drain = zeros(nT,1); E(e).resv_max = zeros(nT,1);
        for t = 1:nT
            st = mt417_reservorio('inicio_trama', st, bpf(t));
            antesTrama = st.size; p23 = zeros(1,2);
            for gr = 0:1
                j = jg(2*(t-1) + gr + 1); k = 2*(t-1) + gr + 1;
                mal.resv_antes = mal.resv_antes + (st.size ~= G.resv_antes(j));
                mal.resv_max = mal.resv_max + (st.max ~= G.resv_max(j));
                mal.main_data_begin = mal.main_data_begin + (antesTrama / 8 ~= G.main_data_begin(j));
                [st, mx] = mt417_reservorio('max_bits', st, G.pe(j), mb(t));
                mal.max_bits = mal.max_bits + (mx ~= G.max_bits(j));
                E(e).resv_antes(k) = G.resv_antes(j); E(e).max_bits(k) = mx;
                p23(gr+1) = G.part2_3_length(j);
                st = mt417_reservorio('ajustar', st, mb(t), p23(gr+1));
            end
            [st, inf_] = mt417_reservorio('fin_trama', st, p23);
            mal.part2_3_final = mal.part2_3_final + sum(inf_.part2_3_length ~= F.part2_3_length(jf(t), :));
            mal.resv_despues = mal.resv_despues + (st.size ~= F.resv_despues(jf(t)));
            mal.resvDrain = mal.resvDrain + (inf_.resvDrain ~= F.resvDrain(jf(t)));
            conserva = (st.size == antesTrama + 2*mb(t) - sum(inf_.part2_3_length) + inf_.resvDrain);
            mal.invariantes = mal.invariantes + ~(conserva && st.size <= st.max && mod(st.size, 8) == 0 && ...
                all(inf_.part2_3_length <= 4095) && inf_.main_data_begin_siguiente == st.size / 8);
            E(e).resv_despues(t) = st.size; E(e).relleno(t) = inf_.relleno; E(e).drain(t) = inf_.resvDrain;
            E(e).resv_max(t) = st.max;
        end
        nTramas = nTramas + nT; nGran = nGran + 2*nT;
    end
end
fprintf('V1  %d tramas: bitsPerFrame distinto en %d, mean_bits distinto en %d\n', nTramas, mal.bitsPorTrama, mal.mean_bits);
assert(mal.bitsPorTrama == 0 && mal.mean_bits == 0, 'V1');
fprintf('V2  %d granulos: max_bits distinto en %d, resv_antes en %d, resv_max en %d, main_data_begin en %d\n', nGran, ...
    mal.max_bits, mal.resv_antes, mal.resv_max, mal.main_data_begin);
fprintf('    %d tramas: part2_3_length con relleno distinto en %d, resv_despues en %d, resvDrain en %d\n', nTramas, ...
    mal.part2_3_final, mal.resv_despues, mal.resvDrain);
assert(mal.max_bits + mal.resv_antes + mal.resv_max + mal.main_data_begin + mal.part2_3_final + mal.resv_despues + mal.resvDrain == 0, 'V2');
fprintf('V3  Invariantes (reserva <= maximo, multiplo de 8, conservacion de bits, part2_3_length <= 4095): %d violaciones en %d tramas\n\n', ...
    mal.invariantes, nTramas);
assert(mal.invariantes == 0, 'V3');

%% V4-V5. Uso de la reserva
fprintf('V4  Por flujo: %% de granulos con part2_3_length > mean_bits | reserva media y maxima al empezar una trama (bits) | max_bits maximo | tramas con relleno | drain\n');
tab = zeros(nFlujos, 6);
for e = 1:nFlujos
    X = E(e); mbG = repelem(X.mean, 2);
    pasa = X.p23 > mbG;
    rIni = X.resv_antes(1:2:end);                         % al empezar cada trama (granulo 0); ver nota de las figuras
    tab(e,:) = [100*mean(pasa), mean(rIni), max(rIni), max(X.max_bits), sum(X.relleno > 0), sum(X.drain)];
    fprintf('    %-13s %3d kbit/s: %5.1f %% | %6.0f  %5d | %4d | %3d de %3d | %d\n', nombreSenal{X.senal}, X.tasa, tab(e,1), ...
        tab(e,2), tab(e,3), tab(e,4), tab(e,5), numel(X.relleno), tab(e,6));
end
sinRes = sum(arrayfun(@(X) sum(X.p23 > repelem(X.mean, 2)), E)) / nGran * 100;
fprintf('V5  Sin reserva (max_bits = mean_bits) %.1f %% de los granulos necesitarian mas bits de los que tendrian\n', sinRes);
fprintf('    (aproximacion: part2_3_length > mean_bits en el lazo CON reserva)\n');

%% Figuras
% Figura 1 (lo que pide 4(f)): ocupacion de la reserva TRAMA A TRAMA junto con la PE.
% Se grafica la reserva al empezar cada trama (granulo 0), que es la que limita main_data_begin (<= 511 bytes).
% Dentro de una trama la reserva puede superar ese maximo de forma transitoria: despues del granulo 0 ya se
% sumo su mean_bits (si gasto poco, p. ej. en silencio) y el relleno de fin de trama la recorta a resv_max.
% Por eso aqui NO se grafica el valor por granulo junto al maximo: mezclaria un valor interno con un limite de trama.
c = [0 0.447 0.741; 0.85 0.325 0.098; 0.466 0.674 0.188];
fig1 = figure('Name', 'P4f reserva', 'Position', [60 60 1150 780]);
idx128 = find([E.tasa] == 128);
for k = 1:3
    X = E(idx128(k)); nT = numel(X.resv_max);
    peTrama = max(reshape(X.pe, 2, nT), [], 1);          % PE de la trama = la mayor de sus dos granulos
    subplot(3,1,k);
    yyaxis left;
    plot(0:nT-1, X.resv_antes(1:2:end), '-', 'Color', c(1,:)); hold on;
    plot(0:nT-1, X.resv_max, '--', 'Color', c(1,:));
    ylabel('Reserva (bits)'); ylim([0 4500]);
    yyaxis right;
    plot(0:nT-1, peTrama, '-', 'Color', c(2,:));
    plot([0 nT-1], [1800 1800], ':', 'Color', c(2,:));
    ylabel('PE');
    grid on; title(sprintf('%s, 128 kbit/s', strrep(nombreSenal{X.senal}, '_', '\_')));
    if k == 1
        legend('reserva al empezar la trama', 'maximo permitido (main\_data\_begin)', 'PE de la trama', ...
               'PE = 1800 (umbral de bloque corto)', 'Location', 'northeast');
    end
    if k == 3, xlabel('Trama'); end
end
mt417_p4_sgtitle(fig1, 'P4(f): estado de la reserva de bits en el tiempo');
saveas(fig1, fullfile(rutaRes, 'p4f_reserva_tiempo.png'));

fig2 = figure('Name', 'P4f max_bits', 'Position', [60 60 1150 460]);
subplot(1,2,1); hold on;
for k = 1:3
    X = E(idx128(k)); plot(X.pe, X.max_bits, '.', 'Color', c(k,:));
end
pe = linspace(0, 12000, 400); plot(pe, min(3.1*pe, 4095), 'k:');
plot([0 12000], [1588 1588], '--', 'Color', [0.5 0.5 0.5]); plot([0 12000], [4095 4095], '--', 'Color', [0.5 0.5 0.5]);
grid on; xlabel('Entropia perceptual PE'); ylabel('max\_bits del granulo'); title('max\_bits frente a la PE (128 kbit/s)');
legend([strrep(nombreSenal, '_', '\_'), {'3.1 PE', 'mean\_bits = 1588', 'tope 4095'}], 'Location', 'southeast');
subplot(1,2,2); hold on;
for k = 1:3
    X = E(idx128(k)); plot(X.resv_antes, X.p23 - repelem(X.mean, 2), '.', 'Color', c(k,:));
end
plot([0 4088], [0 0], 'k:'); grid on;
xlabel('Reserva al empezar el granulo (bits)'); ylabel('part2\_3\_length - mean\_bits (bits)');
title('Granulos que piden prestado (> 0) o aportan (< 0)');
mt417_p4_sgtitle(fig2, 'P4(f): asignacion de bits por granulo');
saveas(fig2, fullfile(rutaRes, 'p4f_max_bits_pe.png'));

save(fullfile(rutaRes, 'p4f_resultados.mat'), 'E', 'mal', 'tab', 'nTramas', 'nGran');
fprintf('\nGuardado en datos/resultados/P4_cuantificacion/: p4f_resultados.mat, p4f_reserva_tiempo.png, p4f_max_bits_pe.png\n');

%% Para sustentar
% - Un frame tiene tamano fijo (a CBR) pero la codificacion de cada granulo es variable: la reserva presta
%   los bits sobrantes de granulos sencillos a los complejos (ataques). Sin ella, un transitorio se
%   quedaria sin bits justo donde mas hacen falta (pre-eco).
% - main_data_begin (9 bits) es cuantos bytes ANTES de la cabecera de la trama empieza su main_data, por lo que
%   la reserva maxima es 511 bytes = 4088 bits, tambien limitada por 7680 - bitsPorTrama (el bufer del
%   decodificador es de 7680 bits, ISO C.1.5.4.2.2).
% - max_bits = mean_bits + parte de la reserva: se da hasta 3.1 PE - mean_bits (pero no mas de 60 % de la reserva)
%   si el granulo lo "pide" por su PE, y todo el exceso sobre el 80 % del maximo para no desbordar.
% - Al final de cada trama la reserva se recorta a su maximo y se alinea a bytes; los bits que sobran se
%   rellenan (stuffing) en el granulo 0 (o se reparten, o van a datos auxiliares: resvDrain).
% - Por que no cabe mas: la tasa media sigue siendo la del canal; la reserva solo redistribuye en el tiempo.



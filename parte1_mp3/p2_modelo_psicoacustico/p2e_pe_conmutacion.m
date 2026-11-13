%% MT417 - Problema 2(e): entropia perceptual y maquina de estados de ventanas
% Autor: Daniel Ramos
% Calcula la PE de cada granulo (ec. (5)) y decide el tipo de ventana con el umbral
% PE > 1800. Pruebas: (1) la maquina de estados con una secuencia de PE conocida;
% (2) tono de 1 kHz, ruido blanco y rafagas sinteticas (ataques sobre ruido tenue).
% Las castanuelas reales se usaran en 2(f) cuando se tenga transitorios.wav.
clc; clear; close all;

rutaScript = fileparts(mfilename('fullpath'));
if isempty(rutaScript), rutaScript = pwd; end
raiz = rutaScript;                      % sube hasta la carpeta que contiene datos/
while ~exist(fullfile(raiz,'datos'),'dir') && ~strcmp(raiz, fileparts(raiz))
    raiz = fileparts(raiz);
end
addpath(genpath(fullfile(raiz,'parte1_mp3','funciones')));   % incluye las subcarpetas por problema
rutaDatos = fullfile(raiz,'datos');
rutaAudio = fullfile(rutaDatos,'audio');
rutaRef   = fullfile(rutaDatos,'referencias');
rutaRes   = fullfile(rutaDatos,'resultados','P2_modelo_psicoacustico');
if ~exist(rutaRes,'dir'), mkdir(rutaRes); end

P = mt417_cargar_psy_data(rutaRef);
fs = 44100;  escala = 32768;  umbralPE = 1800;
nombresTipo = {'larga','inicio','corta','parada'};

%% (1) Maquina de estados con una secuencia de PE conocida
peSeq = [0 0 3000 3000 0 0 0];
esperado = [0 0 1 2 2 3 0];
tipoOld = 0;  usado = zeros(size(peSeq));
for g = 1:numel(peSeq)
    [usado(g), tipoOld] = mt417_conmutacion(peSeq(g), tipoOld, umbralPE);
end
assert(isequal(usado, esperado), 'La maquina de estados no sigue la secuencia esperada.');
fprintf('===== MT417 - PROBLEMA 2(e): PE Y CONMUTACION =====\n');
fprintf('Maquina de estados, PE = [%s] -> tipos usados = [%s]\n', ...
    num2str(peSeq), num2str(usado));
fprintf('   (0 larga, 1 inicio, 2 corta, 3 parada): un ataque produce inicio, corta, ..., parada\n\n');

%% (2) Senales de prueba
[x1k, fsx] = audioread(fullfile(rutaAudio,'tono_1k.wav'));
assert(fsx == fs && size(x1k,2) == 1);
nGr = 60;
N = nGr*576 + 768;
x1k = x1k(1:N) * escala;
rng(417);
xR = 0.1*escala*randn(N,1);
% Rafagas: ruido tenue con ataques de ruido fuerte (80 ms) cada 12 granulos
xB = 0.001*escala*randn(N,1);
ataques = (10:14:nGr-4)*576 + 768;
for a = ataques
    L = round(0.04*fs);
    xB(a+(1:L)) = 0.5*escala*randn(L,1) .* exp(-(0:L-1)'/(0.01*fs));
end
senales = {x1k, xR, xB};  nombres = {'Tono 1 kHz','Ruido blanco','Rafagas (ataques)'};

pe = zeros(nGr,3);  peD = zeros(nGr,3);  tipo = zeros(nGr,3);
for s = 1:3
    savebuf = zeros(1344,1);  stC = [];  stU = [];  tipoOld = 0;
    for g = 1:nGr
        savebuf(1:768)    = savebuf(577:1344);
        savebuf(769:1344) = senales{s}((g-1)*576 + (1:576));
        [cw, info, stC] = mt417_impredictibilidad(savebuf, stC, 'dist10');
        T = mt417_tonalidad(info.energia, cw, P);
        [U, stU] = mt417_umbral(T, P, stU);
        [pe(g,s), peD(g,s)] = mt417_pe(T.eb, U.thr, P);
        [tipo(g,s), tipoOld] = mt417_conmutacion(pe(g,s), tipoOld, umbralPE);
    end
end

fprintf('%-18s %8s %8s %8s | %6s %7s %6s %7s\n', 'Senal', 'PE med', 'PE min', 'PE max', ...
    'larga', 'inicio', 'corta', 'parada');
for s = 1:3
    gg = 8:nGr;                                  % se omite el arranque desde silencio (granulos 1-7)
    fprintf('%-18s %8.0f %8.0f %8.0f | %6d %7d %6d %7d\n', nombres{s}, ...
        mean(pe(gg,s)), min(pe(gg,s)), max(pe(gg,s)), ...
        sum(tipo(gg,s)==0), sum(tipo(gg,s)==1), sum(tipo(gg,s)==2), sum(tipo(gg,s)==3));
end
dif = sum(sum((pe(8:end,:) >= umbralPE) ~= (peD(8:end,:) >= umbralPE)));
fprintf('\nDecisiones distintas entre PE con numlines largo y PE como dist10: %d de %d\n', ...
    dif, 3*(nGr-7));
nIni = sum(tipo(8:end,3) == 1);
fprintf('Rafagas: %d ataques sinteticos -> %d bloques de inicio\n', numel(ataques), nIni);
fprintf('Arranque desde silencio (granulos 1-7): PE tono = %.0f, ruido = %.0f en el granulo 1 (es un ataque real)\n', pe(1,1), pe(1,2));
assert(all(tipo(8:end,1) == 0) && all(tipo(8:end,2) == 0), ...
       'Tono y ruido estacionarios no deben conmutar.');
assert(nIni >= 1, 'Los ataques deben producir bloques de inicio.');

%% Figura
fig = figure('Name','P2(e) - PE y tipos de bloque','Position',[60 60 1000 700]);
g = 1:nGr;
subplot(2,1,1);
semilogy(g, max(pe(:,1),1), 'b-'); hold on;
semilogy(g, max(pe(:,2),1), 'Color', [0.5 0.5 0.5]);
semilogy(g, max(pe(:,3),1), 'r-o', 'MarkerSize', 3);
semilogy([1 nGr], [umbralPE umbralPE], 'k--');
grid on; xlim([1 nGr]);
xlabel('Granulo'); ylabel('PE (escala logaritmica)');
title('Entropia perceptual por granulo');
legend({'Tono 1 kHz','Ruido blanco','Rafagas','Umbral 1800'}, 'Location','east');
subplot(2,1,2);
stairs(g, tipo(:,3), 'r', 'LineWidth', 1.2);
grid on; xlim([1 nGr]); ylim([-0.3 3.3]);
yticks(0:3); yticklabels(nombresTipo);
xlabel('Granulo'); ylabel('Tipo de ventana usado');
title('Rafagas: tipo de ventana decidido por la maquina de estados');
saveas(fig, fullfile(rutaRes,'p2e_pe_conmutacion.png'));
save(fullfile(rutaRes,'p2e_resultados.mat'), 'pe','peD','tipo','nombres','umbralPE');
fprintf('\nP2(e) COMPLETADO\n');

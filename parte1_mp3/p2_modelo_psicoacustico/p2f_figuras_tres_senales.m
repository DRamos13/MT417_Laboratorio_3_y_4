%% MT417 - Problema 2(f): figuras para las tres senales de prueba
% Autor: Daniel Ramos
% Senales: tono de 1 kHz con ruido bajo, musica densa (rock) y transitorios (castanuelas).
% Figuras pedidas por el enunciado:
%   (1) en un mismo granulo: espectro, umbral de enmascaramiento y umbral en silencio
%   (2) indice de tonalidad por particion
%   (3) evolucion temporal de la PE con los tipos de bloque decididos superpuestos
% Nota de escala: eb, thr y qthr estan en la escala interna de dist10 (no en dB SPL);
% qthr es la version de Tq que usa el codificador. Tq de Terhardt (dB SPL) se compara
% solo en forma (ver al final), porque el codigo no define una calibracion de nivel.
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
fs = 44100;  escala = 32768;  umbralPE = 1800;  gIni = 8;   % se omite el arranque
nB = numel(P.largo.numlines);
fPart = ((P.largo.ini + P.largo.fin)/2 - 1) * fs/1024;
fLin  = (0:512)' * fs/1024;

archivos = {'tono_1k.wav','musica_densa.wav','transitorios.wav'};
nombres  = {'Tono 1 kHz','Musica densa','Transitorios'};
for k = 1:3
    if ~exist(fullfile(rutaAudio,archivos{k}),'file')
        error('Falta datos/audio/%s', archivos{k});
    end
end

%% 1. Analisis de cada senal
R = cell(1,3);  dur = zeros(1,3);
for k = 1:3
    [x, fsx] = audioread(fullfile(rutaAudio,archivos{k}));
    assert(fsx == fs && size(x,2) == 1, '%s debe ser mono a 44.1 kHz.', archivos{k});
    dur(k) = numel(x)/fs;
    R{k} = mt417_analizar_senal(x*escala, P, umbralPE);
    R{k}.x = x;
end

%% 2. Granulo representativo de cada senal
gSel = zeros(1,3);
gSel(1) = round(numel(R{1}.pe)/2);
gSel(2) = round(numel(R{2}.pe)/2);
[~, i3] = max(R{3}.pe(gIni:end));  gSel(3) = gIni + i3 - 1;   % el mayor ataque

%% 3. Resultados en consola
fprintf('===== MT417 - PROBLEMA 2(f): TRES SENALES DE PRUEBA =====\n');
fprintf('%-14s %6s %7s | %7s %7s %7s | %6s | %5s %6s %5s %6s\n', 'Senal', 'dur(s)', 'granul.', ...
    'PE med', 'PE mdn', 'PE max', '%>1800', 'larga', 'inicio', 'corta', 'parada');
for k = 1:3
    g = gIni:numel(R{k}.pe);  pe = R{k}.pe(g);  tp = R{k}.tipo(g);
    fprintf('%-14s %6.1f %7d | %7.0f %7.0f %7.0f | %6.1f | %5d %6d %5d %6d\n', nombres{k}, dur(k), ...
        numel(R{k}.pe), mean(pe), median(pe), max(pe), 100*mean(pe >= umbralPE), ...
        sum(tp==0), sum(tp==1), sum(tp==2), sum(tp==3));
end
fprintf('(estadisticas desde el granulo %d; antes de eso el banco aun arranca desde silencio)\n', gIni);
fprintf('\nGranulos mostrados en las figuras 1 y 2: tono %d, musica %d, transitorios %d (mayor PE)\n', ...
    gSel(1), gSel(2), gSel(3));
for k = 1:3
    fprintf('  %-14s granulo %4d (t = %.3f s): PE = %.0f, tonalidad media tb = %.2f\n', nombres{k}, ...
        gSel(k), (gSel(k)-1)*576/fs, R{k}.pe(gSel(k)), mean(R{k}.tbb(2:end, gSel(k))));
end

% Referencia: golpes de castanuela por deteccion simple de envolvente
x3 = abs(R{3}.x);  w = round(0.01*fs);
env = filter(ones(w,1)/w, 1, x3);
umb = 0.1*max(env);
cruce = find(env(2:end) > umb & env(1:end-1) <= umb);
golpes = cruce(diff([-Inf; cruce]) > 0.1*fs);                % separacion minima 100 ms
tp3 = R{3}.tipo;
eventos = find(tp3(2:end) == 1 & tp3(1:end-1) ~= 1) + 1;     % nuevos bloques de inicio
eventos = eventos(eventos > gIni);
fprintf('\nTransitorios: %d golpes (envolvente, referencia aproximada) vs %d bloques de inicio\n', ...
    numel(golpes), numel(eventos));

%% 4. Forma de Tq (Terhardt, dB SPL) frente a q_thr del codificador
fk = max(fPart,20)/1000;
TqPart = 3.64*fk.^-0.8 - 6.5*exp(-0.6*(fk-3.3).^2) + 1e-3*fk.^4;
q = 10*log10(P.largo.qthr(:));
dd = q(5:55) - TqPart(5:55);
fprintf('\nq_thr (dist10) - Tq (Terhardt), particiones 5 a 55: media %.1f dB, desv. tipica %.1f dB\n', ...
    mean(dd), std(dd));
fprintf('No es un desplazamiento constante: la escala interna de dist10 no se calibra a dB SPL.\n');

%% 5. Figura 1: espectro, umbral y umbral en silencio en un mismo granulo
fig1 = figure('Name','P2(f) - espectro y umbral','Position',[40 40 1000 850]);
for k = 1:3
    subplot(3,1,k);
    g = gSel(k);
    semilogx(fLin(2:end), 10*log10(R{k}.energia(2:end,g) + eps), 'Color', [0.75 0.75 0.75]); hold on;
    semilogx(fPart(2:end), 10*log10(R{k}.eb(2:end,g) + eps), 'b', 'LineWidth', 1.2);
    semilogx(fPart(2:end), 10*log10(R{k}.thr(2:end,g)), 'r', 'LineWidth', 1.4);
    semilogx(fPart(2:end), 10*log10(P.largo.qthr(2:end)), 'k--');
    grid on; xlim([40 20000]);
    xlabel('Frecuencia (Hz)'); ylabel('Energia (dB, escala interna)');
    title(sprintf('%s, granulo %d (t = %.2f s)', nombres{k}, g, (g-1)*576/fs));
    if k == 1
        legend({'Espectro (FFT 1024)','Energia por particion e_b','Umbral de enmascaramiento thr', ...
                'Umbral en silencio q_{thr}'}, 'Location','northeast');
    end
end
saveas(fig1, fullfile(rutaRes,'p2f_espectro_umbral.png'));

%% 6. Figura 2: tonalidad por particion
fig2 = figure('Name','P2(f) - tonalidad','Position',[60 60 1000 500]);
col = [0 0.45 0.74; 0.85 0.33 0.1; 0.47 0.67 0.19];
for k = 1:3
    semilogx(fPart(2:end), R{k}.tbb(2:end, gSel(k)), '-o', 'Color', col(k,:), ...
        'MarkerSize', 3, 'LineWidth', 1.1); hold on;
end
grid on; xlim([40 20000]); ylim([-0.05 1.05]);
xlabel('Frecuencia central de la particion (Hz)');
ylabel('Indice de tonalidad t_b (0 = ruido, 1 = tono)');
title('Indice de tonalidad por particion (granulo mostrado en la Figura 1)');
legend(nombres, 'Location','southwest');
saveas(fig2, fullfile(rutaRes,'p2f_tonalidad.png'));

%% 7. Figura 3: PE en el tiempo con los tipos de bloque superpuestos
fig3 = figure('Name','P2(f) - PE y bloques','Position',[80 80 1000 850]);
cTipo = [0 0.6 0; 0.85 0 0; 0.7 0 0.7];  nTipo = {'inicio','corta','parada'};
for k = 1:3
    subplot(3,1,k);
    ng = numel(R{k}.pe);  t = ((1:ng)-1)*576/fs;
    semilogy(t, max(R{k}.pe,1), 'Color', [0.35 0.35 0.35]); hold on;
    h = zeros(1,3);
    for j = 1:3
        m = R{k}.tipo == j;
        h(j) = semilogy(t(m), max(R{k}.pe(m),1), 'o', 'MarkerFaceColor', cTipo(j,:), ...
            'MarkerEdgeColor', 'none', 'MarkerSize', 5);
    end
    hu = semilogy([0 t(end)], [umbralPE umbralPE], 'k--');
    grid on; xlim([0 t(end)]);
    xlabel('Tiempo (s)'); ylabel('PE (escala log.)');
    title(sprintf('%s: PE por granulo y tipo de bloque decidido', nombres{k}));
    if k == 1
        legend([h hu], [nTipo {'PE = 1800'}], 'Location','northeast');
    end
end
saveas(fig3, fullfile(rutaRes,'p2f_pe_bloques.png'));

pe = cellfun(@(r) r.pe, R, 'UniformOutput', false);
tipo = cellfun(@(r) r.tipo, R, 'UniformOutput', false);
save(fullfile(rutaRes,'p2f_resultados.mat'), 'pe','tipo','gSel','nombres','umbralPE','fPart','golpes');
fprintf('\nP2(f) COMPLETADO\n');

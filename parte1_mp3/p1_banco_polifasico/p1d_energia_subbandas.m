%% MT417 - Laboratorio 3-4 - Problema 1(d)
% Autor: Daniel Ramos
% Energia por subbanda para tonos de 1 kHz, 5 kHz, 10.5 kHz y su suma,
% usando el banco de analisis con la ventana ISO C[i] validada (p1b0_validar_ventana_iso).
% Compatible con MATLAB R2021a o superior. No usa toolboxes.
%
% Que se mide:
%   - subbanda donde se concentra la energia (debe ser floor(f0/B))
%   - fuga hacia las subbandas adyacentes y fuga total, en dB
%   - comparacion MEDICION vs PREDICCION TEORICA: para un tono de
%     frecuencia f0, la energia de la subbanda m es proporcional a
%     |H_m(f0)|^2 (el diezmado no cambia la potencia media de una
%     sinusoide). |H_m(f0)| se calcula con la DTFT exacta en f0.
%
% Senales: datos/audio/tono_1k.wav, tono_5k.wav, tono_10500.wav, tonos_3.wav
% (generadas por p0_preparacion.m; tono_1k incluye ruido de fondo bajo).

clc; clear; close all;

%% 1. Rutas y ventana validada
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
rutaRes   = fullfile(rutaDatos,'resultados','P1_banco_polifasico');
if ~exist(rutaRes,'dir'), mkdir(rutaRes); end

archivoVal = fullfile(rutaRes,'mpeg_C512_validacion.mat');
if ~exist(archivoVal,'file')
    error('Falta datos/resultados/P1_banco_polifasico/mpeg_C512_validacion.mat. Ejecute p1b0_validar_ventana_iso.m.');
end
V = load(archivoVal,'C');
C = V.C(:);

fs = 44100;
B  = fs/64;                         % ancho de subbanda, 689.0625 Hz
n  = (0:511)';
h  = C .* (-1).^floor(n/64);        % prototipo (Problema 1(a))

senales = struct( ...
    'archivo', {'tono_1k.wav','tono_5k.wav','tono_10500.wav','tonos_3.wav'}, ...
    'f0',      {1000, 5000, 10500, [1000 5000 10500]}, ...
    'titulo',  {'Tono 1 kHz','Tono 5 kHz','Tono 10.5 kHz','Suma de los tres tonos'});

%% 2. Analisis de cada senal
nS = numel(senales);
Emed  = zeros(32,nS);   % energia medida por subbanda (dB rel. al total)
Epred = zeros(32,nS);   % energia predicha |H_m(f0)|^2 (dB rel. al total)
for s = 1:nS
    ruta = fullfile(rutaAudio,senales(s).archivo);
    if ~exist(ruta,'file')
        error('Falta datos/audio/%s. Ejecute p0_preparacion.m.', senales(s).archivo);
    end
    [x, fsx] = audioread(ruta);
    assert(fsx == fs && size(x,2) == 1, 'Se requiere WAV mono a 44.1 kHz.');

    % Entramado con relleno (no se pierden muestras finales)
    nTramas = ceil(numel(x)/1152);
    x = [x; zeros(nTramas*1152 - numel(x),1)];
    S = zeros(18,32,2*nTramas);
    estado = [];
    g = 0;
    for fr = 1:nTramas
        for gr = 1:2
            g = g + 1;
            ini = (fr-1)*1152 + (gr-1)*576 + 1;
            [S(:,:,g), estado] = mt417_polyphase_analysis(x(ini:ini+575), C, estado);
        end
    end

    % Se descartan la 1a trama (la FIFO de 512 muestras aun se llena) y las
    % 2 ultimas (contienen el relleno de ceros y la cola del filtro).
    util = 3:(2*nTramas-4);
    E = squeeze(sum(sum(S(:,:,util).^2,1),3));   % 1 x 32
    E = E(:);
    Emed(:,s) = 10*log10(E/sum(E) + 1e-30);

    % Prediccion: suma de |H_m(f0)|^2 de cada tono (amplitudes iguales)
    P = zeros(32,1);
    for f0 = senales(s).f0
        w = 2*pi*f0/fs;
        for m = 0:31
            hm = h .* cos((2*m+1)*(n-16)*pi/64);
            P(m+1) = P(m+1) + abs(sum(hm .* exp(-1i*w*n)))^2;
        end
    end
    Epred(:,s) = 10*log10(P/sum(P));
end

%% 3. Concentracion y fuga
fprintf('===== MT417 - PROBLEMA 1(d): ENERGIA POR SUBBANDA (banco ISO) =====\n');
fprintf('B = fs/64 = %.4f Hz; subbanda esperada = floor(f0/B)\n\n', B);
fprintf('%-10s %6s %6s %10s %12s %12s %12s\n', 'Tono', 'm esp', 'm med', ...
    'Dist. (Hz)', 'Fuga ady.', 'Fuga total', '|Med-Pred|');
resumen = zeros(3,6);
for s = 1:3
    f0 = senales(s).f0;
    mEsp = floor(f0/B);
    [~, iMax] = max(Emed(:,s));
    mMed = iMax - 1;
    assert(mMed == mEsp, 'La energia de %g Hz no cae en la subbanda %d.', f0, mEsp);

    Elin = 10.^(Emed(:,s)/10);
    ady = [mEsp-1, mEsp+1];
    ady = ady(ady >= 0 & ady <= 31);
    fugaAdy   = 10*log10(sum(Elin(ady+1)) / Elin(mEsp+1));
    fugaTotal = 10*log10((sum(Elin) - Elin(mEsp+1)) / Elin(mEsp+1));
    distBorde = min(f0 - mEsp*B, (mEsp+1)*B - f0);   % a la frontera mas cercana

    % Validacion medicion vs teoria en las subbandas relevantes
    % (por debajo de ~-80 dB domina el piso de ruido/cuantizacion del WAV)
    relevantes = Epred(:,s) > -60;
    difMax = max(abs(Emed(relevantes,s) - Epred(relevantes,s)));
    assert(difMax < 0.5, 'Medicion y prediccion difieren %.2f dB.', difMax);

    fprintf('%-10s %6d %6d %10.1f %9.2f dB %9.2f dB %9.3f dB\n', ...
        sprintf('%g Hz',f0), mEsp, mMed, distBorde, fugaAdy, fugaTotal, difMax);
    resumen(s,:) = [f0 mEsp distBorde fugaAdy fugaTotal difMax];
end

% Suma de tonos: las tres subbandas dominantes deben ser 1, 7 y 15
[~, orden] = sort(Emed(:,4), 'descend');
top3 = sort(orden(1:3)' - 1);
assert(isequal(top3, [1 7 15]), 'La suma de tonos no domina en 1, 7 y 15.');
relevantes = Epred(:,4) > -60;
difMax4 = max(abs(Emed(relevantes,4) - Epred(relevantes,4)));
assert(difMax4 < 0.5, 'Suma de tonos: medicion y prediccion difieren.');
fprintf('%-10s  subbandas dominantes: %d, %d, %d  (%.2f / %.2f / %.2f dB); |Med-Pred| = %.3f dB\n', ...
    'Suma', top3, Emed(top3(1)+1,4), Emed(top3(2)+1,4), Emed(top3(3)+1,4), difMax4);
fprintf('\nPiso de las subbandas lejanas (mediana): %.1f / %.1f / %.1f / %.1f dB\n', ...
    median(Emed(:,1)), median(Emed(:,2)), median(Emed(:,3)), median(Emed(:,4)));
fprintf('(lo fija el ruido de fondo de tono_1k y la cuantizacion de 16 bits,\n');
fprintf(' no el banco, cuyo rechazo es de unos -95 dB segun 1(c)).\n');

%% 4. Figura
fig = figure('Name','MT417 - P1(d) energia por subbanda','Position',[60 60 1150 720]);
for s = 1:nS
    subplot(2,2,s);
    b = bar(0:31, Emed(:,s), 'BaseValue', -120, 'FaceColor', [0.30 0.45 0.80]);
    hold on;
    p = plot(0:31, Epred(:,s), 'ro', 'MarkerSize', 4, 'MarkerFaceColor', 'r');
    grid on; xlim([-0.7 31.7]); ylim([-120 5]);
    xlabel('Indice de subbanda m');
    ylabel('Energia relativa al total (dB)');
    title(sprintf('%s: energia por subbanda', senales(s).titulo));
    % Leyenda arriba a la derecha: zona vacia (los picos estan en m <= 15).
    legend([b p], {'Medida (WAV, banco ISO)', 'Predicha |H_m(f_0)|^2'}, ...
        'Location', 'northeast');
end

saveas(fig, fullfile(rutaRes,'p1d_energia_subbandas.png'));
save(fullfile(rutaRes,'p1d_resultados.mat'), 'Emed','Epred','resumen', ...
    'difMax4','B','fs');

fprintf('\nInterpretacion: la fuga crece cuanto mas cerca esta el tono de una\n');
fprintf('frontera k*B, porque entra en la zona de transicion del prototipo.\n');
fprintf('\nPROBLEMA 1(d): MEDICIONES COMPLETADAS\n');

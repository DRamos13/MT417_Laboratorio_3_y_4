%% MT417 - Preparacion del 3(f): cadena completa con conmutacion de ventanas por PE
% Autor: Daniel Ramos
% Une los Problemas 1, 2 y 3: polifasico -> tipo de ventana por PE (maquina de estados de
% 2(e)) -> MDCT -> mariposas -> (sin cuantificar) -> mariposas inversas -> IMDCT -> sintesis.
% (1) Sin cuantificar la cadena reconstruye (retardo 481 + 576) con cualquier secuencia legal.
% (2) EXPERIMENTO ILUSTRATIVO (NO es el 3(f) del enunciado): cuantificador uniforme con el
%     MISMO paso en el dominio ortonormal para bloques largos solos y para la conmutacion
%     adaptativa, de modo que el ruido total sea comparable; se mide la energia del error en
%     los 10 ms previos a cada ataque. El 3(f) real exige 64 kbit/s y por tanto el lazo de
%     cuantificacion y la codificacion de los Problemas 4 y 5.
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
rutaRes   = fullfile(rutaDatos,'resultados','P3_mdct');
if ~exist(rutaRes,'dir'), mkdir(rutaRes); end
fs = 44100;  escala = 32768;  retardo = 481 + 576;

P = mt417_cargar_psy_data(rutaRef);
V = load(fullfile(rutaRes,'..','P1_banco_polifasico','mpeg_C512_validacion.mat'), 'C', 'D');
C = V.C(:);  D = V.D(:);

archivos = {'transitorios.wav','musica_densa.wav'};
nombres  = {'Transitorios','Musica densa'};
legalSig = false(4,4);                       % filas = tipo anterior (1..4 = tipos 0..3)
legalSig(1,[1 2]) = true;  legalSig(2,3) = true;  legalSig(3,[3 4]) = true;  legalSig(4,[1 2]) = true;
fprintf('===== MT417 - CADENA COMPLETA CON CONMUTACION POR PE =====\n');
res = struct();

for k = 1:2
    [x, fsx] = audioread(fullfile(rutaAudio, archivos{k}));
    assert(fsx == fs && size(x,2) == 1);
    nG = floor((numel(x) - 768)/576) + 1;
    nG = nG - 2;                                   % margen para el retardo
    x = x(1:nG*576);
    Rp = mt417_analizar_senal([x; zeros(768,1)]*escala, P, 1800);  % PE y tipos (dist10)
    tipos = Rp.tipo(1:nG);
    % legalidad de la secuencia de tipos
    for g = 2:nG
        assert(legalSig(tipos(g-1)+1, tipos(g)+1), 'Secuencia ilegal en el granulo %d', g);
    end

    % Analisis una sola vez
    S4 = zeros(18,32,nG);  estA = [];
    for g = 1:nG
        [S4(:,:,g), estA] = mt417_polyphase_analysis(x((g-1)*576+(1:576)), C, estA);
    end

    % Escala de paso: 10 % del rms de los coeficientes ortonormales del modo "solo largas"
    stM = [];  suma = 0;
    for g = 1:nG
        [xr, stM] = mt417_mdct_hibrida(S4(:,:,g), 0, stM);
        suma = suma + sum(xr(:).^2) * 9;           % ortonormal = sqrt(N/2) * iso, N = 18
    end
    Delta = 0.1 * sqrt(suma / (nG*576));

    modos = {zeros(1,nG), tipos};
    y = cell(1,2);
    for m = 1:2
        for cuant = 0:1
            ym = zeros(nG*576, 1);  stM = [];  stI = [];  estS = [];
            for g = 1:nG
                t = modos{m}(g);
                [xr, stM] = mt417_mdct_hibrida(S4(:,:,g), t, stM);
                xr = mt417_antialias(xr, t, false);
                if cuant
                    if t == 2, paso = Delta*sqrt(2/6); else, paso = Delta*sqrt(2/18); end
                    xr = round(xr/paso) * paso;
                end
                xr = mt417_antialias(xr, t, true);
                [Sr, stI] = mt417_imdct_hibrida(xr, t, stI);
                [ym((g-1)*576+(1:576)), estS] = mt417_polyphase_synthesis(Sr, D, estS);
            end
            if cuant == 0
                n0 = 2000;  n1 = (nG-4)*576;
                e = ym(retardo+(n0:n1)) - x(n0:n1);
                snrPR(k,m) = 10*log10(sum(x(n0:n1).^2)/sum(e.^2)); %#ok<SAGROW>
            else
                y{m} = ym;
            end
        end
    end
    fprintf('\n%s: %d granulos, bloques: larga %d, inicio %d, corta %d, parada %d\n', nombres{k}, nG, ...
        sum(tipos==0), sum(tipos==1), sum(tipos==2), sum(tipos==3));
    fprintf('  SNR sin cuantificar: solo largas %.1f dB, adaptativa %.1f dB (reconstruccion perfecta)\n', ...
        snrPR(k,1), snrPR(k,2));
    assert(all(snrPR(k,:) > 70), 'La cadena no reconstruye.');

    % Error con cuantificacion uniforme
    errL = y{1}(retardo+1:end) - x(1:end-retardo);
    errA = y{2}(retardo+1:end) - x(1:end-retardo);
    nn = (1:numel(errL)).';
    tot = [sum(errL(2000:end-3000).^2) sum(errA(2000:end-3000).^2)];
    fprintf('  Cuantificacion uniforme, mismo paso ortonormal: energia total del error larga %.2e, adaptativa %.2e (%.1f dB)\n', ...
        tot(1), tot(2), 10*log10(tot(1)/tot(2)));

    if k == 1
        % ataques por envolvente (referencia aproximada)
        env = filter(ones(441,1)/441, 1, abs(x));  umb = 0.1*max(env);
        cruce = find(env(2:end) > umb & env(1:end-1) <= umb);
        golpes = cruce(diff([-Inf; cruce]) > 0.1*fs);
        golpes = golpes(golpes > 4000 & golpes < numel(errL) - 2000);
        dif = zeros(numel(golpes),1);
        for q = 1:numel(golpes)
            w = golpes(q) - 441 : golpes(q) - 1;
            dif(q) = 10*log10(sum(errL(w).^2) / sum(errA(w).^2));
        end
        fprintf('  Energia del error en los 10 ms previos a %d ataques: media %.1f dB, mediana %.1f dB (largas / adaptativa)\n', ...
            numel(golpes), mean(dif), median(dif));
        fprintf('  ataques con menos error previo en la adaptativa: %d de %d\n', nnz(dif > 0), numel(dif));
        res.dif = dif;  res.golpes = golpes;  res.errL = errL;  res.errA = errA;  res.x = x;
    end
end

%% Figura: un ataque, error de las dos configuraciones
[~, iq] = max(res.dif);  q0 = res.golpes(iq);
ii = q0 - 1500 : q0 + 700;
fig = figure('Name','P3(f0) - pre-eco ilustrativo','Position',[60 60 1000 700]);
subplot(3,1,1); plot((ii - q0)/fs*1000, res.x(ii), 'k'); grid on;
xlabel('Tiempo respecto del ataque (ms)'); ylabel('Amplitud'); title('Senal original (castanuelas)');
subplot(3,1,2); plot((ii - q0)/fs*1000, res.errL(ii), 'r'); grid on; hold on;
plot([-10 -10], ylim, 'k--'); xlabel('Tiempo respecto del ataque (ms)'); ylabel('Error');
title('Error de cuantificacion con bloques largos solos');
subplot(3,1,3); plot((ii - q0)/fs*1000, res.errA(ii), 'b'); grid on; hold on;
plot([-10 -10], ylim, 'k--'); xlabel('Tiempo respecto del ataque (ms)'); ylabel('Error');
title('Error de cuantificacion con conmutacion adaptativa (mismo paso)');
saveas(fig, fullfile(rutaRes,'p3f0_preeco_ilustrativo.png'));
save(fullfile(rutaRes,'p3f0_resultados.mat'), 'snrPR', 'res');
fprintf('\nP3(f0) COMPLETADO. Recordatorio: el 3(f) real (64 kbit/s) depende de los Problemas 4 y 5.\n');

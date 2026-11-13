%% MT417 - Laboratorio 3-4 - Problema 1(c)
% Autor: Daniel Ramos
% Respuesta en magnitud del prototipo h[n] y de las 32 subbandas del banco
% de analisis MPEG-1 (ventana ISO C[i] validada por p1b0_validar_ventana_iso).
% Compatible con MATLAB R2021a o superior. No usa toolboxes (FFT con
% relleno de ceros en lugar de freqz).
%
% Mediciones pedidas por el PDF:
%   - atenuacion en banda de rechazo (por subbanda)
%   - ancho de transicion del prototipo
%   - solapamiento entre subbandas adyacentes
% Medicion adicional para la discusion pseudo-QMF:
%   - complementariedad de potencia: sum_m |H_m(f)|^2 = constante
%
% Definiciones usadas (B = fs/64 = 689.0625 Hz, ancho de subbanda):
%   Subbanda m: filtro h_m[n] = h[n] cos((2m+1)(n-16)pi/64), centro
%               fc_m = (m + 1/2) B.
%   Banda de rechazo de m: |f - fc_m| >= B (a partir de la frontera de la
%               subbanda vecina, donde termina la transicion del prototipo).
%   Ancho de transicion: del borde de paso (-1 dB) al borde de rechazo
%               (-90 dB) del prototipo. Los umbrales se declaran aqui y se
%               pueden cambiar; el informe debe citarlos.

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

%% 2. Prototipo y 32 filtros de analisis
fs   = 44100;
B    = fs/64;                    % ancho de subbanda, Hz
Nfft = 65536;                    % resolucion fs/Nfft = 0.673 Hz
n    = (0:511)';
h    = C .* (-1).^floor(n/64);   % relacion del Problema 1(a)

f   = (0:Nfft/2)'*fs/Nfft;
Hp  = abs(fft(h,Nfft));  Hp = Hp(1:Nfft/2+1);
G0  = Hp(1);                     % ganancia del prototipo en DC
HpdB = 20*log10(max(Hp/G0,1e-12));

% Cada subbanda es el prototipo desplazado a +-fc_m: su ganancia de pico es
% G0/2. Se normaliza por G0/2 para que la banda de paso quede en 0 dB.
Hm = zeros(Nfft/2+1,32);
for m = 0:31
    hm = h .* cos((2*m+1)*(n-16)*pi/64);
    X  = abs(fft(hm,Nfft));
    Hm(:,m+1) = X(1:Nfft/2+1)/(G0/2);
end
HmdB = 20*log10(max(Hm,1e-12));

%% 3. Medicion 1: ganancia de pico y atenuacion de rechazo por subbanda
picodB    = max(HmdB,[],1)';
rechazodB = zeros(32,1);
for m = 0:31
    fc = (m+0.5)*B;
    zonaRechazo = abs(f-fc) >= B;
    rechazodB(m+1) = max(HmdB(zonaRechazo,m+1));
end
assert(all(abs(picodB) < 0.01), 'Ganancia de pico fuera de 0 +- 0.01 dB.');
assert(all(rechazodB < -90), 'Atenuacion de rechazo menor que 90 dB.');

%% 4. Medicion 2: ancho de transicion del prototipo
umbralPaso    = -1;     % dB
umbralRechazo = -90;    % dB
fPaso    = f(find(HpdB >= umbralPaso, 1, 'last'));
f3dB     = f(find(HpdB >= -3.0103, 1, 'last'));
fRechazo = f(find(HpdB <= umbralRechazo, 1, 'first'));
anchoTransicion = fRechazo - fPaso;
assert(fPaso < f3dB && f3dB < fRechazo, 'Orden de bordes inesperado.');

%% 5. Medicion 3: solapamiento entre subbandas adyacentes
% Frontera entre m y m+1: f = (m+1) B. Alli ambas deben valer ~ -3 dB.
cruce = zeros(31,1);
anchoSolape = zeros(31,1);           % zona donde ambas superan -90 dB
for m = 0:30
    [~,k] = min(abs(f-(m+1)*B));
    cruce(m+1) = max(HmdB(k,m+1), HmdB(k,m+2));
    ambas = HmdB(:,m+1) > umbralRechazo & HmdB(:,m+2) > umbralRechazo;
    anchoSolape(m+1) = max(f(ambas)) - min(f(ambas));
end
assert(all(abs(cruce + 3.0103) < 0.05), 'Los cruces no estan en -3 dB.');

% Subbandas NO adyacentes: maximo producto de magnitudes (si es muy bajo,
% su alias no necesita cancelarse: ya esta bajo el piso de rechazo).
peorNoAdy = -Inf;
for m = 0:29
    for q = m+2:31
        peorNoAdy = max(peorNoAdy, max(min(HmdB(:,m+1),HmdB(:,q+1))));
    end
end

%% 6. Medicion 4: complementariedad de potencia (pseudo-QMF)
PdB = 10*log10(sum(Hm.^2,2));
rizoPotencia = max(abs(PdB));
assert(rizoPotencia < 0.01, 'La suma de potencias no es plana.');

%% 7. Figuras
colores = parula(32);

fig1 = figure('Name','MT417 - P1(c) 32 subbandas','Position',[60 60 1000 520]);
hl = gobjects(32,1);
for m = 0:31
    hl(m+1) = semilogx(f(2:end), HmdB(2:end,m+1), 'Color', colores(m+1,:));
    hold on;
end
grid on; xlim([20 fs/2]); ylim([-140 5]);
xlabel('Frecuencia (Hz), f_s = 44.1 kHz');
ylabel('|H_m(f)| (dB, 0 dB = ganancia de paso)');
title('Banco de analisis MPEG-1: 32 subbandas superpuestas (ventana ISO)');
legend(hl([1 2 32]), {'m = 0','m = 1','m = 31'}, 'Location','southwest');
colormap(colores); cb = colorbar; caxis([0 31]);
ylabel(cb, 'Indice de subbanda m');

fig2 = figure('Name','MT417 - P1(c) detalle de solapamiento', ...
    'Position',[90 90 1000 520]);
h2 = gobjects(7,1);
for m = 0:4
    h2(m+1) = plot(f, HmdB(:,m+1), 'Color', colores(1+7*m,:), 'LineWidth', 1.2);
    hold on;
end
for m = 1:4
    hx = xline(m*B, 'k:');
end
h2(6) = hx;
h2(7) = plot((1:4)*B, cruce(1:4), 'ro', 'MarkerFaceColor','r');
grid on; xlim([0 3500]); ylim([-120 5]);
xlabel('Frecuencia (Hz) - escala lineal: subbandas de ancho uniforme');
ylabel('|H_m(f)| (dB)');
title('Detalle: subbandas 0 a 4, fronteras k f_s/64 y cruces a -3 dB');
legend(h2, {'m = 0','m = 1','m = 2','m = 3','m = 4','Fronteras k f_s/64', ...
    'Cruce entre vecinas'}, 'Location','southwest');

fig3 = figure('Name','MT417 - P1(c) prototipo','Position',[120 120 1000 480]);
plot(f, HpdB, 'b', 'LineWidth', 1.2); hold on;
plot([fPaso f3dB fRechazo], HpdB(round([fPaso f3dB fRechazo]*Nfft/fs)+1), ...
    'ro', 'MarkerFaceColor','r');
xline(B/2,'k:'); xline(B,'k--');
grid on; xlim([0 1500]); ylim([-130 5]);
xlabel('Frecuencia (Hz)');
ylabel('|H(f)| / |H(0)| (dB)');
title(sprintf('Prototipo h[n]: transicion de %.1f Hz (de %d dB a %d dB)', ...
    anchoTransicion, umbralPaso, umbralRechazo));
legend({'|H(f)|', sprintf('Bordes: %.1f / %.1f / %.1f Hz', fPaso, f3dB, fRechazo), ...
    'f_s/128 (corte nominal)', 'f_s/64 (inicio del rechazo)'}, ...
    'Location','southwest');

fig4 = figure('Name','MT417 - P1(c) suma de potencias','Position',[150 150 1000 420]);
% Se grafica en milesimas de dB (x1000) para que la escala sea legible.
semilogx(f(2:end), 1000*PdB(2:end), 'b', 'LineWidth', 1);
hold on; yline(0,'k--');
grid on; xlim([20 fs/2]); ylim([-1 1]);
xlabel('Frecuencia (Hz)');
ylabel('10 log_{10} \Sigma_m |H_m(f)|^2  (10^{-3} dB)');
title({'Complementariedad de potencia de las 32 subbandas', ...
    sprintf('desviacion maxima = %.4f dB (= %.2f milesimas de dB)', ...
    rizoPotencia, 1000*rizoPotencia)});
legend({'\Sigma_m |H_m(f)|^2','0 dB (suma ideal)'}, 'Location','southwest');

saveas(fig1, fullfile(rutaRes,'p1c_32subbandas.png'));
saveas(fig2, fullfile(rutaRes,'p1c_solapamiento.png'));
saveas(fig3, fullfile(rutaRes,'p1c_prototipo_transicion.png'));
saveas(fig4, fullfile(rutaRes,'p1c_suma_potencias.png'));

save(fullfile(rutaRes,'p1c_resultados.mat'), 'f','HpdB','HmdB','PdB', ...
    'picodB','rechazodB','fPaso','f3dB','fRechazo','anchoTransicion', ...
    'cruce','anchoSolape','peorNoAdy','rizoPotencia', ...
    'umbralPaso','umbralRechazo');

%% 8. Reporte
fprintf('===== MT417 - PROBLEMA 1(c): RESPUESTA DEL BANCO ISO =====\n');
fprintf('Ancho de subbanda B = fs/64 = %.4f Hz\n', B);
fprintf('\nPrototipo h[n] (normalizado a su ganancia en DC = %.6f):\n', G0);
fprintf('  Borde de paso (%d dB):      %8.1f Hz\n', umbralPaso, fPaso);
fprintf('  Corte (-3.01 dB):           %8.1f Hz  (fs/128 = %.1f Hz)\n', f3dB, B/2);
fprintf('  Borde de rechazo (%d dB):  %8.1f Hz  (fs/64  = %.1f Hz)\n', ...
    umbralRechazo, fRechazo, B);
fprintf('  Ancho de transicion:        %8.1f Hz  (%.2f B)\n', ...
    anchoTransicion, anchoTransicion/B);
fprintf('\n32 subbandas:\n');
fprintf('  Ganancia de pico:           %+.4f a %+.4f dB\n', min(picodB), max(picodB));
fprintf('  Atenuacion de rechazo:      %.2f dB (peor) a %.2f dB (mejor)\n', ...
    max(rechazodB), min(rechazodB));
fprintf('  Cruce entre adyacentes:     %.3f a %.3f dB\n', min(cruce), max(cruce));
fprintf('  Solape con ambas > %d dB:  %.1f a %.1f Hz (~%.2f B)\n', ...
    umbralRechazo, min(anchoSolape), max(anchoSolape), mean(anchoSolape)/B);
fprintf('  Peor solape NO adyacente:   %.1f dB (bajo el piso de rechazo)\n', peorNoAdy);
fprintf('  Suma de potencias:          desviacion max %.4f dB\n', rizoPotencia);
fprintf('\nInterpretacion: cada subbanda solo se solapa con sus vecinas; el\n');
fprintf('alias entre vecinas se cancela en la sintesis (pseudo-QMF) y el de\n');
fprintf('las no adyacentes queda bajo el piso de rechazo. La cancelacion es\n');
fprintf('aproximada, por eso el banco es de reconstruccion CASI perfecta.\n');
fprintf('Verificacion experimental de la reconstruccion: Problema 1(e).\n');
fprintf('\nPROBLEMA 1(c): MEDICIONES COMPLETADAS\n');

%% MT417 - Laboratorio 3-4 - Problema 2(a)
% Autor: Daniel Ramos
% Escala Bark y umbral absoluto de audicion
% Compatible con MATLAB R2021a

clc;
clear;
close all;

%% 1. PARAMETROS

fs = 44100;

f = logspace(log10(20),log10(20000),3000)';

assert(max(f) < fs/2, ...
    'Se supera la frecuencia de Nyquist');

%% 2. ESCALA DE BARK

z = 13*atan(0.00076*f) ...
    + 3.5*atan((f/7500).^2);

%% 3. UMBRAL ABSOLUTO DE AUDICION

fk = f/1000;

Tq = 3.64*fk.^(-0.8) ...
    - 6.5*exp(-0.6*(fk-3.3).^2) ...
    + 1e-3*fk.^4;

%% 4. RESOLUCION EN FRECUENCIA

% Ancho de cada subbanda uniforme MPEG
deltaF_MPEG = fs/(2*32);

% Derivada analitica de z(f)
dzdf = 13*0.00076 ./ ...
    (1+(0.00076*f).^2) ...
    + 3.5*(2*f/7500^2) ./ ...
    (1+(f/7500).^4);

% Aproximacion local a un tercio de Bark
deltaF_Bark = (1/3)./dzdf;

%% 5. VERIFICACIONES

assert(all(diff(z)>0), ...
    'La escala Bark no es creciente');

assert(all(isfinite(Tq)), ...
    'El umbral contiene valores invalidos');

assert(all(deltaF_Bark>0), ...
    'Ancho de banda invalido');

%% 6. MOSTRAR RESULTADOS

fprintf('\n===== PROBLEMA 2(a) =====\n');

fprintf('Frecuencia de muestreo: %d Hz\n',fs);

fprintf('Ancho de subbanda MPEG: %.4f Hz\n', ...
    deltaF_MPEG);

frecuencias = [100 1000 3000 5000 10000];

fprintf('\nFrecuencia | Bark | Tq (dB SPL)\n');

for k = 1:length(frecuencias)

    ft = frecuencias(k);

    zt = 13*atan(0.00076*ft) ...
        + 3.5*atan((ft/7500)^2);

    fkt = ft/1000;

    Tqt = 3.64*fkt^(-0.8) ...
        - 6.5*exp(-0.6*(fkt-3.3)^2) ...
        + 1e-3*fkt^4;

    fprintf('%7d Hz | %6.3f | %8.3f\n', ...
        ft,zt,Tqt);

end

%% 7. GRAFICAS

figure('Name','MT417 - Problema 2(a)', ...
       'Position',[150 100 900 800]);

subplot(3,1,1);

semilogx(f,z,'b','LineWidth',1.5);
grid on;
xlabel('Frecuencia (Hz)');
ylabel('Bark');
title('Escala de bandas criticas');

subplot(3,1,2);

semilogx(f,Tq,'r','LineWidth',1.5);
grid on;
xlabel('Frecuencia (Hz)');
ylabel('Umbral (dB SPL)');
title('Umbral absoluto de audicion');

subplot(3,1,3);

semilogx(f,deltaF_Bark,'b', ...
    'LineWidth',1.5);

hold on;

semilogx(f,deltaF_MPEG*ones(size(f)), ...
    'r--','LineWidth',1.5);

grid on;
xlabel('Frecuencia central (Hz)');
ylabel('Ancho aproximado (Hz)');
title('Particiones criticas vs subbandas MPEG');

legend('Aprox. 1/3 Bark', ...
       'Subbanda MPEG uniforme', ...
       'Location','northwest');

%% 8. GUARDAR RESULTADOS

% Raiz del proyecto: igual que en los demas scripts.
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


if ~exist(rutaDatos,'dir')
    mkdir(rutaDatos);
end

saveas(gcf,fullfile(rutaRes,'p2a_modelo_psicoacustico.png'));

save(fullfile(rutaRes,'p2a_resultados.mat'), ...
    'f','z','Tq','deltaF_Bark','deltaF_MPEG');

fprintf('\nPROBLEMA 2(a) COMPLETADO\n');
%% MT417 - Laboratorio 3-4 - Problema 2: tablas del modelo psicoacustico
% Autor: Daniel Ramos
% Validacion de las tablas del modelo psicoacustico II (Layer III,
% fs = 44.1 kHz) del software de referencia ISO dist10.
% Compatible con MATLAB R2021a o superior. No usa toolboxes.
%
% El PDF (Seccion 2) permite transcribir a archivos de datos las tablas
% normativas ("particiones del modelo psicoacustico, bandas de factores de
% escala") y dice que "su transcripcion correcta forma parte de la
% validacion". Este script es esa validacion.
%
% Archivos (extraidos AUTOMATICAMENTE con extraer_psy_data.py (proyecto de referencia)
% desde dist10/lsf/encoder/tables/psy_data; ver datos/referencias/fuentes_psy_data.txt):
%   datos/referencias/psy_data_44k_largo.txt, psy_data_44k_corto.txt,
%   datos/referencias/psy_data_44k_sfb_largo.txt, psy_data_44k_sfb_corto.txt
%
% Pruebas:
%   V1  Tamanos: 63 particiones largas, 39 cortas, 21 bandas sfb largas,
%       12 cortas (indices 0..N-1 en orden, como exige L3para_read)
%   V2  Suma de lineas: 465 de 513 (larga) y 109 de 129 (corta); se
%       informa hasta que frecuencia llega cada tabla
%   V3  Coherencia fisica: bval estrictamente creciente; numlines >= 1;
%       minval >= 0; qthr > 0; 0 < norm <= 1; SNR corto < 0
%   V4  Bandas sfb: 0 <= bu <= bo dentro de las particiones; pesos w1, w2
%       en [0,1]; la particion compartida por dos bandas vecinas se
%       reparte entre ellas: bo(s) = bu(s+1) y w2(s) + w1(s+1) = 1
%   V5  norm(b) = 1 / sum_k s3(b,k): la normalizacion de la tabla se
%       reproduce con la funcion de dispersion calculada aqui desde bval
%       (prueba cruzada independiente: un digito mal copiado en bval o
%       en norm la rompe)

clc; clear; close all;

%% 1. Rutas del proyecto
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


txtOK = {'FALLA','OK'};
ok = @(c) txtOK{double(c)+1};

P = mt417_cargar_psy_data(rutaRef);
fs = P.fs;
fprintf('Tablas del modelo psicoacustico II (dist10), fs = %d Hz\n\n', fs);

%% V1. Tamanos
nL = numel(P.largo.numlines);  nS = numel(P.corto.numlines);
nSfbL = numel(P.sfb_l.bu);     nSfbS = numel(P.sfb_s.bu);
fprintf('V1  Particiones: %d largas, %d cortas | Bandas sfb: %d largas, %d cortas\n', ...
    nL, nS, nSfbL, nSfbS);
assert(nL == 63 && nS == 39 && nSfbL == 21 && nSfbS == 12, 'V1: tamanos incorrectos');

%% V2. Lineas cubiertas
sumL = sum(P.largo.numlines);  sumS = sum(P.corto.numlines);
fprintf(['V2  Larga: %d de 513 lineas (0 .. %.1f Hz); %d lineas sin particion\n' ...
         '    Corta: %d de 129 lineas (0 .. %.1f Hz); %d lineas sin particion\n'], ...
    sumL, (sumL-1)*fs/1024, 513-sumL, sumS, (sumS-1)*fs/256, 129-sumS);
assert(sumL == 465 && sumS == 109, 'V2: suma de #lines distinta de 465 / 109');
assert(sum(P.largo.particion == 0) == 48 && sum(P.corto.particion == 0) == 20, ...
    'V2: mapa linea -> particion incoherente');
fprintf('    (se EXCLUYEN del modelo: ver mt417_cargar_psy_data, "LINEAS NO CUBIERTAS")\n');

%% V3. Coherencia fisica
okL = all(diff(P.largo.bval) > 0) && all(P.largo.numlines >= 1) && ...
      all(P.largo.minval >= 0) && all(P.largo.qthr > 0) && ...
      all(P.largo.norm > 0 & P.largo.norm <= 1);
okS = all(diff(P.corto.bval) > 0) && all(P.corto.numlines >= 1) && ...
      all(P.corto.qthr > 0) && all(P.corto.norm > 0 & P.corto.norm <= 1) && ...
      all(P.corto.SNR < 0);
fprintf('V3  Larga: bval %.3f .. %.3f Bark, minval %.1f .. %.1f dB  -> %s\n', ...
    P.largo.bval(1), P.largo.bval(end), min(P.largo.minval), max(P.largo.minval), ok(okL));
fprintf('    Corta: bval %.3f .. %.3f Bark, SNR %.3f .. %.3f dB    -> %s\n', ...
    P.corto.bval(1), P.corto.bval(end), min(P.corto.SNR), max(P.corto.SNR), ok(okS));
assert(okL && okS, 'V3: valores fuera de rango');
% Ancho medio de una particion en Bark (el PDF habla de ~1/3 de banda critica)
anchoL = median(diff(P.largo.bval));  anchoS = median(diff(P.corto.bval));
fprintf('    Separacion mediana entre particiones: %.3f Bark (larga), %.3f Bark (corta)\n', ...
    anchoL, anchoS);

%% V4. Bandas de factores de escala
[okL4, excL] = mt417_revisar_sfb(P.sfb_l, nL);
[okS4, excS] = mt417_revisar_sfb(P.sfb_s, nS);
fprintf('V4  sfb largas: rangos y pesos %s; fronteras no compartidas: %d\n', ok(okL4), size(excL,1));
fprintf('    sfb cortas: rangos y pesos %s; fronteras no compartidas: %d\n', ok(okS4), size(excS,1));
for k = 1:size(excS,1)
    s = excS(k,1);
    fprintf(['    -> sfb corta %d termina en la particion %d y la %d empieza en la %d:\n' ...
             '       la particion %d solo aporta w2 = %.3f. Posible errata de dist10: esta\n' ...
             '       igual en las tablas de 48/44.1/32 kHz, pero en las de 24/22.05/16 kHz\n' ...
             '       la frontera si es compartida. Se respeta la tabla tal cual.\n'], ...
        s-1, P.sfb_s.bo(s)-1, s, P.sfb_s.bu(s+1)-1, P.sfb_s.bo(s)-1, P.sfb_s.w2(s));
end
assert(okL4 && okS4, 'V4: bandas sfb fuera de rango');
assert(isempty(excL), 'V4: frontera no compartida en las sfb largas');
assert(size(excS,1) == 1 && excS(1,1) == 1, 'V4: excepcion inesperada en las sfb cortas');

%% V5. norm = 1 / sum_k s3(b,k)
rL = P.largo.norm .* sum(P.s3_l, 2);
rS = P.corto.norm .* sum(P.s3_s, 2);
tol = 0.005;                                    % 0.5 %: redondeo a 3 decimales
fprintf(['V5  norm * sum(s3): larga, particiones 0..60: max |error| = %.2f %%\n' ...
         '                    corta, particiones 0..37: max |error| = %.2f %%\n'], ...
    100*max(abs(rL(1:61)-1)), 100*max(abs(rS(1:38)-1)));
fprintf(['    Particiones del borde superior (no se exigen): larga 61 -> %.3f, ' ...
         '62 -> %.3f; corta 38 -> %.3f\n'], rL(62), rL(63), rS(39));
assert(all(abs(rL(1:61)-1) <= tol) && all(abs(rS(1:38)-1) <= tol), ...
    'V5: norm no coincide con 1/sum(s3)');

%% Figura
fcL = ((P.largo.ini + P.largo.fin)/2 - 1) * fs/1024;   % centro de cada particion (Hz)
fz  = logspace(log10(20), log10(20000), 400);
z   = 13*atan(0.00076*fz) + 3.5*atan((fz/7500).^2);    % ec. (2) del PDF

fig = figure('Name','MT417 - P2-0 tablas psy_data','Position',[60 60 1100 720]);

subplot(2,2,1);
semilogx(fz/1000, z, 'k-', 'LineWidth', 1.2); hold on;
semilogx(fcL(2:end)/1000, P.largo.bval(2:end), 'bo', 'MarkerSize', 4);
grid on; xlim([0.02 20]);
xlabel('Frecuencia (kHz)'); ylabel('Tasa de bandas criticas (Bark)');
title('bval de las particiones largas');
legend('z(f), ec. (2)', 'bval (dist10)', 'Location', 'northwest');

subplot(2,2,2);
stem(0:nL-1, P.largo.numlines, 'b', 'filled', 'MarkerSize', 3); hold on;
stem(0:nS-1, P.corto.numlines, 'r', 'MarkerSize', 3);
grid on; xlim([-1 nL]);
xlabel('Particion b'); ylabel('Lineas FFT por particion');
title('Lineas por particion');
legend('Larga (FFT 1024)', 'Corta (FFT 256)', 'Location', 'northwest');

subplot(2,2,3);
plot(0:nL-1, 10*log10(P.largo.qthr), 'b.-'); hold on;
plot(0:nL-1, P.largo.minval, 'm.-');
grid on; xlim([-1 nL]);
xlabel('Particion b (larga)'); ylabel('Nivel (dB)');
title('qthr (escala interna) y minval');
legend('10 log_{10}(qthr)', 'minval', 'Location', 'north');

subplot(2,2,4);
stem(0:nL-1, 100*(rL-1), 'b', 'filled', 'MarkerSize', 3); hold on;
stem(0:nS-1, 100*(rS-1), 'r', 'MarkerSize', 3);
plot([-1 nL], 100*[tol tol], 'k--', [-1 nL], -100*[tol tol], 'k--');
grid on; xlim([-1 nL]); ylim([-1 1]);
xlabel('Particion b'); ylabel('Error (%)');
title('V5: norm \cdot \Sigma s3 - 1 (bordes fuera de escala)');
legend('Larga', 'Corta', 'Tolerancia', 'Location', 'northwest');

sgtitle('P2-0: tablas del modelo psicoacustico II, fs = 44.1 kHz (ISO dist10)');
saveas(fig, fullfile(rutaRes,'p2b0_tablas_psy.png'));

%% Guardar
validacion.rL = rL;  validacion.rS = rS;  validacion.tol = tol;
validacion.lineasNoCubiertas = [513-sumL, 129-sumS];
validacion.fuente = 'ISO dist10, lsf/encoder/tables/psy_data (ver datos/referencias/fuentes_psy_data.txt)';
save(fullfile(rutaRes,'psy_tablas_44k.mat'), 'P', 'validacion');
fprintf('\nLas 5 pruebas pasaron. Guardado en datos/resultados/P2_modelo_psicoacustico/\n');

% ======================================================================

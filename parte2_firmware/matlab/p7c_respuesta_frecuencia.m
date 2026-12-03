function T = p7c_respuesta_frecuencia(rutaDatos, cfg)
%P7C_RESPUESTA_FRECUENCIA Inciso 7(c): nivel medido vs. nivel esperado a cada frecuencia.
%   T = p7c_respuesta_frecuencia()            usa la carpeta datos/ del proyecto
%   T = p7c_respuesta_frecuencia(rutaDatos, cfg)
%
%   Entradas (en datos/):
%     p7_captura_tono_<f>Hz.mat   una captura por frecuencia (p7_captura_serial.m, etiqueta tono_1000Hz)
%     p7c_spl_medido.csv          SPL medido con la app (lo escribe p7c_tono)
%   Para cada captura se parte la senal en los bloques continuos del firmware y, en cada uno, se
%   mide el nivel RMS del tono con FFT y ventana de Hann (suma de la potencia en +-3 bins del pico).
%   Se reporta la media sobre bloques y la desviacion estandar (la repeticion viene de los bloques).
%
%   Nivel esperado (hoja de datos del INMP441, sensibilidad -26 dBFS a 94 dB SPL):
%       RMS_esp [dBFS] = SPL - 94 + (-26) - 3.01
%   El -3.01 pasa la referencia de la hoja (senoidal de escala completa) a la del medidor del
%   firmware (RMS respecto al pico de escala completa); da la regla RMS = SPL - 123 dB.
%   Si la app mide en A o C, se convierte a SPL sin ponderar con p7_ponderacion.
%
%   Salidas: tabla en consola, datos/p7c_tabla_respuesta.csv, datos/p7c_respuesta_frecuencia.mat y
%   .png. Compatible con MATLAB R2021a (sin toolboxes).
%
%   Para sustentar: la discrepancia de cada punto mezcla (1) respuesta del parlante de referencia,
%   (2) acustica del recinto y reflexiones, (3) error de la app de sonometro (su microfono tambien
%   tiene respuesta propia a 100 Hz y a 8 kHz), (4) el paso-alto de 20 Hz y el propio del INMP441
%   a 100 Hz, y (5) la distancia, que cambia entre el sonometro y el microfono.
if nargin < 1 || isempty(rutaDatos)
    rutaDatos = fullfile(fileparts(fileparts(fileparts(mfilename('fullpath')))), 'datos');
end
c = struct('frecuencias', [100 200 500 1000 2000 4000 8000], 'sens_dbfs', -26, 'ref_spl', 94, ...
           'bloque', 16384, 'tol', 0.03, 'mostrar', true);
if nargin >= 2
    for n = fieldnames(cfg)', c.(n{1}) = cfg.(n{1}); end
end
fprintf('P7(c): respuesta en frecuencia (%s)\n', rutaDatos);

%% SPL medido (ultimo registro por frecuencia)
archivo = fullfile(rutaDatos, 'p7c_spl_medido.csv');
assert(exist(archivo, 'file') == 2, 'Falta %s (se crea con p7c_tono(''spl'', valor))', archivo);
lineas = regexp(fileread(archivo), '[^\r\n]+', 'match');
spl_f = []; spl_v = []; spl_p = {};
for i = 2:numel(lineas)
    p = strsplit(strtrim(lineas{i}), ',');
    if numel(p) < 3, continue, end
    spl_f(end+1) = str2double(p{1});  spl_v(end+1) = str2double(p{2});  spl_p{end+1} = upper(strtrim(p{3})); %#ok<AGROW>
end

%% Medicion por frecuencia
F = []; SPLapp = []; PO = {}; SPLz = []; Nmed = []; Dmed = []; Nok = []; Esp = []; SNRt = [];
for f = c.frecuencias
    k = find(spl_f == f, 1, 'last');
    etiqueta = sprintf('tono_%dHz', f);
    if isempty(k)
        warning('Sin SPL registrado para %g Hz; se omite', f); continue
    end
    try
        [x, fs, info] = p7_cargar_captura(rutaDatos, etiqueta, struct('bloque', c.bloque));
    catch err
        warning('%s; se omite %g Hz', err.message, f); continue
    end
    B = bloques(x, info.bloque);
    nb = size(B, 2);
    nd = nan(nb, 1); ok = false(nb, 1); sn = nan(nb, 1);
    for j = 1:nb
        [nd(j), ok(j), sn(j)] = nivel_tono(B(:, j), fs, f, c.tol);
    end
    if ~any(ok)
        warning('No se detecta el tono de %g Hz en %s (revisar volumen, distancia o etiqueta)', f, etiqueta);
        continue
    end
    nd = nd(ok);
    F(end+1) = f;                                   %#ok<AGROW>
    SPLapp(end+1) = spl_v(k);                       %#ok<AGROW>
    PO{end+1} = spl_p{k};                           %#ok<AGROW>
    SPLz(end+1) = spl_v(k) - p7_ponderacion(f, spl_p{k});   %#ok<AGROW>
    Nmed(end+1) = 10*log10(mean(10.^(nd/10)));      %#ok<AGROW>  media en potencia
    Dmed(end+1) = std(nd);                          %#ok<AGROW>
    Nok(end+1) = numel(nd);                         %#ok<AGROW>
    SNRt(end+1) = median(sn(ok));                   %#ok<AGROW>
end
assert(numel(F) >= 3, 'Se necesitan al menos 3 frecuencias con captura y SPL registrados');
Esp = SPLz - c.ref_spl + c.sens_dbfs - 10*log10(2);
Dif = Nmed - Esp;
i1k = find(F == 1000, 1);
if isempty(i1k), Rel = nan(size(F)); else, Rel = Nmed - Nmed(i1k); end

T = struct('f_Hz', F(:), 'SPL_app_dB', SPLapp(:), 'ponderacion', {PO(:)}, 'SPL_sin_pond_dB', SPLz(:), ...
    'dBFS_medido', Nmed(:), 'desv_dB', Dmed(:), 'bloques_usados', Nok(:), 'dBFS_esperado', Esp(:), ...
    'diferencia_dB', Dif(:), 'rel_1kHz_dB', Rel(:), 'relacion_tono_ruido_dB', SNRt(:));

%% Tabla
fprintf('\n  f [Hz]  SPL app  pond  SPL Z   dBFS med  +-dB   dBFS esp   dif [dB]   rel 1 kHz\n');
for i = 1:numel(F)
    fprintf('  %6g  %7.1f   %s   %6.1f   %8.2f  %5.2f  %8.2f  %+8.2f  %+8.2f\n', F(i), SPLapp(i), PO{i}, ...
        SPLz(i), Nmed(i), Dmed(i), Esp(i), Dif(i), Rel(i));
end
fprintf('\n  Diferencia media = %+.2f dB | dispersion entre frecuencias (desv. est.) = %.2f dB\n', mean(Dif), std(Dif));
if ~isempty(i1k)
    fprintf('  A 1 kHz: medido %.2f dBFS, esperado %.2f dBFS (dif %+.2f dB)\n', Nmed(i1k), Esp(i1k), Dif(i1k));
end

%% Archivos
fid = fopen(fullfile(rutaDatos, 'p7c_tabla_respuesta.csv'), 'w');
fprintf(fid, 'f_Hz,SPL_app_dB,ponderacion,SPL_sin_pond_dB,dBFS_medido,desv_dB,bloques,dBFS_esperado,diferencia_dB,rel_1kHz_dB\r\n');
for i = 1:numel(F)
    fprintf(fid, '%g,%.2f,%s,%.2f,%.3f,%.3f,%d,%.3f,%.3f,%.3f\r\n', F(i), SPLapp(i), PO{i}, SPLz(i), ...
        Nmed(i), Dmed(i), Nok(i), Esp(i), Dif(i), Rel(i));
end
fclose(fid);
save(fullfile(rutaDatos, 'p7c_respuesta_frecuencia.mat'), 'T', 'c');

%% Figura
fig = figure('Name', 'P7(c) respuesta en frecuencia', 'Position', [80 80 900 620]);
if ~c.mostrar, set(fig, 'Visible', 'off'); end
subplot(2, 1, 1);
h1 = errorbar(F, Nmed, Dmed, 'o-'); set(h1, 'LineWidth', 1.4); hold on; grid on;
semilogx(F, Esp, 's--', 'LineWidth', 1.4);
set(gca, 'XScale', 'log'); xlim([min(F)/1.3 max(F)*1.3]);
xlabel('Frecuencia [Hz]'); ylabel('Nivel RMS [dBFS]');
title('INMP441: nivel medido y esperado de cada tono de referencia');
legend({'medido (media \pm desv. entre bloques)', 'esperado a partir de la sensibilidad'}, 'Location', 'best');
subplot(2, 1, 2);
semilogx(F, Dif, 'o-', 'LineWidth', 1.4); hold on; grid on;
plot([min(F) max(F)], [0 0], 'k--');
set(gca, 'XScale', 'log'); xlim([min(F)/1.3 max(F)*1.3]);
xlabel('Frecuencia [Hz]'); ylabel('Medido - esperado [dB]');
title('Desviacion respecto al nivel esperado');
legend({'diferencia', '0 dB'}, 'Location', 'best');
saveas(fig, fullfile(rutaDatos, 'p7c_respuesta_frecuencia.png'));
fprintf('  Guardado: p7c_tabla_respuesta.csv, p7c_respuesta_frecuencia.mat y .png en %s\n', rutaDatos);
end

function B = bloques(x, nbloque)
nb = floor(numel(x) / nbloque);
if nb < 1
    warning('Captura mas corta que un bloque; se usa como un solo bloque');
    B = x(:);
else
    B = reshape(x(1:nb*nbloque), nbloque, nb);
end
end

function [dbfs, ok, snr] = nivel_tono(b, fs, f0, tol)
% Nivel RMS del tono [dBFS] en un bloque: potencia en +-3 bins del pico, con ventana de Hann.
N = 2 * floor(numel(b) / 2);
b = b(1:N);
w = 0.5 - 0.5 * cos(2*pi*(0:N-1)' / N);
X = fft((b - mean(b)) .* w);
P = abs(X(1:N/2+1)).^2;
k0 = f0 * N / fs;
h = ceil(tol * k0) + 1;
rango = max(round(k0) - h, 4) : min(round(k0) + h, N/2 - 4);
[~, im] = max(P(rango + 1));
kp = rango(im);
bins = kp - 3 : kp + 3;
Pt = 2 * sum(P(bins + 1)) / (N * sum(w.^2));
dbfs = 10*log10(Pt);
fondo = median(P(5:N/2-4));
snr = 10*log10(max(P(kp + 1)) / fondo);
ok = snr > 20;
end

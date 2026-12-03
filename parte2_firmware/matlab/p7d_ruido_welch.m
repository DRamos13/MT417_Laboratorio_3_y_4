function R = p7d_ruido_welch(rutaDatos, cfg)
%P7D_RUIDO_WELCH Inciso 7(d): ruido propio del INMP441 por Welch y ponderacion A (20 Hz - 20 kHz).
%   R = p7d_ruido_welch()                  usa datos/ del proyecto y la etiqueta silencio_10s
%   R = p7d_ruido_welch(rutaDatos, cfg)    cfg.etiqueta, cfg.spl_habitacion, ...
%
%   Entrada: datos/p7_captura_<etiqueta>.mat (10 s en silencio, p7_captura_serial.m, fuente 'hpf').
%   Metodo (sin toolboxes): la captura son bloques continuos de 16384 muestras con huecos entre
%   ellos, asi que NUNCA se mezclan muestras de bloques distintos. Welch se aplica dentro de cada
%   bloque (segmentos de 4096, Hann, 50 % de solape) y las PSD se promedian entre todos los
%   segmentos de todos los bloques.
%   PSD unilateral en [FS^2/Hz], con FS = pico de escala completa (la misma referencia del
%   medidor del firmware). Ruido integrado:
%       P = suma_{20..20000 Hz} PSD(f) df          (sin ponderar)
%       P_A = suma_{20..20000 Hz} PSD(f) 10^(A(f)/10) df
%   Comprobacion interna: la integral de 0 a fs/2 debe coincidir con el RMS en el tiempo (Parseval).
%
%   Comparacion con la hoja de datos (hay que citar la tabla exacta en el informe):
%     ruido ponderado A: -87 dBFS ;  SNR: 61 dBA a 94 dB SPL ;  ruido equivalente de entrada: 33 dBA.
%   La hoja usa dBFS respecto a una senoidal de escala completa; el medidor, respecto al pico
%   (diferencia de 3.01 dB). Se informan ambas.
%   Compatible con MATLAB R2021a.
if nargin < 1 || isempty(rutaDatos)
    rutaDatos = fullfile(fileparts(fileparts(fileparts(mfilename('fullpath')))), 'datos');
end
c = struct('etiqueta', 'silencio_10s', 'nseg', 4096, 'solape', 0.5, 'banda', [20 20000], ...
           'bloque', 16384, 'ruido_hoja_dbfsA', -87, 'snr_hoja_dBA', 61, 'eni_hoja_dBA', 33, ...
           'sens_dbfs', -26, 'ref_spl', 94, 'spl_habitacion', NaN, 'mostrar', true);
if nargin >= 2
    for n = fieldnames(cfg)', c.(n{1}) = cfg.(n{1}); end
end
fprintf('P7(d): ruido propio, Welch y ponderacion A (%s)\n', rutaDatos);

[x, fs, info] = p7_cargar_captura(rutaDatos, c.etiqueta, struct('bloque', c.bloque));
nb = info.nBloques;
assert(nb >= 1, 'La captura es mas corta que un bloque de %d muestras', c.bloque);
assert(c.nseg <= c.bloque, 'nseg no puede superar el bloque');
B = reshape(x(1:nb*c.bloque), c.bloque, nb);

%% Welch dentro de cada bloque
N = c.nseg;
w = 0.5 - 0.5 * cos(2*pi*(0:N-1)' / N);
paso = round(N * (1 - c.solape));
acc = zeros(N/2 + 1, 1);  ns = 0;
for j = 1:nb
    b = B(:, j);
    for i0 = 1 : paso : (c.bloque - N + 1)
        s = b(i0:i0+N-1);
        X = fft((s - mean(s)) .* w);
        P = abs(X(1:N/2+1)).^2 / (fs * sum(w.^2));
        P(2:end-1) = 2 * P(2:end-1);                % unilateral
        acc = acc + P;  ns = ns + 1;
    end
end
Pxx = acc / ns;
f = (0:N/2)' * fs / N;
df = fs / N;

%% Integracion
W = p7_ponderacion(max(f, 1e-3), 'A');
m = f >= c.banda(1) & f <= c.banda(2);
P_lin = sum(Pxx(m)) * df;
P_A   = sum(Pxx(m) .* 10.^(W(m)/10)) * df;
P_tot = sum(Pxx) * df;
rms_t = sqrt(mean(B(:).^2));
dif_parseval = 10*log10(P_tot) - 20*log10(rms_t);
fprintf('  Welch: %d segmentos (%d bloques). Comprobacion de Parseval: PSD integrada vs RMS en el tiempo = %+.2f dB\n', ...
    ns, nb, dif_parseval);
if abs(dif_parseval) > 1.0
    warning('La PSD integrada difiere %.2f dB del RMS temporal: revisar la captura (continua, bloques)', dif_parseval);
end

dbfs_lin = 10*log10(P_lin);
dbfs_A   = 10*log10(P_A);
hoja_lin = dbfs_lin + 10*log10(2);                % referencia de la hoja (senoidal de escala completa)
hoja_A   = dbfs_A   + 10*log10(2);
snr_A = c.sens_dbfs - hoja_A;                     % senal a 94 dB SPL = -26 dBFS (hoja)
eni_A = c.ref_spl - snr_A;

R = struct('fs', fs, 'segmentos', ns, 'bloques', nb, 'f', f, 'Pxx', Pxx, ...
    'dbfs_sin_pond', dbfs_lin, 'dbfs_A', dbfs_A, 'dbfs_A_ref_hoja', hoja_A, ...
    'snr_dBA', snr_A, 'eni_dBA', eni_A, 'rms_tiempo_dbfs', 20*log10(rms_t), 'parseval_dB', dif_parseval);

fprintf('\n  Ruido 20 Hz-20 kHz, sin ponderar : %7.2f dBFS (referencia pico)  | %7.2f dBFS (referencia hoja)\n', dbfs_lin, hoja_lin);
fprintf('  Ruido 20 Hz-20 kHz, ponderado A  : %7.2f dBFS (referencia pico)  | %7.2f dBFS (referencia hoja)\n', dbfs_A, hoja_A);
fprintf('  Hoja de datos (verificar tabla)  : %7.2f dBFS(A)\n', c.ruido_hoja_dbfsA);
fprintf('  Diferencia con la hoja           : %+7.2f dB\n', hoja_A - c.ruido_hoja_dbfsA);
fprintf('  SNR a 94 dB SPL (medida)         : %7.2f dBA   (hoja: %g dBA)\n', snr_A, c.snr_hoja_dBA);
fprintf('  Ruido equivalente de entrada     : %7.2f dBA SPL (hoja: %g dBA)\n', eni_A, c.eni_hoja_dBA);
if ~isnan(c.spl_habitacion)
    fprintf('  Nivel acustico de la habitacion  : %7.2f dB (app): si es cercano al ENI, el suelo medido incluye ruido del recinto\n', c.spl_habitacion);
end

%% Archivos
fid = fopen(fullfile(rutaDatos, 'p7d_resumen_ruido.csv'), 'w');
fprintf(fid, 'magnitud,valor,unidad\r\n');
fprintf(fid, 'ruido_sin_ponderar_ref_pico,%.3f,dBFS\r\nruido_A_ref_pico,%.3f,dBFS\r\nruido_A_ref_hoja,%.3f,dBFS\r\n', dbfs_lin, dbfs_A, hoja_A);
fprintf(fid, 'SNR_medida,%.3f,dBA\r\nENI_medido,%.3f,dBA SPL\r\nruido_hoja,%g,dBFS(A)\r\nSNR_hoja,%g,dBA\r\nENI_hoja,%g,dBA SPL\r\n', ...
    snr_A, eni_A, c.ruido_hoja_dbfsA, c.snr_hoja_dBA, c.eni_hoja_dBA);
fclose(fid);
save(fullfile(rutaDatos, 'p7d_ruido_welch.mat'), 'R', 'c');

fig = figure('Name', 'P7(d) ruido propio', 'Position', [80 80 900 520]);
if ~c.mostrar, set(fig, 'Visible', 'off'); end
fp = f(f > 0);
semilogx(fp, 10*log10(Pxx(f > 0)), 'LineWidth', 1.3); hold on; grid on;
semilogx(fp, 10*log10(Pxx(f > 0)) + W(f > 0), 'LineWidth', 1.3);
xlim([c.banda(1) c.banda(2)]);
xlabel('Frecuencia [Hz]'); ylabel('PSD [dBFS^2/Hz]');
title(sprintf('INMP441 en silencio: PSD de Welch (ruido A = %.1f dBFS, ref. pico)', dbfs_A));
legend({'sin ponderar', 'ponderada A'}, 'Location', 'best');
saveas(fig, fullfile(rutaDatos, 'p7d_ruido_welch.png'));
fprintf('  Guardado: p7d_resumen_ruido.csv, p7d_ruido_welch.mat y .png en %s\n', rutaDatos);
end

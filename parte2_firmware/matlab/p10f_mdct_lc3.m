%% MT417 - LABORATORIO 3-4 - PROBLEMA 10(f) (optativo): la MDCT del LC3 frente a la del MP3 (Problema 3)
% Compatible con MATLAB R2021a o superior. Sin toolboxes.
% Datos: datos/p10f_ventana_lc3_10ms_48k.txt = ventana de bajo retardo de la norma (ETSI TS 103 634), tomada de
% liblc3. Trama de 10 ms a 48 kHz: N = 480 lineas, ventana de 2N = 960 con 180 ceros al final.
%   V1  Reconstruccion perfecta (TDAC) con la ventana del LC3: analisis con w, sintesis con w invertida en el
%       tiempo (ventana asimetrica). Error < 1e-6 con ruido blanco.
%   V2  La misma MDCT con la ventana seno (la del MP3 en bloques largos) tambien reconstruye: misma transformada,
%       solo cambia la ventana.
% Genera datos/p10f_mdct_lc3.png y una tabla de resolucion tiempo-frecuencia y retardo.
close all; clear;
[~, rutaDatos] = mt417_raiz();
w = load(fullfile(rutaDatos, 'p10f_ventana_lc3_10ms_48k.txt'));
N = 480; w = [w(:); zeros(2*N - numel(w), 1)];
nz = find(w ~= 0, 1, 'last');
fprintf('PROBLEMA 10(f): MDCT del LC3 frente a la del MP3\n\n');
fprintf('Ventana LC3 10 ms: 2N = %d coeficientes, %d distintos de 0 y %d ceros al final; max %.4f, min %.5f\n', ...
        2*N, nz, 2*N - nz, max(w), min(w));

%% V1 y V2: reconstruccion perfecta por solapamiento y suma
n = (0:2*N-1)'; k = 0:N-1;
Cm = cos(pi / N * (n + 0.5 + N/2) * (k + 0.5));            % MDCT de 2N -> N (misma definicion que en el P3)
ws = sin(pi / (2*N) * (n + 0.5));                          % ventana seno de 2N
rng(417); x = randn(12*N, 1);
err = zeros(1, 2); yv = cell(1, 2);
for v = 1:2
    if v == 1, wa = w; wsint = flipud(w); else, wa = ws; wsint = ws; end
    xp = [zeros(N, 1); x; zeros(2*N, 1)]; y = zeros(size(xp));
    for f = 0:floor(numel(xp) / N) - 2
        i = f*N + (1:2*N);
        X = Cm' * (wa .* xp(i));                           % analisis: N coeficientes por trama
        y(i) = y(i) + wsint .* (Cm * X) * (2 / N);         % sintesis + solapamiento y suma
    end
    y = y(N + (1:numel(x)));
    m = 2*N + 1 : numel(x) - 2*N;                          % sin los bordes
    err(v) = max(abs(y(m) - x(m))); yv{v} = y - x;
end
assert(err(1) < 1e-6, 'V1: la ventana del LC3 no reconstruye');
assert(err(2) < 1e-6, 'V2: la ventana seno no reconstruye');
fprintf('V1  LC3 (analisis w, sintesis w invertida): max|error| = %.2e  OK\n', err(1));
fprintf('V2  ventana seno (como el MP3 en bloques largos):   max|error| = %.2e  OK\n\n', err(2));

%% Tabla: resolucion y retardo (fs = 44.1 kHz; el LC3 trata 44.1 kHz como 48 kHz con la trama alargada)
fs = 44100; dfL = fs / 2 / 576; dfS = fs / 2 / 192; dfC = fs / 2 / N;
fprintf('%-34s %12s %12s %16s\n', '', 'MP3 largo', 'MP3 corto', 'LC3 10 ms');
fprintf('%-34s %12d %12s %16d\n', 'Lineas por bloque', 576, '3 x 192', N);
fprintf('%-34s %12.1f %12.1f %16.1f\n', 'Resolucion en frecuencia [Hz]', dfL, dfS, dfC);
fprintf('%-34s %12.2f %12.2f %16.2f\n', 'Avance por bloque [ms]', 1000*576/fs, 1000*192/fs, 1000*N/fs);
fprintf('%-34s %12.1f %12.1f %16.1f\n', 'Largo de la ventana [ms]', 1000*36*32/fs, 1000*12*32/fs, 1000*2*N/fs);
fprintf('%-34s %12s %12s %16s\n', 'Solapamiento', '50 %', '50 %', sprintf('%d de %d', nz - N, N));
fprintf('%-34s %12s %12s %16s\n', 'Ancho de banda codificado', '22.05 kHz', '22.05 kHz', '18.4 kHz');
fprintf('%-34s %29s %16s\n', 'Transitorios', 'conmutacion de ventanas', 'TNS (sin cambio)');
fprintf('%-34s %29s %16.1f\n', 'Retardo algoritmico [ms]', '24.0 (dec. propio, P5)', 12.5 * 48000 / fs);
fprintf(['\nEl LC3 usa la MISMA MDCT del P3, pero con una ventana asimetrica de bajo retardo: los 180 ceros del final\n' ...
         'hacen que el codificador no espere esas muestras, y el solapamiento corto (%d muestras) baja el retardo a\n' ...
         '12.5 ms a 48 kHz (10 ms de trama + 2.5 ms). No conmuta ventanas: los transitorios se tratan con TNS\n' ...
         '(prediccion lineal en frecuencia), que da forma temporal al ruido dentro de la trama. Por eso el pre-eco\n' ...
         'del 3(f) se controla de otra manera.\n'], nz - N);

%% Figura
fig = figure('Name', 'P10f MDCT LC3 frente a MP3', 'Position', [40 40 1250 760]);
tC = 1000 * (0:2*N-1) / fs;
subplot(2, 2, 1); hold on; grid on;
plot(tC, w, 'g-', 'LineWidth', 1.6); plot(tC, ws, 'k--', 'LineWidth', 1.1); plot(tC, flipud(w), 'g:', 'LineWidth', 1.1);
xlabel('Tiempo [ms] (fs = 44.1 kHz)'); ylabel('Amplitud'); xlim([0 tC(end)]);
title('LC3, trama de 10 ms: ventana de bajo retardo (2N = 960)');
legend({'LC3 analisis w', 'Seno de 2N (referencia)', 'LC3 sintesis (w invertida)'}, 'Location', 'south');

subplot(2, 2, 2); hold on; grid on;
iL = 0:35; iS = 0:11;
stem(1000 * iL * 32 / fs, sin(pi / 36 * (iL + 0.5)), 'k', 'filled');
stem(1000 * iS * 32 / fs, sin(pi / 12 * (iS + 0.5)), 'r', 'filled');
xlabel('Tiempo [ms] (muestras de subbanda, fs/32)'); ylabel('Amplitud');
title('MP3 (P3): ventanas seno sobre cada subbanda');
legend({'Larga, 36 muestras', 'Corta, 12 muestras'}, 'Location', 'south');

subplot(2, 2, 3); hold on; grid on;
L = 16384; f = (0:L/2) / L * fs;
WC = 20 * log10(abs(fft(w, L)) + eps); WC = WC - max(WC);
WS = 20 * log10(abs(fft(ws, L)) + eps); WS = WS - max(WS);
plot(f(2:end), WC(2:L/2+1), 'g-', 'LineWidth', 1.3); plot(f(2:end), WS(2:L/2+1), 'k--');
set(gca, 'XScale', 'log'); xlim([10 2000]); ylim([-100 5]);
xlabel('Frecuencia [Hz] (log)'); ylabel('|W(f)| [dB]');
title('Respuesta de las ventanas (2N = 960 a 44.1 kHz)'); legend({'LC3', 'Seno'}, 'Location', 'southwest');

subplot(2, 2, 4); hold on; grid on;
tt = (0:numel(x)-1) / fs * 1000;
plot(tt, yv{1}, 'g-'); plot(tt, yv{2}, 'k--');
xlabel('Tiempo [ms]'); ylabel('x_{rec} - x'); title(sprintf('Reconstruccion (ruido blanco): max|error| %.1e (LC3)', err(1)));
legend({'LC3', 'Seno'}, 'Location', 'north');
saveas(fig, fullfile(rutaDatos, 'p10f_mdct_lc3.png'));
fprintf('\nGuardado: datos/p10f_mdct_lc3.png\n');

%% MT417 - LABORATORIO 3-4 - PROBLEMA 8(b): forma de realizacion de un IIR en punto flotante
% Compatible con MATLAB R2021a o superior. Sin toolboxes. Autocontenido.
% 1) Tabla de costo de las cuatro formas de un biquad (DF-I, DF-II, DF-I transpuesta, DF-II transpuesta).
% 2) Experimento en precision simple (la FPU del ESP32 solo hace float de 32 bits; double se emula por
%    software): ruido blanco a traves de cuatro biquads del sistema, cada uno en las cuatro formas con
%    aritmetica single, contra una referencia en double. Se mide la SNR del error y el maximo de los nodos
%    internos (lo que limita el rango util de la forma).
% 3) Por que secciones de segundo orden en cascada: un Butterworth LP de orden 8 en forma directa con
%    coeficientes redondeados a single contra el mismo filtro como 4 SOS.
% 4) dsps_biquad_f32_ae32 de esp-dsp: forma y convencion de signos.
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
fs = 44100;

fprintf('PROBLEMA 8(b): formas de realizacion de un biquad\n\n');
fprintf('%-26s %6s %6s %8s  %s\n', 'Forma', 'Mult.', 'Sumas', 'Estados', 'Observacion');
fprintf('%-26s %6d %6d %8d  %s\n', 'Directa I (DF-I)', 5, 4, 4, 'Un solo sumador: sin desborde interno en punto fijo');
fprintf('%-26s %6d %6d %8d  %s\n', 'Directa II (DF-II)', 5, 4, 2, 'Polos primero: nodo w con ganancia 1/A(z), puede ser enorme');
fprintf('%-26s %6d %6d %8d  %s\n', 'DF-I transpuesta', 5, 4, 4, 'Polos primero, igual problema que DF-II, y 4 estados');
fprintf('%-26s %6d %6d %8d  %s\n\n', 'DF-II transpuesta', 5, 4, 2, 'Ceros primero; minima memoria y buen comportamiento en float');

% ---------- 2) experimento en single ----------
casos = {
  'HPF 20 Hz (Butterworth 2do orden)', 'hpf',      20,   1/sqrt(2), 0
  'Low-shelf 200 Hz, +12 dB',          'lowshelf', 200,  1/sqrt(2), 12
  'Peaking 1 kHz, Q 0.707, +12 dB',    'peaking',  1000, 1/sqrt(2), 12
  'High-shelf 8 kHz, +12 dB',          'highshelf',8000, 1/sqrt(2), 12
};
formas = {'DF1', 'DF2', 'TDF1', 'TDF2'};
rng(7);
x = 0.25 * randn(round(0.5 * fs), 1);                 % 0.5 s de ruido blanco, -12 dBFS RMS
snr = zeros(size(casos, 1), 4); wm = snr; gDC = zeros(size(casos, 1), 1);
for i = 1:size(casos, 1)
    [b, a] = mt417_rbj(casos{i, 2}, casos{i, 3}, fs, casos{i, 4}, casos{i, 5});
    yref = filter(b, a, x);                           % referencia en double
    gDC(i) = 1 / abs(sum(a));                         % ganancia de 1/A(z) en continua
    for k = 1:4
        [y, wm(i, k)] = mt417_biquad_forma(b, a, x, formas{k}, 'single');
        e = y - yref;
        snr(i, k) = 10 * log10(sum(yref.^2) / sum(e.^2));
    end
end
fprintf('SNR del error en precision simple [dB] (mayor es mejor). Referencia: filtro en double.\n');
fprintf('%-36s %8s %8s %8s %8s %12s\n', 'Filtro', formas{:}, '|1/A(1)|');
for i = 1:size(casos, 1)
    fprintf('%-36s %8.1f %8.1f %8.1f %8.1f %12.1f\n', casos{i, 1}, snr(i, :), gDC(i));
end
fprintf('\nMaximo de los nodos internos (estados) con entrada de 0.25 RMS:\n');
fprintf('%-36s %8s %8s %8s %8s\n', 'Filtro', formas{:});
for i = 1:size(casos, 1)
    fprintf('%-36s %8.2f %8.2f %8.2f %8.2f\n', casos{i, 1}, wm(i, :));
end
[~, peor] = min(min(snr, [], 1));
fprintf('\nForma con la peor SNR en el peor caso: %s\n', formas{peor});
assert(all(snr(:) > 60), 'Alguna forma en single dio una SNR menor que 60 dB (revisar)');

% ---------- 3) forma directa de orden 8 contra cascada de SOS ----------
N = 8; fc = 200; k = 1:N;
Wc = 2*fs*tan(pi*fc/fs);
sos = mt417_bilineal_zpk([], Wc*exp(1j*pi*(2*k+N-1)/(2*N)), Wc^N, fs);
bD = 1; aD = 1;
for s = 1:size(sos, 1), bD = conv(bD, sos(s, 1:3)); aD = conv(aD, sos(s, 4:6)); end
aDs = double(single(aD)); bDs = double(single(bD));
sosS = double(single(sos));
rD  = 0; for s = 1:4, rD = max(rD, max(abs(roots(sos(s, 4:6))))); end   % polos exactos, desde las SOS
rDs = max(abs(roots(aDs)));
rS  = 0; for s = 1:4, rS = max(rS, max(abs(roots(sosS(s, 4:6))))); end
ff = logspace(0, log10(fs/2), 3000);
gRef = 20*log10(abs(mt417_resp(sos, [], ff, fs)));
gS   = 20*log10(abs(mt417_resp(sosS, [], ff, fs)));
gDs  = 20*log10(abs(mt417_resp(bDs, aDs, ff, fs)));
fprintf('\nButterworth LP N=8, fc = %g Hz, fs = %g Hz:\n', fc, fs);
fprintf('  radio maximo de polos, coeficientes exactos       : %.6f\n', rD);
if rDs >= 1, txt = '-> INESTABLE'; else, txt = ''; end
fprintf('  forma directa (9 coef. de A) redondeados a single : %.6f %s\n', rDs, txt);
fprintf('  4 secciones SOS redondeadas a single              : %.6f\n', rS);
bp = ff > 20 & ff < 150;
if rDs >= 1, txt = 'inestable'; else, txt = sprintf('%.2e dB', max(abs(gDs(bp) - gRef(bp)))); end
fprintf('  maxima desviacion de |H| en la banda de paso (20-150 Hz): SOS %.2e dB | directa %s\n', max(abs(gS(bp) - gRef(bp))), txt);
assert(rS < 1, 'La cascada SOS en single deberia seguir estable');

% ---------- 4) esp-dsp ----------
fprintf(['\nesp-dsp, dsps_biquad_f32_ae32 (y su version en C dsps_biquad_f32_ansi.c):\n' ...
         '  coef = {b0, b1, b2, a1, a2}, w = {w1, w2}\n' ...
         '  d = x - a1*w1 - a2*w2;   y = b0*d + b1*w1 + b2*w2;   w2 = w1; w1 = d;\n' ...
         '  -> forma directa II (no transpuesta). a1 y a2 se RESTAN: el denominador es 1 + a1 z^-1 + a2 z^-2,\n' ...
         '     la misma convencion que [b,a] de MATLAB, asi que los coeficientes se copian sin cambiar signos.\n' ...
         '  (Confirmar abriendo managed_components/espressif__esp-dsp/modules/iir/biquad/ tras el primer build.)\n']);

% ---------- figuras ----------
fig = figure('Name', 'P8b formas', 'Position', [40 40 1100 480]);
subplot(1, 2, 1);
bar(snr); grid on; set(gca, 'XTickLabel', {'HPF 20', 'LS 200', 'PK 1k', 'HS 8k'});
ylabel('SNR del error [dB]'); xlabel('Filtro'); legend(formas, 'Location', 'southeast');
title('Biquads en precision simple contra referencia double');
subplot(1, 2, 2);
semilogx(ff, gRef, 'k', ff, gS, 'b--', 'LineWidth', 1.2); grid on; hold on;
if rDs < 1, semilogx(ff, gDs, 'r', 'LineWidth', 1.0); end
xlim([1 fs/2]); ylim([-100 5]); xlabel('Frecuencia [Hz]'); ylabel('|H| [dB]');
title(sprintf('Butterworth LP N=8, fc=%g Hz: radio de polos en directa single = %.5f', fc, rDs));
if rDs < 1, legend('Exacto', 'SOS en single', 'Directa en single', 'Location', 'southwest');
else, legend('Exacto', 'SOS en single', 'Location', 'southwest'); end
saveas(fig, fullfile(rutaDatos, 'p8b_formas_realizacion.png'));
save(fullfile(rutaDatos, 'p8b_formas.mat'), 'casos', 'formas', 'snr', 'wm', 'gDC', 'rD', 'rDs', 'rS');
fprintf('\nGuardado: datos/p8b_formas_realizacion.png, p8b_formas.mat\n');


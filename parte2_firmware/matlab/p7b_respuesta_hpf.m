%% MT417 - LABORATORIO 3-4 - PROBLEMA 7(b): respuesta del filtro paso-alto de 20 Hz del firmware
% Compatible con MATLAB R2021a o superior. No usa toolboxes. Autocontenido (no necesita capturas).
% Filtro de 1er orden por transformada bilineal con predistorsion (a = tan(pi*fc/fs)):
%   H(z) = 1/(1+a) * (1 - z^-1) / (1 - (1-a)/(1+a) z^-1)
% Calcula modulo y fase con freqz propio (sin toolboxes) y verifica: |H(fc)| = -3.01 dB, |H(60 Hz)| ~ -0.46 dB,
% ganancia en continua = 0 (cero en z = 1) y ganancia en altas frecuencias = 0 dB. Guarda datos/p7b_respuesta_hpf.png.
clc; close all; clear;
fs = 44100; fc = 20;
a = tan(pi * fc / fs); b = [1 -1] / (1 + a); den = [1, -(1 - a) / (1 + a)];
f = logspace(0, log10(fs / 2), 2000); w = 2 * pi * f / fs; z = exp(1j * w);
H = (b(1) + b(2) * z.^-1) ./ (den(1) + den(2) * z.^-1);
mag = 20 * log10(abs(H)); fase = unwrap(angle(H)) * 180 / pi;
g = @(f0) 20 * log10(abs((b(1) + b(2) * exp(-1j*2*pi*f0/fs)) / (den(1) + den(2) * exp(-1j*2*pi*f0/fs))));
fprintf('Filtro paso-alto de 1er orden: fc = %g Hz, fs = %g Hz, a = %.6g\n', fc, fs, a);
fprintf('  |H(20 Hz)|  = %6.2f dB   (esperado -3.01)\n  |H(60 Hz)|  = %6.2f dB   (esperado -0.46)\n  |H(1 kHz)|  = %6.3f dB\n  |H(100 Hz)| = %6.2f dB\n', g(20), g(60), g(1000), g(100));
assert(abs(g(20) + 3.01) < 0.05 && abs(g(60) + 0.46) < 0.05, 'La respuesta no coincide con la teorica');
assert(abs(sum(b)) < 1e-12, 'Debe haber un cero en continua');
rutaScript = fileparts(mfilename('fullpath')); if isempty(rutaScript), rutaScript = pwd; end
raiz = fullfile(rutaScript, '..', '..'); if exist(fullfile(raiz, 'datos'), 'dir') ~= 7, mkdir(fullfile(raiz, 'datos')); end
fig = figure('Name', 'P7b HPF', 'Position', [60 60 900 560]);
subplot(2,1,1); semilogx(f, mag, 'b', 'LineWidth', 1.3); hold on; grid on; plot([fc fc], [-60 5], 'r--'); plot(fc, g(fc), 'ro', 'MarkerFaceColor', 'r');
xlim([1 2e4]); ylim([-60 5]); ylabel('|H| [dB]'); title(sprintf('Paso-alto de 1er orden, fc = %g Hz (fs = %g Hz)', fc, fs));
legend('|H(f)|', 'fc', '-3 dB', 'Location', 'southeast');
subplot(2,1,2); semilogx(f, fase, 'b', 'LineWidth', 1.3); grid on; xlim([1 2e4]); xlabel('Frecuencia [Hz]'); ylabel('Fase [grados]');
saveas(fig, fullfile(raiz, 'datos', 'p7b_respuesta_hpf.png'));
fprintf('Guardado: datos/p7b_respuesta_hpf.png\n');

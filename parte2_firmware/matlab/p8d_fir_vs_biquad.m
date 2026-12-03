%% MT417 - LABORATORIO 3-4 - PROBLEMA 8(d): FIR de orden 64 (Hamming) contra biquad Butterworth
% Compatible con MATLAB R2021a o superior. Sin toolboxes. Autocontenido.
% Ambos paso-bajo con fc = 4 kHz y fs = 16 kHz (los valores del enunciado).
%   FIR: ventana de Hamming de 65 coeficientes sobre la sinc ideal; ganancia unitaria en continua.
%        Con el metodo de ventanas, fc queda en el punto de -6 dB (mitad de amplitud).
%   IIR: Butterworth de 2do orden por bilineal con predistorsion (-3 dB en fc).
% Compara modulo, fase y retardo de grupo, el costo por muestra, y exporta los coeficientes en
% precision simple como cabecera C para esp-dsp (datos/p8d_coef_filtros.h).
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
fs = 16000; fc = 4000; N = 64; L = N + 1;

n  = (0:N).' - N/2;
wc = 2 * fc / fs;                                   % fc normalizada a fs/2
x_ = wc * n; sincx = ones(size(x_)); k_ = x_ ~= 0; sincx(k_) = sin(pi*x_(k_)) ./ (pi*x_(k_));
hd = wc * sincx;
h  = hd .* mt417_hamming(L);
h  = h / sum(h);                                    % 0 dB en continua
assert(max(abs(h - flipud(h))) < 1e-15, 'El FIR debe ser simetrico (fase lineal)');

Wc = 2 * fs * tan(pi * fc / fs);
pa = Wc * exp(1j * pi * [3 5] / 4);
sos = mt417_bilineal_zpk([], pa, Wc^2, fs);
bI = sos(1, 1:3); aI = sos(1, 4:6);
[bR, aR] = mt417_rbj('lpf', fc, fs, 1/sqrt(2));
assert(max(abs([bI - bR, aI - aR])) < 1e-12, 'El Butterworth 2do orden debe coincidir con el LPF del cookbook (Q = 0.707)');

f = linspace(0, fs/2, 4001); f(end) = fs/2 - 1e-6;
HF = mt417_resp(h.', 1, f, fs);  HI = mt417_resp(bI, aI, f, fs);
gF = 20*log10(abs(HF) + 1e-12);  gI = 20*log10(abs(HI) + 1e-12);
gdF = mt417_retardo_grupo(h.', 1, f(1:end-1), fs);
gdI = mt417_retardo_grupo(bI, aI, f(1:end-1), fs);
val = @(g, fx) interp1(f, g, fx);

fprintf('PROBLEMA 8(d): paso-bajo fc = %g Hz, fs = %g Hz\n', fc, fs);
fprintf('Biquad Butterworth: b = [%.9f %.9f %.9f]  a = [1 %.9f %.9f]\n', bI, aI(2:3));
fprintf('FIR: %d coeficientes, h[32] = %.9f, simetrico\n\n', L, h(N/2+1));
fprintf('%-30s %12s %12s\n', '', 'FIR N=64', 'Biquad');
fprintf('%-30s %12.2f %12.2f\n', '|H| en 2 kHz [dB]', val(gF, 2000), val(gI, 2000));
fprintf('%-30s %12.2f %12.2f\n', '|H| en fc = 4 kHz [dB]', val(gF, 4000), val(gI, 4000));
fprintf('%-30s %12.2f %12.2f\n', '|H| en 5 kHz [dB]', val(gF, 5000), val(gI, 5000));
fprintf('%-30s %12.2f %12.2f\n', '|H| en 6 kHz [dB]', val(gF, 6000), val(gI, 6000));
fprintf('%-30s %12.2f %12.2f\n', 'Peor atenuacion 5-8 kHz [dB]', max(gF(f >= 5000)), max(gI(f >= 5000)));
iF3 = find(gF < -3, 1); iI3 = find(gI < -3, 1);
fprintf('%-30s %12.0f %12.0f\n', 'Frecuencia de -3 dB [Hz]', f(iF3), f(iI3));
fprintf('%-30s %12.2f %12.2f\n', 'Retardo de grupo en DC [ms]', 1000*gdF(1)/fs, 1000*gdI(1)/fs);
fprintf('%-30s %12.2f %12.2f\n', 'Retardo de grupo en 3 kHz [ms]', 1000*interp1(f(1:end-1), gdF, 3000)/fs, 1000*interp1(f(1:end-1), gdI, 3000)/fs);
fprintf('%-30s %12s %12s\n', 'Fase', 'lineal', 'no lineal');
fprintf('%-30s %12d %12d\n', 'Multiplicaciones por muestra', L, 5);
fprintf('%-30s %12d %12d\n', 'Memoria de estado (floats)', N, 2);
assert(abs(val(gI, 4000) + 3.0103) < 1e-3, 'Butterworth: -3 dB en fc');
assert(abs(val(gF, 4000) + 6.02) < 0.3, 'FIR por ventana: aprox. -6 dB en fc');
pb = f(1:end-1) < 3500;
assert(max(abs(gdF(pb) - N/2)) < 1e-6 * N, 'FIR: retardo de grupo constante = N/2 en la banda de paso');

% ---------- cabecera C en precision simple ----------
hs = single(h); bs = single(bI); as = single(aI);
nombre = fullfile(rutaDatos, 'p8d_coef_filtros.h');
fid = fopen(nombre, 'w');
fprintf(fid, '/* MT417 Lab 3-4, Problema 8(d). Generado por p8d_fir_vs_biquad.m. No editar a mano.\n');
fprintf(fid, ' * Paso-bajo fc = %g Hz, fs = %g Hz, coeficientes en precision simple. */\n', fc, fs);
fprintf(fid, '#pragma once\n\n#define P8_FS_HZ %d\n#define P8_FC_HZ %d\n#define P8_FIR_NCOEF %d\n\n', fs, fc, L);
fprintf(fid, '/* FIR por ventana de Hamming, orden %d. Simetrico, h[n] = h[N-n]: el orden en que la\n', N);
fprintf(fid, ' * biblioteca recorra los coeficientes no cambia el resultado. Suma = 1 (0 dB en continua). */\n');
fprintf(fid, 'static const float p8_fir_lp4k[P8_FIR_NCOEF] = {\n');
for k = 1:L
    if k < L, fprintf(fid, '    %.9ef,\n', hs(k)); else, fprintf(fid, '    %.9ef\n', hs(k)); end
end
fprintf(fid, '};\n\n/* Biquad Butterworth 2do orden, orden de esp-dsp {b0, b1, b2, a1, a2}, a0 = 1. */\n');
fprintf(fid, 'static const float p8_biquad_lp4k[5] = { %.9ef, %.9ef, %.9ef, %.9ef, %.9ef };\n', bs, as(2:3));
fclose(fid);
txt = fileread(nombre);
assert(numel(strfind(txt, 'e')) >= L + 5, 'Cabecera incompleta');
fprintf('\nCabecera C: datos/p8d_coef_filtros.h (%d coef. FIR + 5 del biquad)\n', L);

% ---------- figuras ----------
fig = figure('Name', 'P8d', 'Position', [40 40 1000 820]);
subplot(3, 1, 1);
plot(f/1000, gF, 'b', f/1000, gI, 'r', 'LineWidth', 1.3); grid on; hold on;
plot([fc fc]/1000, [-90 5], 'k--'); ylim([-90 5]); xlim([0 fs/2/1000]);
ylabel('|H| [dB]'); title(sprintf('Paso-bajo fc = %g kHz, fs = %g kHz: FIR Hamming N = %d contra biquad Butterworth', fc/1000, fs/1000, N));
legend('FIR N = 64', 'Biquad 2do orden', 'f_c', 'Location', 'southwest');
subplot(3, 1, 2);
plot(f/1000, unwrap(angle(HF))*180/pi, 'b', f/1000, unwrap(angle(HI))*180/pi, 'r', 'LineWidth', 1.3); grid on;
xlim([0 fs/2/1000]); ylabel('Fase [grados]'); legend('FIR', 'Biquad', 'Location', 'southwest');
subplot(3, 1, 3);
fpb = f(1:end-1); fpb = fpb(pb);   % FIR solo en la banda de paso: en sus ceros el calculo numerico no tiene sentido
plot(fpb/1000, 1000*gdF(pb)/fs, 'b', f(1:end-1)/1000, 1000*gdI/fs, 'r', 'LineWidth', 1.3); grid on;
xlim([0 fs/2/1000]); ylim([0 2.5]); xlabel('Frecuencia [kHz]'); ylabel('Retardo de grupo [ms]');
legend('FIR (constante, N/2 = 32 muestras)', 'Biquad', 'Location', 'east');
saveas(fig, fullfile(rutaDatos, 'p8d_fir_vs_biquad.png'));
fig2 = figure('Name', 'P8d h', 'Position', [60 60 800 360]);
stem(0:N, h, 'filled', 'MarkerSize', 3); grid on; xlabel('n'); ylabel('h[n]');
title('Respuesta al impulso del FIR (Hamming, N = 64, f_c = 4 kHz, f_s = 16 kHz)'); xlim([0 N]);
saveas(fig2, fullfile(rutaDatos, 'p8d_fir_impulso.png'));
save(fullfile(rutaDatos, 'p8d_fir_biquad.mat'), 'h', 'bI', 'aI', 'fs', 'fc', 'N');
fprintf('Guardado: datos/p8d_fir_vs_biquad.png, p8d_fir_impulso.png, p8d_fir_biquad.mat\n');




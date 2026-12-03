%% MT417 - LABORATORIO 3-4 - PROBLEMA 8(a): seis filtros IIR por transformada bilineal con predistorsion
% Compatible con MATLAB R2021a o superior. Sin toolboxes. Autocontenido.
% fs = 44.1 kHz: la frecuencia de muestreo del sistema elegida en el Problema 7.
%   1) Paso-bajo Butterworth, orden 4, fc = 4 kHz                (polos analogicos -> bilineal -> 2 SOS)
%   2) Paso-alto Chebyshev I, orden 4, rizado 1 dB, fc = 100 Hz   (prototipo LP -> transf. LP-HP -> bilineal)
%   3) Paso-banda de 2do orden, f0 = 1 kHz, Q = 2                 (biquad analogico -> bilineal en f0)
%   4) Notch, f0 = 60 Hz (zumbido de red en Peru), Q = 10
%   5) Peaking EQ, f0 = 1 kHz, Q = 1, +6 dB
%   6) Low-shelf, f0 = 200 Hz, +6 dB, S = 1 (Q = 0.707)
% Para cada uno imprime H(z), la ecuacion en diferencias y verificaciones numericas; grafica modulo y
% fase, y una figura que justifica la predistorsion. Los biquads 3-6 se obtienen del prototipo analogico
% y se comparan con las formulas de Bristow-Johnson: deben coincidir (son la misma bilineal).
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
fs = 44100;
f  = logspace(log10(10), log10(fs/2), 3000);
dB = @(H) 20 * log10(abs(H) + 1e-300);

F = struct('nombre', {}, 'sos', {}, 'marca', {});

% ---------- 1) Butterworth paso-bajo ----------
N = 4; fc = 4000;
Wc = 2 * fs * tan(pi * fc / fs);                         % predistorsion
k  = 1:N;
pa = Wc * exp(1j * pi * (2*k + N - 1) / (2*N));          % polos en el semiplano izquierdo
sos1 = mt417_bilineal_zpk([], pa, Wc^N, fs);
F(end+1) = struct('nombre', sprintf('Butterworth LP N=%d, fc=%g Hz', N, fc), 'sos', sos1, 'marca', fc);
g = dB(mt417_resp(sos1, [], [0 fc], fs));
assert(abs(g(1)) < 1e-9 && abs(g(2) + 3.0103) < 1e-3, 'Butterworth: |H(0)| = 0 dB y |H(fc)| = -3.01 dB');

% ---------- 2) Chebyshev I paso-alto ----------
N = 4; rp = 1; fc = 100;
ep = sqrt(10^(rp/10) - 1); mu = asinh(1/ep) / N;
th = pi * (2*(1:N) - 1) / (2*N);
p0 = -sinh(mu) * sin(th) + 1j * cosh(mu) * cos(th);     % prototipo LP con Omega_p = 1
Wc = 2 * fs * tan(pi * fc / fs);
paHP = Wc ./ p0;                                         % s -> Wc / s
k0 = 1 / sqrt(1 + ep^2);                                 % N par: ganancia en la banda de paso = -rp dB en el extremo superior
sos2 = mt417_bilineal_zpk(zeros(1, N), paHP, k0, fs);
F(end+1) = struct('nombre', sprintf('Chebyshev I HP N=%d, %g dB, fc=%g Hz', N, rp, fc), 'sos', sos2, 'marca', fc);
fpb = logspace(log10(fc), log10(fs/2*0.999), 2000);
gpb = dB(mt417_resp(sos2, [], fpb, fs));
assert(abs(dB(mt417_resp(sos2, [], fc, fs)) + rp) < 1e-3, 'Chebyshev: |H(fc)| = -rp');
assert(max(gpb) < 1e-6 && min(gpb) > -rp - 1e-3, 'Chebyshev: rizado fuera de [-rp, 0] dB');

% ---------- 3-6) biquads: prototipo analogico -> bilineal con predistorsion en f0 ----------
biq = {
  'Paso-banda (0 dB en f0)', 'bpf',      1000, 2,  0, @(Q,A) {[0 1/Q 0],        [1 1/Q 1]}
  'Notch',                   'notch',      60, 10, 0, @(Q,A) {[1 0 1],          [1 1/Q 1]}
  'Peaking EQ',              'peaking',  1000, 1,  6, @(Q,A) {[1 A/Q 1],        [1 1/(A*Q) 1]}
  'Low-shelf',               'lowshelf',  200, 1/sqrt(2), 6, @(Q,A) {A*[1 sqrt(A)/Q A], [A sqrt(A)/Q 1]}
};
for i = 1:size(biq, 1)
    [nom, tipo, f0, Q, gdb, proto] = biq{i, :};
    A = 10^(gdb/40);
    c = proto(Q, A);
    [b, a] = mt417_bilineal_biquad(c{1}, c{2}, f0, fs);
    [bR, aR] = mt417_rbj(tipo, f0, fs, Q, gdb);
    err = max(abs([b - bR, a - aR]));
    assert(err < 1e-12, '%s: el prototipo + bilineal no coincide con el cookbook (%g)', nom, err);
    F(end+1) = struct('nombre', sprintf('%s, f0=%g Hz, Q=%.3g, %+g dB', nom, f0, Q, gdb), ...
                      'sos', [b a], 'marca', f0); %#ok<SAGROW>
end
gp = dB(mt417_resp(F(5).sos, [], 1000, fs)); assert(abs(gp - 6) < 1e-9, 'Peaking: +6 dB en f0');
gn = dB(mt417_resp(F(4).sos, [], 60, fs));   assert(gn < -200, 'Notch: cero en 60 Hz');
gl = dB(mt417_resp(F(6).sos, [], [1 fs/2], fs));
assert(abs(gl(1) - 6) < 0.01 && abs(gl(2)) < 0.01, 'Low-shelf: +6 dB en graves, 0 dB en agudos');

% ---------- salida de texto: H(z), ecuacion en diferencias, polos ----------
fprintf('PROBLEMA 8(a): filtros IIR por bilineal con predistorsion, fs = %g Hz\n', fs);
fprintf('Convencion: H(z) = prod (b0 + b1 z^-1 + b2 z^-2)/(1 + a1 z^-1 + a2 z^-2)\n');
fprintf('            y[n] = b0 x[n] + b1 x[n-1] + b2 x[n-2] - a1 y[n-1] - a2 y[n-2]   (por seccion)\n\n');
for i = 1:numel(F)
    fprintf('%d) %s\n', i, F(i).nombre);
    S = F(i).sos;
    for s = 1:size(S, 1)
        fprintf('   seccion %d: b = [% .9f % .9f % .9f]   a = [1 % .9f % .9f]   |polos| = %.6f\n', ...
                s, S(s,1:3), S(s,5:6), max(abs(roots(S(s,4:6)))));
    end
    assert(max(abs(roots(S(1,4:6)))) < 1, 'Filtro inestable');
end
s = F(5).sos;
fprintf(['\nEjemplo (peaking): y[n] = %.6f x[n] %+.6f x[n-1] %+.6f x[n-2] %+.6f y[n-1] %+.6f y[n-2]\n'], ...
        s(1), s(2), s(3), -s(5), -s(6));

% ---------- predistorsion: Butterworth LP fc = 8 kHz con y sin predistorsion ----------
fc = 8000; N = 4; k = 1:N;
pn = exp(1j * pi * (2*k + N - 1) / (2*N));
Wsin = 2*pi*fc; Wcon = 2*fs*tan(pi*fc/fs);
sosSin = mt417_bilineal_zpk([], Wsin*pn, Wsin^N, fs);
sosCon = mt417_bilineal_zpk([], Wcon*pn, Wcon^N, fs);
fff = linspace(1, fs/2 - 1, 20000);
gSin = dB(mt417_resp(sosSin, [], fff, fs)); gCon = dB(mt417_resp(sosCon, [], fff, fs));
f3Sin = interp1(gSin(fff > 1000 & fff < 20000), fff(fff > 1000 & fff < 20000), -3.0103);
f3Con = interp1(gCon(fff > 1000 & fff < 20000), fff(fff > 1000 & fff < 20000), -3.0103);
fTeo  = fs/pi * atan(pi*fc/fs);
fprintf('\nPredistorsion (Butterworth LP N=4, fc pedida = %g Hz, fs = %g Hz):\n', fc, fs);
fprintf('  sin predistorsion: -3 dB en %.1f Hz (teoria fs/pi*atan(pi*fc/fs) = %.1f Hz), error %.1f %%\n', ...
        f3Sin, fTeo, 100*(f3Sin - fc)/fc);
fprintf('  con predistorsion: -3 dB en %.1f Hz\n', f3Con);
assert(abs(f3Con - fc) < 1 && abs(f3Sin - fTeo) < 2, 'Predistorsion: resultado inesperado');

% ---------- figuras ----------
fig1 = figure('Name', 'P8a modulo', 'Position', [40 40 1200 700]);
for i = 1:numel(F)
    subplot(2, 3, i);
    H = mt417_resp(F(i).sos, [], f, fs);
    semilogx(f, dB(H), 'b', 'LineWidth', 1.3); grid on; hold on;
    plot(F(i).marca, dB(mt417_resp(F(i).sos, [], F(i).marca, fs)), 'ro', 'MarkerFaceColor', 'r');
    xlim([10 fs/2]); ylim([-60 12]);
    xlabel('Frecuencia [Hz]'); ylabel('|H| [dB]'); title(F(i).nombre, 'FontSize', 8);
end
saveas(fig1, fullfile(rutaDatos, 'p8a_modulo.png'));

fig2 = figure('Name', 'P8a fase', 'Position', [60 60 1200 700]);
for i = 1:numel(F)
    subplot(2, 3, i);
    H = mt417_resp(F(i).sos, [], f, fs);
    semilogx(f, unwrap(angle(H)) * 180/pi, 'Color', [0 0.5 0], 'LineWidth', 1.3); grid on;
    xlim([10 fs/2]); xlabel('Frecuencia [Hz]'); ylabel('Fase [grados]'); title(F(i).nombre, 'FontSize', 8);
end
saveas(fig2, fullfile(rutaDatos, 'p8a_fase.png'));

fig3 = figure('Name', 'P8a predistorsion', 'Position', [80 80 900 500]);
plot(fff/1000, gSin, 'r', fff/1000, gCon, 'b', 'LineWidth', 1.3); grid on; hold on;
plot([fc fc]/1000, [-40 3], 'k--'); plot([0 fs/2]/1000, [-3.01 -3.01], 'k:');
xlim([0 fs/2/1000]); ylim([-40 3]);
xlabel('Frecuencia [kHz]'); ylabel('|H| [dB]');
title(sprintf('Butterworth LP N=4, fc = %g Hz: -3 dB en %.0f Hz sin predistorsion, %.0f Hz con ella', fc, f3Sin, f3Con));
legend('Sin predistorsion (\Omega_c = 2\pi f_c)', 'Con predistorsion (\Omega_c = 2 f_s tan(\pi f_c/f_s))', 'f_c', '-3 dB', 'Location', 'southwest');
saveas(fig3, fullfile(rutaDatos, 'p8a_predistorsion.png'));

save(fullfile(rutaDatos, 'p8a_filtros.mat'), 'F', 'fs', 'f3Sin', 'f3Con');
fprintf('\nGuardado: datos/p8a_modulo.png, p8a_fase.png, p8a_predistorsion.png, p8a_filtros.mat\n');
fprintf('P8(a): todas las verificaciones pasaron.\n');

%% MT417 - LABORATORIO 3-4 - PROBLEMA 9(a) y 9(b, parte teorica): ecualizador de tres bandas
% Compatible con MATLAB R2021a o superior. Sin toolboxes. Autocontenido.
% Low-shelf 200 Hz, peaking 1 kHz, high-shelf 8 kHz, Q = 0.707, ganancias en [-12, +12] dB, fs = 44.1 kHz.
%  1) Deriva los tres biquads desde su prototipo analogico con la bilineal predistorsionada en f0 y
%     comprueba que coinciden con las formulas de Bristow-Johnson (cookbook) en una rejilla de ganancias.
%  2) H(z) = H_LS H_PK H_HS: la respuesta en dB de la cascada es exactamente la suma de las tres.
%  3) Interaccion entre bandas: ganancia real en cada f0 contra la configurada, para varias configuraciones.
%  4) Para los shelving, Q = 1/sqrt(2) da los mismos coeficientes que la pendiente S = 1.
%  5) fs = 16 kHz: el high-shelf de 8 kHz cae en Nyquist (w0 = pi, alpha = 0) y degenera.
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
fs = 44100; f0 = [200 1000 8000]; Q = 1/sqrt(2);
dB = @(H) 20*log10(abs(H));
fprintf('PROBLEMA 9(a): ecualizador de tres bandas, fs = %g Hz, f0 = [%g %g %g] Hz, Q = %.4f\n\n', fs, f0, Q);

% ---------- 1) prototipo analogico + bilineal = cookbook ----------
proto = {
  'lowshelf',  @(A) {A*[1 sqrt(A)/Q A], [A sqrt(A)/Q 1]}       % A (s^2 + (sqrt(A)/Q) s + A) / (A s^2 + (sqrt(A)/Q) s + 1)
  'peaking',   @(A) {[1 A/Q 1], [1 1/(A*Q) 1]}                 % (s^2 + (A/Q) s + 1) / (s^2 + s/(A Q) + 1)
  'highshelf', @(A) {A*[A sqrt(A)/Q 1], [1 sqrt(A)/Q A]}       % A (A s^2 + (sqrt(A)/Q) s + 1) / (s^2 + (sqrt(A)/Q) s + A)
};
errMax = 0;
for k = 1:3
    for g = -12:1:12
        A = 10^(g/40); c = proto{k, 2}(A);
        [b, a] = mt417_bilineal_biquad(c{1}, c{2}, f0(k), fs);
        [bR, aR] = mt417_rbj(proto{k, 1}, f0(k), fs, Q, g);
        errMax = max(errMax, max(abs([b - bR, a - aR])));
    end
end
fprintf('1) Prototipo analogico + bilineal contra cookbook, 75 casos: error maximo %.2e\n', errMax);
assert(errMax < 1e-12, 'La derivacion no coincide con el cookbook');

% ---------- 2) la cascada suma en dB ----------
f = logspace(log10(20), log10(20000), 2000);
g = [9 -6 6];
sos = mt417_ecualizador(g, fs, f0, Q);
Hk = zeros(3, numel(f));
for k = 1:3, Hk(k, :) = mt417_resp(sos(k, 1:3), sos(k, 4:6), f, fs); end
bT = conv(conv(sos(1,1:3), sos(2,1:3)), sos(3,1:3));
aT = conv(conv(sos(1,4:6), sos(2,4:6)), sos(3,4:6));
HT = mt417_resp(bT, aT, f, fs);
e1 = max(abs(dB(HT) - sum(dB(Hk), 1)));
e2 = max(abs(HT - prod(Hk, 1)));
fprintf('2) H(z) = H_LS H_PK H_HS (orden 6): |H_T - prod H_k| max = %.1e ; |dB_T - sum dB_k| max = %.1e dB\n', e2, e1);
fprintf('   (el residuo ~1e-9 viene de evaluar el polinomio de orden 6 en forma directa: otra razon para usar SOS)\n');
assert(e1 < 1e-6 && e2 < 1e-6, 'La cascada no es el producto');

% ---------- 3) interaccion entre bandas ----------
conf = [12 0 0; 0 12 0; 0 0 12; 12 12 12; 12 -12 12; -12 12 -12; 6 -6 6; 9 0 -9];
fprintf('\n3) Ganancia real en cada f0 contra la configurada (Q = 0.707):\n');
fprintf('%-18s | %-26s | %-26s | %s\n', 'Config [dB]', 'Real en 200/1k/8k [dB]', 'Error en 200/1k/8k [dB]', 'Max |H| [dB]');
T = zeros(size(conf, 1), 7);
fd = logspace(log10(10), log10(fs/2*0.999), 4000);
for i = 1:size(conf, 1)
    s = mt417_ecualizador(conf(i, :), fs, f0, Q);
    real_ = dB(mt417_resp(s, [], f0, fs));
    T(i, :) = [real_, real_ - conf(i, :), max(dB(mt417_resp(s, [], fd, fs)))];
    fprintf('[%+3d %+3d %+3d]      | %7.2f %7.2f %7.2f    | %7.2f %7.2f %7.2f    | %6.2f\n', conf(i, :), T(i, :));
end
fprintf('   Un shelving de +12 dB vale +6 dB (la mitad, en dB) en su f0, y las colas de las otras bandas suman en cada f0.\n');
assert(abs(T(1,1) - 6) < 0.05 && abs(T(3,3) - 6) < 0.05, 'Un shelf con S = 1 debe valer G/2 en f0');
assert(abs(T(2,2) - 12) < 1e-9, 'El peaking vale exactamente G en f0');

% ---------- 4) Q = 0.707 equivale a S = 1 ----------
eS = 0;
for g = -12:12
    for k = [1 3]
        A = 10^(g/40); w0 = 2*pi*f0(k)/fs;
        alS = sin(w0)/2 * sqrt((A + 1/A)*(1/1 - 1) + 2);     % S = 1
        QS = sin(w0) / (2*alS);
        [b1, a1] = mt417_rbj(proto{k,1}, f0(k), fs, QS, g);
        [b2, a2] = mt417_rbj(proto{k,1}, f0(k), fs, 1/sqrt(2), g);
        eS = max(eS, max(abs([b1 - b2, a1 - a2])));
    end
end
fprintf('\n4) Shelving con S = 1 contra Q = 1/sqrt(2): diferencia maxima de coeficientes %.1e\n', eS);
fprintf('   (alpha = sin(w0)/2 * sqrt((A + 1/A)(1/S - 1) + 2) = sin(w0)/sqrt(2) = sin(w0)/(2 Q) con Q = 1/sqrt(2))\n');
assert(eS < 1e-14, 'S = 1 debe coincidir con Q = 0.707');

% ---------- 5) fs = 16 kHz: high-shelf de 8 kHz en Nyquist ----------
fprintf('\n5) Con fs = 16 kHz el high-shelf de 8 kHz cae en Nyquist: w0 = pi, sin(w0) = 0 -> alpha = 0.\n');
for g = [12 -12]
    [b, a] = mt417_rbj('highshelf', 8000, 16000, Q, g);
    fprintf('   G = %+3d dB: b = [%.4f %.4f %.4f]  a = [%.4f %.4f %.4f]  -> polos y ceros dobles en z = -1\n', g, b, a);
    ff = [100 1000 4000 7000];
    fprintf('            |H| en 100, 1k, 4k, 7k Hz = %s dB (el filtro se cancela: H = 1)\n', mat2str(round(dB(mt417_resp(b, a, ff, 16000))*1e6)/1e6));
    assert(max(abs(b - a)) < 1e-12, 'Con w0 = pi el high-shelf debe degenerar en H = 1');
end
fprintf('   Solucion adoptada: el sistema usa fs = 44.1 kHz (Problema 7), donde 8 kHz da w0 = %.3f rad,\n', 2*pi*8000/44100);
fprintf('   lejos de pi. Si se grabara a 16 kHz habria que bajar la banda de agudos (p. ej. a 4-5 kHz).\n');

% ---------- figuras ----------
cfgs = {[12 12 12], 'Tres bandas en +12 dB'; [12 -12 12], 'Graves y agudos +12, medios -12'; [9 -6 6], 'Ejemplo [+9 -6 +6]'};
fig = figure('Name', 'P9a', 'Position', [40 40 1200 420]);
col = [0.85 0.33 0.1; 0.2 0.6 0.2; 0.1 0.45 0.8];
for i = 1:3
    subplot(1, 3, i);
    s = mt417_ecualizador(cfgs{i,1}, fs, f0, Q);
    for k = 1:3
        semilogx(f, dB(mt417_resp(s(k,1:3), s(k,4:6), f, fs)), '--', 'Color', col(k,:), 'LineWidth', 1); hold on;
    end
    HT = mt417_resp(s, [], f, fs);
    semilogx(f, dB(HT), 'k', 'LineWidth', 1.8);
    plot(f0, cfgs{i,1}, 'rx', 'MarkerSize', 10, 'LineWidth', 2);
    plot(f0, dB(mt417_resp(s, [], f0, fs)), 'ko', 'MarkerFaceColor', 'k');
    grid on; xlim([20 20000]); ylim([-16 22]);
    xlabel('Frecuencia [Hz]'); ylabel('|H| [dB]'); title(cfgs{i,2});
    if i == 1, legend('Low-shelf 200 Hz', 'Peaking 1 kHz', 'High-shelf 8 kHz', 'Cascada', 'Configurada', 'Real en f_0', 'Location', 'southeast'); end
end
saveas(fig, fullfile(rutaDatos, 'p9a_ecualizador.png'));
save(fullfile(rutaDatos, 'p9a_ecualizador.mat'), 'conf', 'T', 'fs', 'f0', 'Q');
fprintf('\nGuardado: datos/p9a_ecualizador.png, p9a_ecualizador.mat\n');

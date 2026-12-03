%% MT417 - LABORATORIO 3-4 - PROBLEMA 8(c): low-shelf de 200 Hz, radio de polos y redondeo a single
% Compatible con MATLAB R2021a o superior. Sin toolboxes. Autocontenido.
% Low-shelf de Bristow-Johnson, f0 = 200 Hz, S = 1 (Q = 0.707), ganancia +12 dB (extremo del rango del EQ).
% Para fs = 16 kHz y 44.1 kHz, y luego un barrido de fs de 8 a 192 kHz:
%   - radio de los polos r = sqrt(a2) (polos complejos) o el mayor |p| (polos reales)
%   - distancia de los polos a z = 1 y sensibilidad
%   - desviacion maxima de |H| (20 Hz .. fs/2) al redondear los 5 coeficientes a precision simple
%   - desviacion de la ganancia en continua (donde el redondeo pesa mas)
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
f0 = 200; Q = 1/sqrt(2); G = 12;

fsLista = [8000 11025 16000 22050 32000 44100 48000 88200 96000 176400 192000];
R = zeros(numel(fsLista), 6);   % fs, r, 1-r, desv max dB, desv DC dB, |1/A(1)|
for i = 1:numel(fsLista)
    fs = fsLista(i);
    [b, a] = mt417_rbj('lowshelf', f0, fs, Q, G);
    p = roots(a); r = max(abs(p));
    bs = double(single(b)); as = double(single(a));
    f = logspace(log10(20), log10(fs/2 * 0.999), 4000);
    d  = 20*log10(abs(mt417_resp(bs, as, f, fs))) - 20*log10(abs(mt417_resp(b, a, f, fs)));
    dDC = 20*log10(abs(sum(bs)/sum(as))) - 20*log10(abs(sum(b)/sum(a)));
    R(i, :) = [fs, r, 1 - r, max(abs(d)), abs(dDC), 1/abs(sum(a))];
end

fprintf('PROBLEMA 8(c): low-shelf f0 = %g Hz, S = 1, %+g dB; coeficientes redondeados a single\n\n', f0, G);
for fs = [16000 44100]
    [b, a] = mt417_rbj('lowshelf', f0, fs, Q, G);
    p = roots(a);
    fprintf('fs = %6g Hz: b = [%.9f %.9f %.9f]  a = [1 %.9f %.9f]\n', fs, b, a(2:3));
    fprintf('              polos = %s ; r = %.6f\n', mat2str(p.', 7), max(abs(p)));
    as = double(single(a)); bs = double(single(b));
    fprintf('              error de redondeo relativo de a1, a2: %.2e, %.2e\n', abs(as(2)-a(2))/abs(a(2)), abs(as(3)-a(3))/abs(a(3)));
end
fprintf('\n%9s %10s %10s %14s %14s %10s\n', 'fs [Hz]', 'r', '1 - r', 'max|dH| [dB]', '|dH(DC)| [dB]', '|1/A(1)|');
for i = 1:size(R, 1)
    fprintf('%9g %10.6f %10.2e %14.2e %14.2e %10.1f\n', R(i, :));
end
i16 = find(fsLista == 16000); i44 = find(fsLista == 44100);
fprintf('\nResumen: al pasar de 16 kHz a 44.1 kHz los polos se acercan a z = 1 (1 - r: %.4f -> %.4f)\n', R(i16,3), R(i44,3));
fprintf('y la desviacion maxima por redondear a single pasa de %.1e a %.1e dB.\n', R(i16,4), R(i44,4));
fprintf('Con f0 fijo, al subir fs el angulo de los polos w0 = 2 pi f0/fs se achica: a1 -> -2 y a2 -> 1,\n');
fprintf('y la respuesta en graves depende de diferencias pequenas (1 + a1 + a2) que el redondeo altera.\n');
assert(R(i44,3) < R(i16,3), 'Los polos deberian acercarse a z = 1 al subir fs');
assert(R(i44,4) < 0.01, 'En 44.1 kHz la desviacion por redondeo deberia ser despreciable (< 0.01 dB)');

fig = figure('Name', 'P8c', 'Position', [40 40 1100 460]);
subplot(1, 2, 1);
loglog(R(:,1)/1000, R(:,3), 'bo-', 'LineWidth', 1.3, 'MarkerFaceColor', 'b'); grid on;
xlabel('f_s [kHz]'); ylabel('1 - r (distancia de los polos a |z| = 1)');
title(sprintf('Low-shelf %g Hz: los polos se acercan a z = 1 al subir f_s', f0));
subplot(1, 2, 2);
loglog(R(:,1)/1000, R(:,4), 'ro-', R(:,1)/1000, R(:,5), 'ks--', 'LineWidth', 1.3); grid on;
xlabel('f_s [kHz]'); ylabel('Desviacion de |H| [dB]');
title('Efecto de redondear los coeficientes a single');
legend('Maximo en 20 Hz .. f_s/2', 'En continua', 'Location', 'northwest');
saveas(fig, fullfile(rutaDatos, 'p8c_lowshelf_precision.png'));
save(fullfile(rutaDatos, 'p8c_lowshelf.mat'), 'R', 'fsLista', 'f0', 'Q', 'G');
fprintf('\nGuardado: datos/p8c_lowshelf_precision.png, p8c_lowshelf.mat\n');

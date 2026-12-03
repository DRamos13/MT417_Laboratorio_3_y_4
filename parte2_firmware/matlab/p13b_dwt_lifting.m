%% MT417 - LABORATORIO 3-4 - PROBLEMA 13(b): DWT por lifting (Haar y db2), J = 5, tramas de 1024
% Compatible con MATLAB R2021a o superior. Sin toolboxes (no usa la Wavelet Toolbox).
% - V1: condiciones de reconstruccion perfecta del banco ortogonal de dos canales (h, g de mt417_filtros_wavelet).
% - V2: lifting == convolucion (mismos coeficientes) y reconstruccion perfecta en todas las tramas de musica_densa.
% - V3: Parseval (la DWT es ortonormal) y momentos nulos: db2 anula una rampa (2 momentos), Haar no (1 momento).
% - Costo por trama: operaciones del lifting frente a la convolucion. Los ciclos en el ESP32 se miden con el firmware.
% - Figuras: funcion de escala y wavelet (algoritmo de cascada) y respuesta en frecuencia de h y g.
% El mismo algoritmo en C (float) esta en componentes/mt417_wavelet/dwt.c, probado contra estos valores.
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
N = 1024; J = 5; tipos = {'haar', 'db2'};

%% V1: condiciones del banco de dos canales
fprintf('PROBLEMA 13(b): DWT por lifting, J = %d, tramas de %d muestras, extension periodica\n\n', J, N);
for t = 1:2
    [h, g] = mt417_filtros_wavelet(tipos{t}); L = numel(h);
    orto = 0; for k = 1:L/2-1, orto = max(orto, abs(sum(h(1:end-2*k) .* h(1+2*k:end)))); end
    fprintf('  %-4s  h = %s\n', tipos{t}, mat2str(h, 6));
    fprintf('        sum h = %.12f (sqrt2), sum h^2 = %.12f, max |sum h(m)h(m+2k)| = %.1e, sum g = %.1e, g.h = %.1e\n', ...
            sum(h), sum(h.^2), orto, sum(g), abs(sum(g .* h)));
    assert(abs(sum(h) - sqrt(2)) < 1e-12 && abs(sum(h.^2) - 1) < 1e-12 && orto < 1e-12 && abs(sum(g)) < 1e-12, 'V1 %s', tipos{t});
end
fprintf('V1  sum h = sqrt2, ||h|| = 1, h ortogonal a sus desplazamientos pares y g espejo en cuadratura: OK\n\n');

%% V2 y V3 con musica real
[x, fs] = audioread(fullfile(rutaDatos, 'musica_densa.wav')); x = x(:, 1);
nt = floor(numel(x) / N);
R = struct();
for t = 1:2
    eL = 0; eC = 0; eP = 0;
    for q = 1:nt
        xt = x((q-1)*N + (1:N));
        c = mt417_dwt(xt, J, tipos{t}); c2 = mt417_dwt(xt, J, tipos{t}, 'conv');
        y = mt417_idwt(c, J, tipos{t});
        eL = max(eL, max(abs(c - c2))); eC = max(eC, max(abs(y - xt)));
        eP = max(eP, abs(sum(c.^2) - sum(xt.^2)) / max(sum(xt.^2), eps));
    end
    rampa = mt417_dwt((0:N-1).', 1, tipos{t}); dR = rampa(N/2+1:end);
    R.(tipos{t}) = struct('lift_vs_conv', eL, 'error_pr', eC, 'parseval', eP, 'detalle_rampa', [min(abs(dR)) max(abs(dR))], ...
                          'n_no_nulos', sum(abs(dR) > 1e-9));
    fprintf('  %-4s  %d tramas: |lifting - conv| = %.1e, error de reconstruccion = %.1e, |Parseval| relativo = %.1e\n', tipos{t}, nt, eL, eC, eP);
    fprintf('        rampa 0..%d, un nivel: %d de %d detalles distintos de 0 (|d| entre %.3g y %.3g)\n', N-1, R.(tipos{t}).n_no_nulos, N/2, R.(tipos{t}).detalle_rampa);
    assert(eL < 1e-12 && eC < 1e-12 && eP < 1e-12, 'V2/V3 %s', tipos{t});
end
assert(R.db2.n_no_nulos == 1 && R.haar.n_no_nulos == N/2, 'V3: momentos nulos');
fprintf('V2  lifting == convolucion y reconstruccion perfecta en todas las tramas: OK\n');
fprintf('V3  Parseval OK; db2 anula la rampa salvo 1 coeficiente (el borde periodico); Haar no la anula\n\n');

%% Costo por trama (operaciones de punto flotante, directa)
porPar = struct('haar', [5 6], 'db2', [9 14]);       % [lifting, convolucion] por par de muestras y nivel
mues = sum(N ./ 2.^(0:J-1)) / 2;                     % pares procesados en los J niveles
fprintf('  Operaciones por trama de %d (J = %d, %d pares): \n', N, J, mues);
fprintf('  %-5s %10s %13s %8s   (por par: lifting / convolucion)\n', '', 'lifting', 'convolucion', 'razon');
for t = 1:2
    p = porPar.(tipos{t});
    fprintf('  %-5s %10d %13d %8.2f   (%d / %d)\n', tipos{t}, p(1)*mues, p(2)*mues, p(2)/p(1), p(1), p(2));
end
fprintf('  A 44.1 kHz llegan 43.1 tramas/s: db2 por lifting = %.2f Mflop/s ida y vuelta (el ESP32 hace ~240 M instr/s).\n\n', 2*9*mues*fs/N/1e6);

%% Figuras: funcion de escala y wavelet (cascada) y respuesta en frecuencia
fig1 = figure('Name', 'P13b wavelets', 'Position', [60 60 1150 650]);
Jc = 7; Nc = 2^12;
for t = 1:2
    for tipoF = 1:2
        c = zeros(Nc, 1); base = Nc / 2^Jc;
        if tipoF == 1, c(base/2 + 1) = 1; else, c(base + base/2 + 1) = 1; end   % un coeficiente de a_J o de d_J
        y = mt417_idwt(c, Jc, tipos{t}) * sqrt(2^Jc);
        k = find(abs(y) > 1e-9); k = max(1, k(1) - 20) : min(Nc, k(end) + 20);
        subplot(2, 3, (t-1)*3 + tipoF); plot((k - k(1)) / 2^Jc, y(k), 'LineWidth', 1.3); grid on;
        nm = {'funcion de escala \phi', 'wavelet \psi'};
        title(sprintf('%s: %s', tipos{t}, nm{tipoF})); xlabel('t (en muestras del nivel J)'); ylabel('Amplitud');
    end
    [h, g] = mt417_filtros_wavelet(tipos{t});
    w = linspace(0, pi, 512); H = abs(exp(-1i * w(:) * (0:numel(h)-1)) * h(:)); G = abs(exp(-1i * w(:) * (0:numel(g)-1)) * g(:));
    subplot(2, 3, t*3); plot(w/pi, H, 'b', w/pi, G, 'r', w/pi, sqrt(H.^2 + G.^2), 'k--', 'LineWidth', 1.2); grid on;
    xlabel('\omega / \pi'); ylabel('|H|, |G|'); ylim([0 1.6]); legend('|H| paso-bajo', '|G| paso-alto', '(|H|^2+|G|^2)^{1/2}', 'Location', 'east');
    title(sprintf('%s: banco de media banda (QMF)', tipos{t}));
end
saveas(fig1, fullfile(rutaDatos, 'p13b_wavelets.png'));
save(fullfile(rutaDatos, 'p13b_resultados.mat'), 'R', 'porPar', 'N', 'J');
fprintf('Guardado: datos/p13b_wavelets.png, p13b_resultados.mat\n');

%% Para sustentar
% - Lifting = factorizar la matriz polifasica del banco en pasos triangulares (predecir y actualizar). Cada paso se
%   invierte cambiando el signo, sin dividir: por eso la reconstruccion es perfecta aun en precision finita, y se
%   puede hacer en el lugar (sin memoria extra). db2 cuesta 9 flops por par contra 14 de la convolucion (x1.56).
% - Predecir (d = o - prediccion con e) deja en d lo que NO se explica con la parte suave; actualizar (s = e + ...)
%   corrige la media para que a sea una version suavizada. db2 predice rectas: una rampa da detalle 0.
% - La extension periodica une el final de la trama con su inicio: en una rampa aparece UN detalle grande en el borde.
%   Eso es lo que hay que tratar en 13(d) (solapamiento o extension simetrica).
% - h y g son de media banda y complementarios en potencia (|H|^2 + |G|^2 = 2): el banco divide la banda en dos mitades
%   iguales en cada nivel. Con filtros de 2 y 4 coeficientes la separacion es pobre (mucho solapamiento entre bandas),
%   a diferencia del banco polifasico de 512 coeficientes del MP3.

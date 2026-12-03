%% MT417 - LABORATORIO 3-4 - PROBLEMA 13(a): particion del plano tiempo-frecuencia
% Compatible con MATLAB R2021a o superior. Sin toolboxes.
% Dibuja, sobre la misma ventana de 1152 muestras a 44.1 kHz (una trama MP3 = 2 granulos), las "celdas" de
% Heisenberg de cada transformada: cada coeficiente ocupa un rectangulo de ancho Dt y alto Df con Dt*Df constante.
%   (1) Banco polifasico del P1: 32 subbandas uniformes de fs/64, una muestra por subbanda cada 32 muestras.
%   (2) MDCT hibrida del P3, bloque largo: 576 lineas de fs/1152 por granulo de 576 muestras.
%   (3) MDCT hibrida, bloque corto: 192 lineas de fs/384 en 3 ventanas de 192 muestras por granulo.
%   (4) DWT de J = 5 niveles: d_j tiene N/2^j coeficientes de ancho 2^j muestras y alto fs/2^(j+1) (octavas).
% Las areas son iguales (Dt*Df = 1/2 en muestras * ciclos/muestra): cambia la FORMA de las celdas, no su area.
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
fs = 44100; T = 1152; J = 5;
casos = {'Banco polifasico (P1): 32 bandas uniformes', 'MDCT, bloque largo (P3): 576 lineas', ...
         'MDCT, bloque corto (P3): 3 x 192 lineas', sprintf('DWT, J = %d (P13): octavas', J)};
fig = figure('Name', 'P13a plano TF', 'Position', [40 40 1250 700]);
celdas = zeros(1, 4); areas = zeros(1, 4);
for p = 1:4
    R = [];                                                   % filas [t0 dt f0 df] en muestras y Hz
    switch p
        case 1, dt = 32;  nf = 32;  for t0 = 0:dt:T-1, for k = 0:nf-1, R(end+1, :) = [t0 dt k*fs/(2*nf) fs/(2*nf)]; end, end %#ok<AGROW>
        case 2, dt = 576; nf = 576; for t0 = 0:dt:T-1, for k = 0:nf-1, R(end+1, :) = [t0 dt k*fs/(2*nf) fs/(2*nf)]; end, end %#ok<AGROW>
        case 3, dt = 192; nf = 192; for t0 = 0:dt:T-1, for k = 0:nf-1, R(end+1, :) = [t0 dt k*fs/(2*nf) fs/(2*nf)]; end, end %#ok<AGROW>
        case 4
            for j = 1:J
                dt = 2^j; for t0 = 0:dt:T-1, R(end+1, :) = [t0 dt fs/2^(j+1) fs/2^(j+1)]; end %#ok<AGROW>
            end
            dt = 2^J; for t0 = 0:dt:T-1, R(end+1, :) = [t0 dt 0 fs/2^(J+1)]; end %#ok<AGROW>
    end
    celdas(p) = size(R, 1); areas(p) = mean(R(:, 2) .* R(:, 4) / fs);
    subplot(2, 2, p);
    V = [R(:,1) R(:,3); R(:,1)+R(:,2) R(:,3); R(:,1)+R(:,2) R(:,3)+R(:,4); R(:,1) R(:,3)+R(:,4)];
    n = size(R, 1); F = [(1:n).' (n+1:2*n).' (2*n+1:3*n).' (3*n+1:4*n).'];
    patch('Faces', F, 'Vertices', [V(:,1) / fs * 1000, V(:,2) / 1000], 'FaceColor', [0.85 0.9 1], 'EdgeColor', [0.2 0.3 0.6], 'LineWidth', 0.3);
    xlim([0 T / fs * 1000]); ylim([0 fs/8/1000]); box on;            % zoom 0 - fs/8 (5.5 kHz): con todo el eje las 576 lineas no se distinguen
    if p >= 3, xlabel('Tiempo [ms]'); end
    if mod(p, 2) == 1, ylabel('Frecuencia [kHz]'); end
    title(sprintf('%s (%d celdas; zoom 0-5.5 kHz)', casos{p}, celdas(p)));
end
saveas(fig, fullfile(rutaDatos, 'p13a_plano_tf.png'));
fprintf('PROBLEMA 13(a): particion tiempo-frecuencia en %d muestras a %g Hz\n', T, fs);
for p = 1:4, fprintf('  %-48s %5d celdas, area media Dt*Df = %.3f (muestras x ciclos/muestra)\n', casos{p}, celdas(p), areas(p)); end
assert(all(celdas == T) && all(abs(areas - 0.5) < 1e-12), 'Toda particion critica debe tener T celdas de area 1/2');
fprintf('  Todas tienen %d celdas (muestreo critico: tantos coeficientes como muestras) y la misma area.\n', T);
fprintf('Guardado: datos/p13a_plano_tf.png\n');

%% Para sustentar
% - Analisis multirresolucion (Mallat [37]): V_j es el espacio de las aproximaciones a escala 2^j, W_j su complemento
%   (los detalles); V_(j-1) = V_j (+) W_j. h genera la funcion de escala (phi = sqrt2 sum h phi(2t - n)) y g la
%   wavelet (psi = sqrt2 sum g phi(2t - n)). Banco de dos canales con reconstruccion perfecta: sin alias
%   (G0(z)H0(-z) + G1(z)H1(-z) = 0) y sin distorsion (G0 H0 + G1 H1 = 2 z^-l); en el ortogonal, g es el espejo de h.
% - Las tres transformadas son bancos de filtros criticamente muestreados: tantos coeficientes como muestras y la
%   misma area por celda (principio de incertidumbre). Lo que cambia es la forma:
%     * polifasico y MDCT: celdas iguales en todo el eje (resolucion uniforme); la MDCT larga ve finisimo en
%       frecuencia y grueso en tiempo (pre-eco), la corta al reves; el MP3 conmuta entre ambas segun la PE.
%     * DWT: celdas angostas en frecuencia en graves y cortas en tiempo en agudos. Se adapta sola a los
%       transitorios (que son de alta frecuencia) sin decidir ventanas: por eso sirve para eliminar ruido
%       conservando los ataques (13(d)).

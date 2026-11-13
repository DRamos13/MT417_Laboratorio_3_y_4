%% MT417 - LABORATORIO 3-4 - PROBLEMA 6(c): espectrogramas a 64 kbit/s y artefactos
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes. Requiere p6a_tasas.m.
%
% Por que se hace: a 64 kbit/s faltan bits y los artefactos se ven. Cada uno sale de un bloque del algoritmo:
%   limitacion de ancho de banda  -> lazo interno (P4): con global_gain alto las lineas altas, de poca energia,
%                                    cuantifican a 0 y quedan en la region rzero (no se transmiten)
%   huecos espectrales (birdies)  -> cuantificador no uniforme (P4): componentes debajo de ~0.5 paso se vuelven 0
%                                    en unos granulos y no en otros: aparecen y desaparecen ("pajaritos")
%   pre-eco                       -> MDCT con ventana larga (P3): el ruido se reparte en 26 ms, tambien ANTES
%                                    del golpe; la conmutacion a ventanas cortas (P2, P3) lo reduce (ver 3(f))
% Pruebas:
%   V1  Ancho de banda: frecuencia desde la cual la codificada queda 20 dB por debajo de la original (mt417_ancho_banda)
%   V2  Huecos: % de celdas tiempo-frecuencia (bajo el corte, con senal a menos de 50 dB del maximo de la trama)
%       donde la codificada cae mas de 20 dB respecto de la original
%   V3  Pre-eco en el ataque mas fuerte de transitorios: energia del error 10 ms antes frente a 10 ms despues
clc; clear; close all;

%% 1. Rutas (sube hasta la carpeta que contiene datos/)
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P6_calidad');
assert(exist(fullfile(rutaRes, 'p6a_resultados.mat'), 'file') == 2, 'Ejecutar antes p6a_tasas.m');
A = load(fullfile(rutaRes, 'p6a_resultados.mat'));
fs = 44100;  r64 = find(A.tasas == 64);
fprintf('===== MT417 - PROBLEMA 6(c): ESPECTROGRAMAS A 64 kbit/s =====\n\n');
res = struct([]);
for s = find(~strcmp(A.senales, 'tono_1k'))
    x = A.X{s};  y = A.Y{s, r64};  e = y - x;
    [Sx, f, t] = mt417_espectrograma(x, fs);
    Sy = mt417_espectrograma(y, fs);  Se = mt417_espectrograma(e, fs);
    % V1 ancho de banda (espectro medio)
    fc = mt417_ancho_banda(x, y, fs);
    % V2 huecos
    act = Sx > repmat(max(Sx, [], 1) - 50, size(Sx, 1), 1) & repmat(f < fc, 1, size(Sx, 2));
    hue = act & (Sy < Sx - 20);
    pHue = 100*nnz(hue)/max(nnz(act), 1);
    res(end+1).senal = A.senales{s}; res(end).fc = fc; res(end).pHue = pHue; %#ok<SAGROW>
    fprintf('V1  %-13s ancho de banda a 64 kbit/s: %.2f kHz (original hasta %.1f kHz)\n', A.senales{s}, fc/1000, fs/2000);
    fprintf('V2  %-13s huecos espectrales: %.2f %% de las celdas activas\n', A.senales{s}, pHue);
    % figura
    fig = figure('Name', ['P6c ' A.senales{s}], 'Position', [60 60 1000 820]);
    lim = max(Sx(:));  datos = {Sx, Sy, Se};
    titulos = {'Original', 'Codificada a 64 kbit/s', 'Error (codificada - original)'};
    for q = 1:3
        subplot(3, 1, q);
        imagesc(t, f/1000, datos{q}, [lim - 90, lim]); axis xy; colorbar;
        xlabel('Tiempo [s]'); ylabel('Frecuencia [kHz]');
        title(sprintf('%s: %s', strrep(A.senales{s}, '_', ' '), titulos{q}));
        if q == 2, hold on; plot([t(1) t(end)], [fc fc]/1000, 'w--'); legend({sprintf('corte %.1f kHz', fc/1000)}, 'Location', 'northeast'); end
    end
    saveas(fig, fullfile(rutaRes, sprintf('p6c_espectrograma_%s.png', A.senales{s})));
end

%% V3 Pre-eco en el ataque mas fuerte de transitorios
s = find(strcmp(A.senales, 'transitorios'));
x = A.X{s};  y = A.Y{s, r64};  e = y - x;
golpes = mt417_detectar_ataques(x, fs);  golpes = golpes(golpes > 2000 & golpes < numel(x) - 2000);
n10 = round(0.010*fs);
ene = arrayfun(@(g) sum(x(g:g+n10-1).^2), golpes);  [~, iq] = max(ene);  g0 = golpes(iq);
Eant = sum(e(g0-n10:g0-1).^2);  Edes = sum(e(g0:g0+n10-1).^2);  Xant = sum(x(g0-n10:g0-1).^2);
fprintf('V3  Ataque mas fuerte en t = %.3f s: error 10 ms antes %.1f dB, despues %.1f dB; senal antes %.1f dB\n', ...
    g0/fs, 10*log10(Eant), 10*log10(Edes), 10*log10(Xant));
fprintf('    (pre-eco: el error antes del golpe supera a la senal que habia ahi en %.1f dB)\n', 10*log10(Eant/Xant));
ii = (g0 - round(0.04*fs) : g0 + round(0.02*fs)).';  tms = (ii - g0)/fs*1000;
fig = figure('Name', 'P6c pre-eco', 'Position', [60 60 1000 420]);
plot(tms, x(ii), 'k'); hold on; plot(tms, e(ii), 'r'); grid on;
yl = ylim; plot([-26 -26], yl, 'b:'); plot([0 0], yl, 'm--');
xlabel('Tiempo respecto del ataque [ms]'); ylabel('Amplitud');
title(sprintf('Pre-eco a 64 kbit/s (t = %.3f s): el error empieza antes del golpe', g0/fs));
legend({'original', 'error', 'una ventana larga antes (26 ms)', 'ataque'}, 'Location', 'southoutside');
saveas(fig, fullfile(rutaRes, 'p6c_preeco.png'));
save(fullfile(rutaRes, 'p6c_resultados.mat'), 'res', 'g0', 'Eant', 'Edes', 'Xant');
fprintf('\nGuardado en datos/resultados/P6_calidad/: p6c_espectrograma_*.png, p6c_preeco.png, p6c_resultados.mat\nP6(c) COMPLETADO\n');

%% Para sustentar
% - Corte de banda: a 64 kbit/s el lazo interno sube global_gain hasta que los bits caben; las bandas altas, con
%   poca energia, cuantifican a 0 y quedan en rzero. Se ve como un borde horizontal en el espectrograma.
% - Huecos: componentes debiles, cerca de medio paso de cuantificacion, aparecen en un granulo y desaparecen en el
%   siguiente; en el espectrograma son "agujeros" que cambian con el tiempo y suenan como gorjeos.
% - Pre-eco: en el espectrograma del error aparece una franja vertical ANTES de cada golpe, del ancho de una
%   ventana MDCT; la conmutacion a bloques cortos la acorta (3(f)).

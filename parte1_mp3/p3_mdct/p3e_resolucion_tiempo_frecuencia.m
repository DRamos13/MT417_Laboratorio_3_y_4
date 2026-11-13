%% MT417 - Problema 3(e): resolucion en frecuencia y en tiempo de los bloques largo y corto
% Autor: Daniel Ramos
% Valores teoricos (fs = 44.1 kHz) y medicion con la funcion base de un coeficiente a traves
% del decodificador (IMDCT + sintesis polifasica). Se comparan con las particiones del
% Problema 2.
clc; clear; close all;

rutaScript = fileparts(mfilename('fullpath'));
if isempty(rutaScript), rutaScript = pwd; end
raiz = rutaScript;                      % sube hasta la carpeta que contiene datos/
while ~exist(fullfile(raiz,'datos'),'dir') && ~strcmp(raiz, fileparts(raiz))
    raiz = fileparts(raiz);
end
addpath(genpath(fullfile(raiz,'parte1_mp3','funciones')));   % incluye las subcarpetas por problema
rutaDatos = fullfile(raiz,'datos');
rutaRef   = fullfile(rutaDatos,'referencias');
rutaRes   = fullfile(rutaDatos,'resultados','P3_mdct');
if ~exist(rutaRes,'dir'), mkdir(rutaRes); end
fs = 44100;
P = mt417_cargar_psy_data(rutaRef);

%% 1. Valores teoricos
df_L = (fs/2)/576;   dt_L_ventana = 1152/fs*1000;  dt_L_salto = 576/fs*1000;
df_C = (fs/2)/192;   dt_C_ventana = 384/fs*1000;   dt_C_salto = 192/fs*1000;
fprintf('===== MT417 - PROBLEMA 3(e): RESOLUCION TIEMPO-FRECUENCIA =====\n');
fprintf('%-18s %14s %14s\n', '', 'bloque largo', 'bloque corto');
fprintf('%-18s %14d %14d\n', 'lineas por ventana', 576, 192);
fprintf('%-18s %11.2f Hz %11.2f Hz\n', 'separacion lineas', df_L, df_C);
fprintf('%-18s %11.2f ms %11.2f ms\n', 'ventana MDCT', dt_L_ventana, dt_C_ventana);
fprintf('%-18s %11.2f ms %11.2f ms\n', 'salto entre bloques', dt_L_salto, dt_C_salto);
fprintf('%-18s %14.2f %14.2f\n', 'df x salto (adim.)', df_L*dt_L_salto/1000, df_C*dt_C_salto/1000);
fprintf('(largo: 36 muestras de subbanda x 32 = 1152; corto: 12 x 32 = 384; salto largo 576, corto 192)\n');
fprintf('Cada subbanda de 689.06 Hz da 18 lineas (largo) o 6 lineas x 3 ventanas (corto).\n');

%% 2. Comparacion con las particiones del Problema 2
ancho = (P.largo.fin - P.largo.ini + 1) * fs/1024;          % Hz
fc    = ((P.largo.ini + P.largo.fin)/2 - 1) * fs/1024;
nB = numel(ancho);
menorL = nnz(ancho < df_L);  menorC = nnz(ancho < df_C);
fprintf('\nParticiones del Problema 2 (%d): ancho de %.1f a %.1f Hz\n', nB, min(ancho), max(ancho));
fprintf('   mas estrechas que una linea larga (%.1f Hz): %d;  que una linea corta (%.1f Hz): %d\n', ...
    df_L, menorL, df_C, menorC);
fprintf('   particion   f centro (Hz)   ancho (Hz)   lineas largas   lineas cortas\n');
for b = [1 8 16 24 32 40 48 56 63]
    fprintf('   %5d  %12.0f  %12.1f  %13.1f  %13.1f\n', b, fc(b), ancho(b), ancho(b)/df_L, ancho(b)/df_C);
end

%% 3. Medicion: funcion base de un coeficiente
V = load(fullfile(rutaRes,'..','P1_banco_polifasico','mpeg_C512_validacion.mat'), 'D');
D = V.D(:);
nG = 10;
res = zeros(2,4);                 % [t05 t95 ancho90 fpico] por caso
base = cell(1,2);
for caso = 1:2
    if caso == 1
        tipos = zeros(1,nG);  tcoef = 4;  sb = 3;  idx = 5 + 1;            % linea 5 de la subbanda 3
    else
        tipos = zeros(1,nG);  tipos(4) = 1;  tipos(5) = 2;  tipos(6) = 3;   % 0 1 2 3 0
        tcoef = 5;  sb = 3;  m = 1;  l = 1;  idx = 3*m + l + 1;             % linea corta 1, ventana 1
    end
    y = zeros(nG*576, 1);  estS = [];  stI = [];
    for g = 1:nG
        xr = zeros(18,32);
        if g == tcoef, xr(idx, sb+1) = 1; end
        xr = mt417_antialias(xr, tipos(g), true);
        [Sr, stI] = mt417_imdct_hibrida(xr, tipos(g), stI);
        [y((g-1)*576+(1:576)), estS] = mt417_polyphase_synthesis(Sr, D, estS);
    end
    e = y.^2;  c = cumsum(e)/sum(e);
    t05 = find(c >= 0.05, 1);  t95 = find(c >= 0.95, 1);
    L = 2^15;  Y = abs(fft(y, L)).^2;  Y = Y(1:L/2);
    [~, ip] = max(Y);  cf = cumsum(Y)/sum(Y);
    % ancho que contiene el 90 % de la energia alrededor del pico (crece simetricamente)
    k = 0;  while sum(Y(max(1,ip-k):min(L/2,ip+k)))/sum(Y) < 0.90, k = k + 1; end
    ancho90 = (2*k+1) * fs/L;
    res(caso,:) = [t05 t95 ancho90 (ip-1)*fs/L];
    base{caso} = y;
end
dur = (res(:,2) - res(:,1)) / fs * 1000;
fprintf('\nFuncion base de un coeficiente (medida a traves de IMDCT + sintesis polifasica):\n');
fprintf('%-14s %18s %20s %14s\n', '', 'duracion 90 % (ms)', 'ancho 90 % (Hz)', 'f pico (Hz)');
nm = {'bloque largo','bloque corto'};
for caso = 1:2
    fprintf('%-14s %18.2f %20.1f %14.0f\n', nm{caso}, dur(caso), res(caso,3), res(caso,4));
end
fprintf('Relacion corto/largo: duracion %.2f, ancho de banda %.2f (teoria: %.2f y %.2f)\n', ...
    dur(2)/dur(1), res(2,3)/res(1,3), dt_C_ventana/dt_L_ventana, df_C/df_L);
assert(dur(2) < dur(1) && res(2,3) > res(1,3), 'El bloque corto debe ser mas breve y menos selectivo.');

%% 4. Figuras
fig1 = figure('Name','P3(e) - resolucion','Position',[60 60 1050 750]);
subplot(2,2,[1 2]);
loglog(fc(2:end), ancho(2:end), 'ko-', 'MarkerSize', 3); hold on;
loglog([40 20000], [df_L df_L], 'b--', 'LineWidth', 1.2);
loglog([40 20000], [df_C df_C], 'r--', 'LineWidth', 1.2);
grid on; xlim([40 20000]);
xlabel('Frecuencia central de la particion (Hz)'); ylabel('Ancho (Hz)');
title('Particiones del Problema 2 frente a la separacion de lineas MDCT');
legend({'Particiones (FFT 1024)', sprintf('Linea larga: %.1f Hz', df_L), ...
        sprintf('Linea corta: %.1f Hz', df_C)}, 'Location','northwest');
subplot(2,2,3);
for caso = 1:2
    y = base{caso};  ii = (res(caso,1) - 600) : (res(caso,2) + 600);
    plot(ii/fs*1000, y(ii)/max(abs(y)) + 2.2*(caso==1), 'LineWidth', 1.0); hold on;
end
grid on; xlabel('Tiempo (ms)'); ylabel('Amplitud normalizada (desplazada)');
title('Funcion base: bloque largo (arriba) y corto (abajo)'); legend(nm, 'Location','northeast');
subplot(2,2,4);
for caso = 1:2
    L = 2^15;  Y = abs(fft(base{caso}, L)); Y = Y(1:L/2);
    f = (0:L/2-1)*fs/L;
    plot(f, 20*log10(Y/max(Y) + 1e-6), 'LineWidth', 1.0); hold on;
end
grid on; xlim([1500 3000]); ylim([-80 3]);
xlabel('Frecuencia (Hz)'); ylabel('Magnitud (dB)');
title('Respuesta de la funcion base'); legend(nm, 'Location','northeast');
saveas(fig1, fullfile(rutaRes,'p3e_resolucion.png'));
save(fullfile(rutaRes,'p3e_resultados.mat'), 'df_L','df_C','dt_L_ventana','dt_C_ventana', ...
     'dt_L_salto','dt_C_salto','ancho','fc','res','dur');
fprintf('\nP3(e) COMPLETADO\n');

%% MT417 - LABORATORIO 3-4 - PROBLEMA 3(f): pre-eco con cuantificacion real a 64 kbit/s
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes.
%
% Enunciado: codificar el fragmento de transitorios (castanuelas) a 64 kbit/s (A) forzando solo bloques
% largos y (B) con conmutacion adaptativa de ventanas, y medir la energia del error en los 10 ms previos
% a cada ataque.
%
% Por que se hace: el ruido de cuantificacion de un bloque se reparte en TODA su ventana (1152 muestras
% = 26 ms en bloque largo; 384 = 8.7 ms en corto). Si un golpe cae al final de una ventana larga, el
% ruido aparece antes del golpe, donde la senal es silencio y el enmascaramiento previo solo cubre unos
% pocos ms: eso es el pre-eco. La conmutacion a bloques cortos encierra el ruido cerca del ataque.
%
% Cadena (todo lo de los Problemas 1 a 4, mt417_codificar_cadena + mt417_codificar_senal):
%   polifasico -> modelo psicoacustico (ratio largo y corto) -> tipo de bloque (PE) -> MDCT -> mariposas
%   -> xmin -> lazos interno y externo (P4) -> ec. (10) -> mariposas inversas -> IMDCT -> sintesis.
% Casos (todos a 64 kbit/s):
%   A  solo bloques largos                                  (sin reserva)
%   B  conmutacion adaptativa SIN adelanto (alineacion de p3f0) (sin reserva)
%   C  conmutacion adaptativa CON el modelo adelantado un granulo  (sin reserva)  <- la comparacion principal es A vs C
%   D  como C, con reserva de bits
% Sin reserva, max_bits = mean_bits ~ 752 bits por granulo: A, B y C tienen exactamente los mismos bits.
% Adelanto: el banco polifasico y la MDCT retrasan la senal, asi que el bloque MDCT del granulo g contiene
% las muestras que el modelo psicoacustico ve en el granulo g + 1. Sin adelanto (B) la ventana corta llega
% un granulo tarde: el ataque ya quedo dentro de un bloque largo o de inicio (es lo que hace dist10 al
% entregar el tipo del granulo anterior). A y C usan el adelanto.
%
% Pruebas:
%   V1  Sin cuantificar, la cadena reconstruye (SNR > 70 dB) en A y en B
%   V2  Bits: ningun granulo supera su presupuesto; tasa efectiva = 64 kbit/s
%   V3  Energia del error en los 10 ms previos a cada ataque: A, B, C, D; diferencias A - B, A - C, A - D
clc; clear; close all;

%% 1. Rutas (sube hasta la carpeta que contiene datos/)
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaAudio = fullfile(raiz, 'datos', 'audio');
rutaRef = fullfile(raiz, 'datos', 'referencias');
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P3_mdct');
if ~exist(rutaRes, 'dir'), mkdir(rutaRes); end
fs = 44100;  retardo = 481 + 576;  kbps = 64;  nPre = round(0.010*fs);

P = mt417_cargar_psy_data(rutaRef);
V = load(fullfile(raiz, 'datos', 'resultados', 'P1_banco_polifasico', 'mpeg_C512_validacion.mat'), 'C', 'D');
C = V.C(:);  D = V.D(:);
[H, B] = mt417_p4_tablas(rutaRef);
[x, fsx] = audioread(fullfile(rutaAudio, 'transitorios.wav'));
assert(fsx == fs && size(x, 2) == 1, 'transitorios.wav debe ser mono a 44.1 kHz');
G = ceil(numel(x)/576) + 2;  G = G + mod(G, 2);  % margen para vaciar el retardo; numero par de granulos
fprintf('===== MT417 - PROBLEMA 3(f): PRE-ECO CON CUANTIFICACION REAL (%d kbit/s) =====\n', kbps);
fprintf('Senal: transitorios.wav, %.2f s, %d granulos\n\n', numel(x)/fs, G);

%% 2. Analisis (P1 + P2 + P3): solo largos (A), adaptativo sin adelanto (B) y con adelanto (C)
ZA = mt417_codificar_cadena(x, P, C, struct('forzar_largos', true, 'G', G, 'adelanto', 1));
ZB = mt417_codificar_cadena(x, P, C, struct('G', G, 'adelanto', 0));
ZC = mt417_codificar_cadena(x, P, C, struct('G', G, 'adelanto', 1));
fprintf('Tipos de bloque (larga, inicio, corta, parada): B %s, C %s\n', mat2str(histc(ZB.tipo, 0:3)), mat2str(histc(ZC.tipo, 0:3)));
nTipo = histc(ZC.tipo, 0:3);

% V1. Sin cuantificar
xp = [x; zeros(G*576 - numel(x), 1)];
n = (2000 : numel(x) - 2000).';
snr0 = zeros(1, 3);  Zs = {ZA, ZB, ZC};
for m = 1:3
    y0 = mt417_reconstruir_granulos(Zs{m}.xr, Zs{m}.tipo, D);
    e0 = y0(retardo + n) - xp(n);
    snr0(m) = 10*log10(sum(xp(n).^2) / sum(e0.^2));
end
fprintf('V1  Sin cuantificar: SNR A %.1f dB, B %.1f dB, C %.1f dB\n', snr0);
assert(all(snr0 > 70), 'V1: la cadena no reconstruye: revisar antes de cuantificar');

%% 3. Cuantificacion y codificacion (P4) a 64 kbit/s
fprintf('\nCodificando (puede tardar unos minutos)...\n');
EA = mt417_codificar_senal(ZA, kbps, H, B, struct('reserva', false));
EB = mt417_codificar_senal(ZB, kbps, H, B, struct('reserva', false));
EC = mt417_codificar_senal(ZC, kbps, H, B, struct('reserva', false));
ED = mt417_codificar_senal(ZC, kbps, H, B, struct('reserva', true));
Es = {EA, EB, EC, ED};
y = cell(1, 4);  snr = zeros(1, 4);  bitsMed = zeros(1, 4);  tasaEf = zeros(1, 4);
for m = 1:4
    E = Es{m};
    XR = zeros(576, G);
    for g = 1:G
        XR(:, g) = mt417_dequantize(E.signo(:, g) .* E.ix(:, g), E.global_gain(g), E.scalefac_l(:, g), ...
            E.scalefac_s(:, :, g), E.preflag(g), 0, E.tipo(g), B, [0 0 0]);
    end
    yy = mt417_reconstruir_granulos(XR, E.tipo, D);
    y{m} = yy(retardo + (1:numel(x)) - 0);
    y{m} = y{m}(:);
    e = y{m}(n) - x(n);
    snr(m) = 10*log10(sum(x(n).^2) / sum(e.^2));
    bitsMed(m) = mean(E.part2_3_lazo);
    nT = ceil(G/2);
    tasaEf(m) = (sum(E.bitsPorTrama(1:nT))) / (nT*1152/fs) / 1000;
    if m < 4
        assert(all(E.part2_3_lazo <= E.max_bits), 'V2: un granulo supera su presupuesto');
    end
end
fprintf('V2  Bits por granulo (media): A %.0f, B %.0f, C %.0f, D %.0f (presupuesto sin reserva %.1f); tasa %.2f kbit/s\n', ...
    bitsMed, mean(EA.mean_bits), tasaEf(1));
fprintf('    SNR global: A %.1f dB, B %.1f dB, C %.1f dB, D %.1f dB\n', snr);

%% 4. Ataques y energia del error en los 10 ms previos
golpes = mt417_detectar_ataques(x, fs);
golpes = golpes(golpes > 4000 & golpes < numel(x) - 2000);
nA = numel(golpes);
EeA = zeros(nA,1); EeB = EeA; EeC = EeA; EeD = EeA; Ex = EeA;
for q = 1:nA
    w = golpes(q) - nPre : golpes(q) - 1;
    Ex(q)  = sum(x(w).^2);
    EeA(q) = sum((y{1}(w) - x(w)).^2);
    EeB(q) = sum((y{2}(w) - x(w)).^2);
    EeC(q) = sum((y{3}(w) - x(w)).^2);
    EeD(q) = sum((y{4}(w) - x(w)).^2);
end
dB = @(v) 10*log10(max(v, 1e-20));
difAB = dB(EeA) - dB(EeB);  difAC = dB(EeA) - dB(EeC);  difAD = dB(EeA) - dB(EeD);
fprintf('\nV3  Energia del error en los 10 ms previos a cada ataque (dB re 1, senal en +-1):\n');
fprintf('    %3s %8s %8s %9s %9s %8s %8s %8s\n', '#', 't (s)', 'senal', 'error A', 'error C', 'A-B', 'A-C', 'A-D');
for q = 1:nA
    fprintf('    %3d %8.3f %8.1f %9.1f %9.1f %8.1f %8.1f %8.1f\n', q, golpes(q)/fs, dB(Ex(q)), dB(EeA(q)), dB(EeC(q)), difAB(q), difAC(q), difAD(q));
end
fprintf('    (diferencias en dB; > 0 = menos pre-eco que con solo largos; se cuenta mejora si es > 0.5 dB)\n');
fprintf('    B (sin adelanto): mediana A - B = %5.1f dB, mejora en %2d de %d ataques\n', median(difAB), nnz(difAB > 0.5), nA);
fprintf('    C (con adelanto): mediana A - C = %5.1f dB, mejora en %2d de %d ataques  <- resultado principal\n', median(difAC), nnz(difAC > 0.5), nA);
fprintf('    D (C + reserva):  mediana A - D = %5.1f dB, mejora en %2d de %d ataques\n', median(difAD), nnz(difAD > 0.5), nA);
fprintf('    Error previo relativo a la energia de la senal en esa ventana (mediana): A %.1f dB, C %.1f dB\n', ...
    median(dB(EeA) - dB(Ex)), median(dB(EeC) - dB(Ex)));

%% 5. Figuras
[~, iq] = max(difAC);                               % ataque con mas pre-eco evitado
q0 = golpes(iq);  ii = (q0 - 1500 : q0 + 600).';  tms = (ii - q0)/fs*1000;
fig1 = figure('Name', 'P3f pre-eco', 'Position', [60 60 1000 720]);
subplot(3,1,1); plot(tms, x(ii), 'k'); grid on; hold on; yl = ylim; plot([-10 -10], yl, 'm--'); plot([0 0], yl, 'm--');
xlabel('Tiempo respecto del ataque [ms]'); ylabel('Amplitud'); title(sprintf('Senal original, ataque %d (t = %.3f s)', iq, q0/fs));
legend({'x[n]', 'ventana de 10 ms'}, 'Location', 'northwest');
subplot(3,1,2); plot(tms, y{1}(ii) - x(ii), 'r'); grid on; hold on; yl = ylim; plot([-10 -10], yl, 'm--'); plot([0 0], yl, 'm--');
xlabel('Tiempo respecto del ataque [ms]'); ylabel('Error'); title(sprintf('Error, A: solo bloques largos (%d kbit/s)', kbps));
legend({'e_A[n]', 'ventana de 10 ms'}, 'Location', 'northwest');
subplot(3,1,3); plot(tms, y{3}(ii) - x(ii), 'b'); grid on; hold on; yl = ylim; plot([-10 -10], yl, 'm--'); plot([0 0], yl, 'm--');
xlabel('Tiempo respecto del ataque [ms]'); ylabel('Error'); title(sprintf('Error, C: conmutacion adaptativa con adelanto (%d kbit/s)', kbps));
legend({'e_C[n]', 'ventana de 10 ms'}, 'Location', 'northwest');
saveas(fig1, fullfile(rutaRes, 'p3f_preeco_ataque.png'));

fig2 = figure('Name', 'P3f energia', 'Position', [60 60 1000 420]);
bar(1:nA, [dB(EeA) dB(EeB) dB(EeC)]); grid on; hold on; plot(1:nA, dB(Ex), 'k.-');
xlabel('Ataque'); ylabel('Energia en los 10 ms previos [dB]');
title(sprintf('Pre-eco a %d kbit/s: error en los 10 ms previos a cada ataque', kbps));
legend({'A solo largos', 'B adaptativa sin adelanto', 'C adaptativa con adelanto', 'senal'}, 'Location', 'southoutside');
saveas(fig2, fullfile(rutaRes, 'p3f_energia_preeco.png'));

save(fullfile(rutaRes, 'p3f_resultados.mat'), 'golpes', 'Ex', 'EeA', 'EeB', 'EeC', 'EeD', 'difAB', 'difAC', 'difAD', 'snr', 'snr0', ...
    'bitsMed', 'nTipo', 'kbps');
fprintf('\nGuardado en datos/resultados/P3_mdct/: p3f_resultados.mat, p3f_preeco_ataque.png, p3f_energia_preeco.png\n');
fprintf('P3(f) COMPLETADO\n');

%% Para sustentar
% - El ruido de cuantificacion vive en el dominio MDCT: al volver al tiempo se reparte en toda la ventana
%   del bloque. Bloque largo: 36 muestras de subbanda x 32 = 1152 muestras (26 ms); corto: 384 (8.7 ms).
% - Antes de un golpe la senal es casi silencio: el ruido que cae ahi no esta enmascarado (el
%   pre-enmascaramiento dura solo unos ms). Por eso A deja ruido audible antes de cada golpe.
% - C detecta el ataque con la PE (> 1800), pone una ventana de inicio y luego cortas: el ruido queda
%   confinado a ~4 ms antes del golpe. Con los MISMOS bits por granulo (sin reserva) baja el pre-eco.
% - B muestra por que importa la alineacion: si el modelo mira las mismas muestras nuevas que entran al
%   banco, la decision llega un granulo tarde (retardo del polifasico + la MDCT usa el granulo anterior)
%   y la ventana corta cae DESPUES del ataque.
% - El costo de los bloques cortos: peor resolucion en frecuencia (192 lineas por ventana) y mas
%   informacion lateral (3 x 12 factores de escala). La reserva (C) le da mas bits a esos granulos.
% - Detalle de medida: la salida se alinea con el retardo de 1057 muestras (481 del banco + 576 de la MDCT)
%   y el ataque se toma como el primer |x| que supera el 10 % de la envolvente maxima.

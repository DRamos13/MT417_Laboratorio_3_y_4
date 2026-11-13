%% MT417 - Problema 3(c): MDCT larga y corta, inversion de signo, validacion con dist10
% Autor: Daniel Ramos
% (1) La MDCT de bloque largo (36 -> 18) y corto (3 x 12 -> 3 x 6) se compara con la funcion
%     mdct() del software de referencia ISO (datos/referencias/mdct_ref_dist10.txt).
% (2) Inversion de signo de las muestras impares en las subbandas impares: se muestra con un
%     tono dentro de una subbanda impar que, sin la inversion, el pico aparece espejado.
% (3) Cadena completa analisis polifasico -> MDCT -> IMDCT -> sintesis con una secuencia de
%     tipos de bloque legal: reconstruccion perfecta salvo el retardo.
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
fprintf('===== MT417 - PROBLEMA 3(c): MDCT HIBRIDA =====\n');

%% 1. Comparacion con mdct() de dist10 (sin inversion de signo ni polifasico)
% mt417_mdct_hibrida invierte los signos de S; para comparar con mdct(in, out, tipo) se
% alimenta con S ya invertida (la inversion es una involucion), de modo que la MDCT recibe 'in'.
ref = mt417_leer_ref_mdct(fullfile(rutaRef,'mdct_ref_dist10.txt'));
sgn = ones(18,32);  sgn(2:2:18, 2:2:32) = -1;
errMDCT = zeros(12,1);
for r = 1:12
    in = ref.entrada(r,:).';
    tipo = ref.tipo(r);
    S = zeros(18,32);  st.prev = zeros(18,32);
    st.prev(:,3) = in(1:18) .* sgn(:,3);       % subbanda 2 (par): sgn = 1 de todos modos
    S(:,3)       = in(19:36) .* sgn(:,3);
    [xr, ~] = mt417_mdct_hibrida(S, tipo, st);
    errMDCT(r) = max(abs(xr(:,3) - ref.salida(r,:).'));
end
fprintf('MDCT vs mdct() de dist10, 12 vectores (3 por tipo): error max = %.1e\n', max(errMDCT));
assert(max(errMDCT) < 1e-12, 'La MDCT no coincide con dist10.');
fprintf('   por tipo (0 normal, 1 inicio, 2 corta, 3 parada): ');
for t = 0:3, fprintf('%.1e  ', max(errMDCT(ref.tipo == t))); end
fprintf('\n');

% Subbanda impar (columna 2): la funcion invierte S (muestras n impares); se alimenta con S ya
% invertida para que la MDCT reciba exactamente 'in' de dist10.
errImpar = zeros(12,1);
for r = 1:12
    in = ref.entrada(r,:).';
    S = zeros(18,32);  st.prev = zeros(18,32);
    st.prev(:,2) = in(1:18);
    S(:,2)       = in(19:36) .* sgn(:,2);
    [xr, ~] = mt417_mdct_hibrida(S, ref.tipo(r), st);
    errImpar(r) = max(abs(xr(:,2) - ref.salida(r,:).'));
end
fprintf('Subbanda impar (con la inversion de signo en la entrada): error max = %.1e\n', max(errImpar));
assert(max(errImpar) < 1e-12);

% Mariposas contra el bucle de aliasing reduction de dist10 (tabla B.9)
xrM = mt417_antialias(ref.maripEnt.', 0, false);
errMar = max(max(abs(xrM.' - ref.maripSal)));
fprintf('Mariposas (31 fronteras x 8) vs dist10: error max = %.1e\n', errMar);
assert(errMar < 1e-12);

%% 2. Verificacion directa (suma explicita) de la MDCT larga y corta
rng(417);
z = randn(36,1);
w0 = sin(pi/36*((0:35)'+0.5));
Xd = zeros(18,1);
for k = 0:17
    a = 0;
    for n = 0:35, a = a + w0(n+1)*z(n+1)*cos(pi/72*(2*n+1+18)*(2*k+1)); end
    Xd(k+1) = a * (2/18);
end
S = zeros(18,32);  st.prev = zeros(18,32);
st.prev(:,3) = z(1:18);  S(:,3) = z(19:36);
[xr, ~] = mt417_mdct_hibrida(S, 0, st);
errDirL = max(abs(xr(:,3) - Xd));
w2 = sin(pi/12*((0:11)'+0.5));
Xs = zeros(18,1);
for l = 0:2
    for m = 0:5
        a = 0;
        for n = 0:11, a = a + w2(n+1)*z(6*l+6+n+1)*cos(pi/24*(2*n+1+6)*(2*m+1)); end
        Xs(3*m+l+1) = a * (2/6);
    end
end
[xr, ~] = mt417_mdct_hibrida(S, 2, st);
errDirC = max(abs(xr(:,3) - Xs));
fprintf('Suma directa (sin matrices): larga %.1e, corta %.1e\n', errDirL, errDirC);
assert(errDirL < 1e-12 && errDirC < 1e-12);

%% 3. Origen de la inversion de signo: tono en una subbanda impar
V = load(fullfile(rutaRes,'..','P1_banco_polifasico','mpeg_C512_validacion.mat'), 'C');
C = V.C(:);
f0 = [800 300];                                 % subbanda 1 (impar) y subbanda 0 (par)
nG = 12;
pico = zeros(2,2);  fRef = f0 / (fs/1152);      % linea esperada (resolucion fs/1152)
lineas = zeros(576, 2, 2);                      % [linea, caso, con/sin inversion]
for c = 1:2
    t = (0:nG*576-1)';
    x = 0.5 * sin(2*pi*f0(c)*t/fs);
    estA = [];  S4 = zeros(18,32,nG);
    for g = 1:nG
        [S4(:,:,g), estA] = mt417_polyphase_analysis(x((g-1)*576+(1:576)), C, estA);
    end
    for inv = 1:2
        stH.prev = S4(:,:,nG-1) .* ((inv==1)*sgn + (inv==2)*ones(18,32));
        Sg = S4(:,:,nG);
        if inv == 1
            [xr, ~] = mt417_mdct_hibrida(Sg, 0, stH);          % con inversion (la aplica la funcion)
        else
            % sin inversion: se aplica el signo inverso a la entrada para anularlo
            [xr, ~] = mt417_mdct_hibrida(Sg .* sgn, 0, stH);
        end
        e = xr(:).^2;                                          % 576 lineas, orden 18*sb + k
        lineas(:,c,inv) = e;
        [~, iM] = max(e);  pico(c,inv) = iM - 1;
    end
end
fprintf('\nInversion de signo (linea esperada = f / (fs/1152)):\n');
fprintf('  tono %4d Hz (subbanda 1, impar): linea esperada %.1f | con inversion %d | sin inversion %d\n', ...
    f0(1), fRef(1), pico(1,1), pico(1,2));
fprintf('  tono %4d Hz (subbanda 0, par):   linea esperada %.1f | con inversion %d | sin inversion %d\n', ...
    f0(2), fRef(2), pico(2,1), pico(2,2));
assert(abs(pico(1,1) - fRef(1)) <= 1.5, 'Con inversion el pico no cae donde se espera (subbanda impar).');
assert(abs(pico(2,1) - fRef(2)) <= 1.5 && abs(pico(2,2) - fRef(2)) <= 1.5, 'Subbanda par: sin cambio.');
assert(abs(pico(1,2) - fRef(1)) > 3, 'Sin inversion el pico deberia espejarse.');
% espejo esperado dentro de la subbanda: linea 18 + (17 - k)
kEsp = floor(fRef(1)) - 18;
fprintf('  espejo esperado sin inversion: linea %d (= 18 + 17 - %d)\n', 18 + 17 - kEsp, kEsp);

%% 4. Cadena completa con una secuencia legal de tipos de bloque
D = load(fullfile(rutaRes,'..','P1_banco_polifasico','mpeg_C512_validacion.mat'), 'D');
D = D.D(:);
secuencia = [0 0 1 2 2 2 3 0 1 2 3 1 2 3 0 0 0 0 0 0 0 0 0 0];
nG = numel(secuencia) + 6;
tipos = [secuencia zeros(1, nG - numel(secuencia))];
rng(417);
x = 0.3*randn(nG*576, 1) + 0.2*sin(2*pi*1500*(0:nG*576-1)'/fs);
y = zeros(size(x));  estA = [];  estS = [];  stM = [];  stI = [];
for g = 1:nG
    [Sg, estA] = mt417_polyphase_analysis(x((g-1)*576+(1:576)), C, estA);
    [xr, stM] = mt417_mdct_hibrida(Sg, tipos(g), stM);
    xr = mt417_antialias(xr, tipos(g), false);
    xr2 = mt417_antialias(xr, tipos(g), true);
    [Sr, stI] = mt417_imdct_hibrida(xr2, tipos(g), stI);
    [y((g-1)*576+(1:576)), estS] = mt417_polyphase_synthesis(Sr, D, estS);
end
% retardo: 481 (polifasico) + 576 (solapamiento de la MDCT)
retardo = 481 + 576;
n0 = 2000;  n1 = (nG-4)*576;
e = y(retardo + (n0:n1)) - x(n0:n1);
snr = 10*log10(sum(x(n0:n1).^2) / sum(e.^2));
fprintf('\nCadena completa (secuencia %s ...): retardo %d muestras, SNR = %.1f dB\n', ...
    mat2str(secuencia(1:12)), retardo, snr);
assert(snr > 70, 'La cadena no reconstruye.');

%% 5. Figuras
fig1 = figure('Name','P3(c) - inversion de signo','Position',[60 60 1000 600]);
for c = 1:2
    subplot(2,1,c);
    stem(0:575, lineas(:,c,1), 'b', 'Marker','none'); hold on;
    stem(0:575, lineas(:,c,2), 'r', 'Marker','none');
    xlim([0 100]); grid on;
    xlabel('Linea MDCT (0..575)'); ylabel('Energia |xr|^2');
    tipoSb = {'subbanda 1, impar', 'subbanda 0, par'};
    title(sprintf('Tono de %d Hz (%s)', f0(c), tipoSb{c}));
    legend({'con inversion','sin inversion'}, 'Location','northeast');
end
saveas(fig1, fullfile(rutaRes,'p3c_inversion_signo.png'));
fig2 = figure('Name','P3(c) - cadena','Position',[80 80 1000 450]);
plot(x(n0:n1), 'b'); hold on; plot(y(retardo+(n0:n1)), 'r--');
grid on; xlabel('Muestra'); ylabel('Amplitud'); legend({'Entrada','Salida compensada'});
title(sprintf('Analisis, MDCT con conmutacion, IMDCT y sintesis: SNR = %.1f dB', snr));
saveas(fig2, fullfile(rutaRes,'p3c_cadena.png'));
save(fullfile(rutaRes,'p3c_resultados.mat'), 'errMDCT','pico','fRef','snr','retardo','secuencia');
fprintf('\nP3(c) COMPLETADO\n');

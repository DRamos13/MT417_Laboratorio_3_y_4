%% MT417 - LABORATORIO 3-4 - PROBLEMA 5(d): errores de bit en los datos principales
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes.
% Requiere musica_densa_128.mp3 y su _local.mat (p5a_formato_flujo.m).
%
% Por que se hace: en un canal real (radio, memoria danada) llegan bits cambiados. Se ve que pasa con el
% sonido y con el decodificador, y por que la reserva de bits hace que un error en una trama danne
% granulos de OTRA trama.
%
% Pruebas:
%   V1  BER 1e-5 y 1e-4 SOLO en los datos principales (cabecera y side info intactas): bits cambiados,
%       granulos silenciados (codigo de Huffman invalido), granulos alterados y SNR frente a la salida limpia
%   V2  Propagacion por la reserva: cada bit cambiado se ubica en la ranura de la trama t, pero pertenece a
%       un granulo de la trama t' >= t (main_data_begin); se cuentan los errores con t' ~= t
%   V3  Danno de UNA ranura completa: que granulos se alteran (los de esa trama y los de las siguientes
%       que guardaron datos en ella)
% Se escriben los .wav danados para escucharlos (datos/resultados/P5_flujo/).
clc; clear; close all;

%% 1. Rutas (sube hasta la carpeta que contiene datos/)
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaRef = fullfile(raiz, 'datos', 'referencias');
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P5_flujo');
rutaMp3 = fullfile(rutaRes, 'mp3');
nombre = 'musica_densa_128.mp3';
assert(exist(fullfile(rutaMp3, nombre), 'file') == 2, 'Ejecutar antes p5a_formato_flujo.m');
V = load(fullfile(raiz, 'datos', 'resultados', 'P1_banco_polifasico', 'mpeg_C512_validacion.mat'), 'D');
D = V.D(:);
[H, B] = mt417_p4_tablas(rutaRef);
f = fopen(fullfile(rutaMp3, nombre), 'r'); bytes = fread(f, Inf, 'uint8=>uint8'); fclose(f);
L = load(fullfile(rutaRes, strrep(nombre, '.mp3', '_local.mat')), 'E');  E = L.E;
retardo = 1057;
fprintf('===== MT417 - PROBLEMA 5(d): ERRORES DE BIT (%s) =====\n\n', nombre);

%% 2. Salida limpia y mapa de los datos principales
[y0, i0] = mt417_decodificar_mp3(bytes, H, B, D);
T = mt417_recorrer_tramas(bytes);  nT = numel(T);  G = 2*nT;
posDatos = [];  tramaDe = [];
for t = 1:nT
    b = (T(t).iniDatos : T(t).finDatos).';
    posDatos = [posDatos; b]; tramaDe = [tramaDe; t*ones(numel(b), 1)]; %#ok<AGROW>
end
% inicio de cada granulo en el flujo continuo de datos principales (bits): gr0, gr1 y drenaje por trama
iniG = zeros(1, G); acc = 0;
for t = 1:nT
    for gr = 0:1
        g = 2*(t-1) + gr + 1; iniG(g) = acc; acc = acc + E.part2_3_length(g);
    end
    acc = acc + E.resvDrain(t);
end
finG = iniG + E.part2_3_length(1:G);
fprintf('%d tramas, %d bytes de datos principales; main_data_begin medio %.0f bytes (max %d)\n\n', nT, numel(posDatos), ...
    mean(i0.main_data_begin), max(i0.main_data_begin));
errGran = @(y) arrayfun(@(g) max(abs(y((g-1)*576 + (1:576)) - y0((g-1)*576 + (1:576)))), 1:G);

%% V1 y V2. BER aleatoria
rng(417);
bers = [1e-5 1e-4];  res = zeros(numel(bers), 7);  eG = zeros(numel(bers), G);
for q = 1:numel(bers)
    nBits = 8*numel(posDatos);
    cambia = find(rand(nBits, 1) < bers(q));                          % bits del flujo de datos (base 1)
    bE = bytes;
    for c = cambia.'
        byte = posDatos(ceil(c/8));  bit = 7 - mod(c-1, 8);
        bE(byte) = bitxor(bE(byte), uint8(2^bit));
    end
    [yE, iE] = mt417_decodificar_mp3(bE, H, B, D);
    eG(q, :) = errGran(yE);
    YE{q} = yE;                                                                                 %#ok<SAGROW>
    alterados{q} = find(eG(q, :) > 1e-9);                                                       %#ok<SAGROW>
    % V2: trama de la ranura frente a trama del granulo duenno del bit
    sBit = cambia - 1;                 % las ranuras concatenadas SON el flujo de datos principales (sin CRC)
    otra = 0; enDatos = 0;
    for j = 1:numel(cambia)
        g = find(sBit(j) >= iniG & sBit(j) < finG, 1);
        if isempty(g), continue; end                                  % bit de relleno o sin usar
        enDatos = enDatos + 1;
        if ceil(g/2) ~= tramaDe(ceil(cambia(j)/8)), otra = otra + 1; end
    end
    n = (1:numel(y0)).';
    snr = 10*log10(sum(y0(n).^2) / sum((yE(n) - y0(n)).^2));
    res(q, :) = [numel(cambia), numel(unique(tramaDe(ceil(cambia/8)))), numel(iE.granulosSilenciados), ...
        nnz(eG(q, :) > 1e-9), snr, enDatos, otra];
    fprintf('V1  BER %.0e: %d bits cambiados en %d tramas; %d granulos silenciados; %d de %d granulos alterados; SNR frente a la salida limpia %.1f dB\n', ...
        bers(q), res(q, 1), res(q, 2), res(q, 3), res(q, 4), G, snr);
    fprintf('V2      de los %d bits que caen en datos de algun granulo, %d pertenecen a un granulo de OTRA trama (reserva de bits)\n', ...
        enDatos, otra);
    audiowrite(fullfile(rutaRes, sprintf('musica_densa_128_BER1e%d.wav', round(log10(bers(q))))), ...
        max(-1, min(1, yE(retardo+1:end))), 44100);
end

%% V4. Como es cada perturbacion (para describir el efecto audible a partir de mediciones)
% Evento = granulos alterados consecutivos. Por evento: duracion, relacion senal/error local (energia de la
% salida limpia frente a la del error en esos granulos) y centroide espectral del error.
% Lectura (criterio aproximado, no un modelo de audicion): SER local < 10 dB -> el error compite con la musica
% y se oye como un chasquido o rafaga; SER > 30 dB -> el error queda muy por debajo y probablemente se enmascara.
fprintf('\nV4  Perturbaciones (evento = granulos alterados consecutivos; SER = senal/error local):\n');
fprintf('    BER     eventos  dur. media  dur. max   SER<10 dB  10-30 dB  >30 dB   SER mediana  centroide del error (mediana)\n');
ev = cell(1, numel(bers));
for q = 1:numel(bers)
    a = alterados{q};  if isempty(a), continue; end
    corte = [0, find(diff(a) > 1), numel(a)];
    nE = numel(corte) - 1;  E4 = zeros(nE, 4);          % duracion (ms), SER (dB), centroide (Hz), granulo inicial
    for k = 1:nE
        gg = a(corte(k)+1 : corte(k+1));
        m = (gg(1)-1)*576 + 1 : min(gg(end)*576, numel(y0));
        s = y0(m);  e = YE{q}(m) - s;
        Ef = abs(fft(e)).^2;  f = (0:numel(e)-1)'*44100/numel(e);  h = f <= 22050;
        E4(k, :) = [numel(gg)*576/44.1, 10*log10(sum(s.^2)/max(sum(e.^2), eps)), sum(f(h).*Ef(h))/sum(Ef(h)), gg(1)];
    end
    ev{q} = E4;
    fprintf('    %.0e  %7d  %8.1f ms %7.1f ms  %9d  %8d  %6d   %8.1f dB  %8.0f Hz\n', bers(q), nE, mean(E4(:,1)), ...
        max(E4(:,1)), sum(E4(:,2) < 10), sum(E4(:,2) >= 10 & E4(:,2) <= 30), sum(E4(:,2) > 30), median(E4(:,2)), median(E4(:,3)));
end
fprintf('    (un granulo = 13.06 ms; un error en un granulo afecta 2 granulos de salida por el solapamiento de la IMDCT)\n');

%% V3. Una ranura completa danada
[~, t0] = max(i0.main_data_begin(2:end));        % la trama t0 + 1 empieza muy atras: se danna la ranura de t0
bE = bytes;  idx = T(t0).iniDatos : T(t0).finDatos;
bE(idx) = bitxor(bE(idx), uint8(255));                                % se invierten todos sus bits
yE = mt417_decodificar_mp3(bE, H, B, D);
alt = find(errGran(yE) > 1e-9);
fprintf('\nV3  Ranura de la trama %d invertida (main_data_begin de la trama %d = %d bytes): granulos alterados %s\n', ...
    t0, t0 + 1, i0.main_data_begin(t0 + 1), mat2str(alt));
fprintf('    tramas de esos granulos: %s (la trama danada es la %d)\n', mat2str(unique(ceil(alt/2))), t0);

%% Figura
fig = figure('Name', 'P5d errores', 'Position', [60 60 1000 600]);
for q = 1:numel(bers)
    subplot(numel(bers), 1, q);
    stem(1:G, eG(q, :), 'Marker', 'none'); grid on;
    xlabel('Granulo'); ylabel('max |error| (+-1)');
    title(sprintf('BER = %.0e en los datos principales: error de cada granulo frente a la salida limpia', bers(q)));
end
saveas(fig, fullfile(rutaRes, 'p5d_errores_bit.png'));
save(fullfile(rutaRes, 'p5d_resultados.mat'), 'res', 'bers', 'eG', 't0', 'alt', 'ev');
fprintf('\nGuardado en datos/resultados/P5_flujo/: p5d_resultados.mat, p5d_errores_bit.png, musica_densa_128_BER*.wav\n');
fprintf('P5(d) COMPLETADO\n');

%% Para sustentar
% - Un bit cambiado en Huffman desordena la lectura de ESE granulo desde ese punto (valores falsos, a veces
%   un codigo invalido: el decodificador silencia el granulo). No se pierde la sincronia con los granulos
%   siguientes porque cada uno empieza en una posicion conocida (part2_3_length de la side info).
% - Efecto audible: chasquidos o "burbujas" de 13 a 26 ms (uno o dos granulos) y, en factores de escala,
%   bandas con ganancia equivocada; a 1e-4 son frecuentes y molestos.
% - Reserva de bits: la ranura de la trama t guarda datos de granulos de tramas POSTERIORES
%   (main_data_begin > 0). Un error o una trama perdida en t dania tambien a esas tramas: el error se propaga.
% - El CRC solo protege cabecera y side info; los datos principales no tienen proteccion en Layer III.

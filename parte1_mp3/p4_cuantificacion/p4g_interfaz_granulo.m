%% MT417 - LABORATORIO 3-4 - PROBLEMA 4: interfaz de un granulo (la que usara el 3(f))
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes.
%
% Por que se hace: el 3(f) necesita cuantificar granulos reales con el lazo completo y volver a xr para
% medir el pre-eco. Este script prueba las tres funciones de interfaz:
%   Q = mt417_cuantificar_granulo(xr, xmin, tipo, max_bits)   lazos interno + externo, bits desglosados
%   [xr_hat, X_hat] = mt417_decuantificar_granulo(Q)          ecuacion (10), misma convencion que xr
%   C = mt417_contar_bits_huffman(ix, tipo)                   tablas, regiones y bits de Huffman
% y el presupuesto P = mt417_presupuesto_bits(64, 44100, n).
%
% Parte A (VERIFICADA aqui): un granulo largo y uno corto de la senal de transitorios de referencia de
%   dist10 (xr y xmin de entrada exportados por dist10). Se codifican a 128 y a 64 kbit/s con el max_bits
%   que uso dist10 y se compara el resultado con dist10.
% Parte B (NO VERIFICADA, desactivada): los mismos pasos con TU cadena y TU transitorios.wav. Hay que
%   ajustar las lineas marcadas a la firma real de tus funciones (no estaban disponibles al escribirlo).
clc; close all; clear;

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
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P4_cuantificacion');
if ~exist(rutaRes, 'dir'), mkdir(rutaRes); end
R = mt417_cargar_ref_loop(rutaRef);
fprintf('P4: interfaz de un granulo\n\n');

%% 2. Presupuesto a 64 kbit/s
P = mt417_presupuesto_bits(64, 44100, 100);
fprintf('Presupuesto 64 kbit/s, 44.1 kHz: %.2f bits/trama de media\n', P.bits_trama_media);
fprintf('  tramas de %d u %d bits (padding en %d de 100); - %d cabecera - %d side info\n', ...
    min(P.bitsPorTrama), max(P.bitsPorTrama), sum(P.padding), P.cabecera, P.side_info);
fprintf('  mean_bits por granulo: %d u %d (media %.2f) = presupuesto SIN reserva\n\n', ...
    min(P.mean_bits), max(P.mean_bits), P.mean_bits_medio);
assert(abs(P.bits_trama_media - 1671.84) < 0.01, 'presupuesto: 1671.84 esperado');

%% 3. Parte A: granulos de referencia (transitorios de dist10, senal 2)
kL = find([R.V.senal] == 2 & [R.V.block_type] == 0, 1);          % largo
kS = find([R.V.senal] == 2 & [R.V.block_type] == 2, 1);          % corto
casos = [kL kS]; etiqueta = {'largo (tipo 0)', 'corto (tipo 2)'};
tasas = [128 64];
res = struct([]);
for c = 1:2
    v = R.V(casos(c)); tipo = v.block_type;
    if tipo == 2, xmin = v.xmin_s; else, xmin = v.xmin_l(:); end
    for it = 1:2
        kG = find(R.G.senal == v.senal & R.G.tasa == tasas(it) & R.G.g == v.g, 1);
        mb = R.G.max_bits(kG);
        Q = mt417_cuantificar_granulo(v.xr, xmin, tipo, mb, struct('orden_count1', 'dist10'));   % como dist10
        Qiso = mt417_cuantificar_granulo(v.xr, xmin, tipo, mb);                                     % orden ISO
        [xh, Xh] = mt417_decuantificar_granulo(Q);
        if tipo == 2, sfRef = squeeze(R.G.scalefac_s(kG, :, :)); sfMio = Q.scalefac_s;
        else, sfRef = R.G.scalefac_l(kG, :)'; sfMio = Q.scalefac_l; end
        igual = Q.global_gain == R.G.global_gain(kG) && Q.bits.total == R.G.part2_3_length(kG) && ...
            Q.bits.part2 == R.G.part2_length(kG) && isequal(sfMio(:), sfRef(:)) && Q.preflag == R.G.preflag(kG);
        if tasas(it) == 128, igual = igual && isequal(Q.ix(:), double(v.ix(:))); end
        err = v.xr(:) - xh;
        snr = 10*log10(sum(v.xr(:).^2) / max(sum(err.^2), realmin));
        C = mt417_contar_bits_huffman(Q.ix, tipo, struct('orden_count1', 'dist10'));
        assert(C.bits == Q.bits.big_values + Q.bits.count1, 'contar_bits: no coincide');
        assert(C.bits_codigos + C.bits_linbits + C.bits_signos_big == C.bits_big, 'desglose big_values');
        assert(isequal(size(Xh), [18 32]), 'X_hat no es 18 x 32');
        res(end+1).caso = etiqueta{c}; res(end).tasa = tasas(it); res(end).g = v.g; %#ok<SAGROW>
        res(end).Q = Q; res(end).Qiso = Qiso; res(end).igual = igual; res(end).snr = snr;
        fprintf('%-15s g=%4d %3d kbit/s  max_bits %4d | gg %3d (dist10 %3d) | bits part2 %3d + big %4d + count1 %3d = %4d (linbits %d) | n_outer %2d | parada [%d %d %d] | SNR xr %5.1f dB | igual a dist10: %s\n', ...
            etiqueta{c}, v.g, tasas(it), mb, Q.global_gain, R.G.global_gain(kG), Q.bits.part2, Q.bits.big_values, ...
            Q.bits.count1, Q.bits.total, Q.bits.linbits, Q.n_outer, Q.parada.sin_exceso, Q.parada.todas_amplificadas, ...
            Q.parada.limite_scalefac, snr, mat2str(igual));
        fprintf('%15s   con el orden ISO de count1: gg %3d, bits %4d (dist10 usa otro orden de cuadruplas, hallazgo R)\n', '', Qiso.global_gain, Qiso.bits.total);
    end
end
assert(all([res.igual]), 'Parte A: algun granulo no coincide con dist10');
fprintf('\nParte A: los 4 casos (largo y corto, 128 y 64 kbit/s) coinciden con dist10 (con su orden de count1)\n');

%% 4. NMR por banda antes y despues del lazo (64 kbit/s)
fig = figure('Name', 'P4 interfaz', 'Position', [60 60 1100 420]);
for c = 1:2
    r = res(2*c);                                   % caso a 64 kbit/s (resultado identico a dist10)
    subplot(1, 2, c);
    if r.Q.tipo == 2
        n0 = max(r.Q.nmr_inicial, [], 2); n1 = max(r.Q.nmr_final, [], 2); xl = 'Banda corta (max de 3 ventanas)';
    else
        n0 = r.Q.nmr_inicial; n1 = r.Q.nmr_final; xl = 'Banda de factores de escala';
    end
    n0 = max(n0, -40); n1 = max(n1, -40);
    bar(0:numel(n0)-1, [n0 n1]); grid on; hold on; plot([-0.5 numel(n0)-0.5], [0 0], 'k--');
    xlabel(xl); ylabel('NMR = ruido / mascara [dB]');
    title(sprintf('%s, 64 kbit/s', r.caso)); legend({'iteracion 1', 'final', 'NMR = 0'}, 'Location', 'southoutside');
    fprintf('%-15s 64 kbit/s: bandas con NMR > 0 dB: %d en la iteracion 1, %d al final\n', r.caso, sum(n0 > 0), sum(n1 > 0));
end
mt417_p4_sgtitle(fig, 'P4: NMR por banda antes y despues del lazo externo (granulos de referencia)');
saveas(fig, fullfile(rutaRes, 'p4g_nmr_interfaz.png'));
save(fullfile(rutaRes, 'p4g_resultados.mat'), 'res', 'P');
fprintf('\nGuardado en datos/resultados/P4_cuantificacion/: p4g_resultados.mat, p4g_nmr_interfaz.png\n');

%% 5. Parte B: con TU cadena (desactivada; ajustar y poner usarMiCadena = true)
usarMiCadena = false;
if usarMiCadena
    [x, fs] = audioread(fullfile(rutaAudio, 'transitorios.wav'));   % +-1: la escala que espera el lazo
    % ---- AJUSTA estas lineas a la firma real de tus funciones ----
    % S = mt417_polyphase_analysis(x);                 % muestras de subbanda por granulo
    % X = mt417_mdct_hibrida(S(:,:,g), tipo, estado);  % 18 x 32
    % X = mt417_antialias(X, tipo, false);
    % [thm, en, ratio_l, ratio_s] = mt417_umbral(...); % tu modelo psicoacustico (2(d))
    % --------------------------------------------------------------
    % [~, B] = mt417_p4_tablas();
    % xmin = mt417_calc_xmin(X(:), ratio_l, ratio_s, tipo, B);   % cierra el xmin pendiente de 2(d)
    % Q = mt417_cuantificar_granulo(X, xmin, tipo, round(P.mean_bits_medio));
    % [~, Xh] = mt417_decuantificar_granulo(Q);
    % Xh = mt417_antialias(Xh, tipo, true);  % -> mt417_imdct_hibrida -> mt417_polyphase_synthesis
end

%% Para sustentar
% - Presupuesto: 64 kbit/s x 1152/44100 s = 1671.84 bits por trama de media; se descuentan 32 de cabecera y
%   136 de side info (mono) y el resto se reparte entre los 2 granulos: ~752 bits por granulo (mean_bits).
%   Con reserva, un granulo dificil (PE alta) puede gastar mas, hasta lo que haya ahorrado la reserva.
% - El lazo interno elige global_gain para que los bits quepan; el externo amplifica (factores de escala)
%   las bandas cuyo ruido supera xmin. A 64 kbit/s quedan bandas con NMR > 0: faltan bits.
% - El decodificador aplica la ecuacion (10): |is|^(4/3) por 2^((global_gain-210)/4) y los factores de escala.

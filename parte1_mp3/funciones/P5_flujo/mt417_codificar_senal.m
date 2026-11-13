function E = mt417_codificar_senal(Z, kbps, H, B, cfg)
%MT417_CODIFICAR_SENAL Cuantificacion y codificacion sin perdidas de una senal completa (Problema 4).
%   E = mt417_codificar_senal(Z, kbps, H, B, cfg)
%     Z     salida de mt417_codificar_cadena(x, P, C, cfg) (trae xr, xmin, pe y tipo de cada granulo)
%     kbps  tasa CBR en kbit/s (64, 96, 128, 192)
%     H, B  mt417_cargar_huffman, mt417_cargar_sfb
%     cfg.orden_count1  'iso' (por defecto, el del grupo) o 'dist10' (para cotejar, hallazgo R)
%     cfg.reserva       true (por defecto): reserva de bits (max_bits por PE, mt417_reservorio);
%                       false: max_bits = mean_bits en todos los granulos (sin reserva)
%     cfg.crc           false (por defecto); true: se reservan 16 bits por trama para el CRC-16
%   ESCALA: xr y xmin ya vienen en la escala de dist10 (mt417_mdct_hibrida, PCM en +-1).
%
%   Para cada granulo g (trama t = floor(g/2), g par = granulo 0): reserva de bits (ResvMaxBits con la
%   PE), lazo externo (mt417_outer_loop), ResvAdjust; al final de cada trama ResvFrameEnd (relleno).
%   E (G = numero de granulos; columna g + 1 = granulo g, base 0):
%     tipo, pe, max_bits, mean_bits (por trama), bitsPorTrama, global_gain, part2_length,
%     part2_3_lazo (antes del relleno), part2_3_length (con relleno), scalefac_compress, preflag,
%     scalefac_l (21 x G), scalefac_s (12 x 3 x G), ix (576 x G, magnitudes), signo (576 x G),
%     big_values, count1, count1table_select, table_select (3 x G), region0_count, region1_count,
%     n_outer, n_inner, n_bin, main_data_begin (por granulo, de su trama), resvDrain (por trama),
%     parada (3 x G: sin_exceso, todas_amplificadas, limite_scalefac), xr (576 x G, escala norma)
%   Compatible con MATLAB R2021a.
% Origen: P5 del grupo (W. G. Taipe), validado contra dist10; adaptado por Daniel Ramos a su cadena (P1-P3).
if nargin < 5, cfg = struct(); end
if ~isfield(cfg, 'orden_count1'), cfg.orden_count1 = 'iso'; end
if ~isfield(cfg, 'reserva'),      cfg.reserva = true; end
if ~isfield(cfg, 'crc'),          cfg.crc = false; end
if ~isfield(cfg, 'fs'),           cfg.fs = 44100; end
assert(isfield(Z, 'xr') && isfield(Z, 'xmin'), 'mt417_codificar_senal: Z debe venir de mt417_codificar_cadena');
G = Z.G; nT = ceil(G / 2);
[bpf, mb] = mt417_longitud_trama(kbps, cfg.fs, nT);
if cfg.crc, bpfEf = bpf - 16; mb = (bpfEf - 168) / 2; else, bpfEf = bpf; end   % con CRC: 16 bits menos de datos
cl = struct('orden_count1', cfg.orden_count1);

E = struct('G', G, 'kbps', kbps, 'cfg', cfg, 'bitsPorTrama', bpf, 'mean_bits', mb);
E.tipo = Z.tipo; E.pe = Z.pe;
[E.max_bits, E.global_gain, E.part2_length, E.part2_3_lazo, E.part2_3_length, E.scalefac_compress, E.preflag, ...
 E.big_values, E.count1, E.count1table_select, E.region0_count, E.region1_count, E.n_outer, E.n_inner, E.n_bin, ...
 E.main_data_begin] = deal(zeros(1, G));
E.scalefac_l = zeros(21, G); E.scalefac_s = zeros(12, 3, G); E.ix = zeros(576, G); E.signo = zeros(576, G);
E.table_select = zeros(3, G); E.parada = false(3, G); E.xr = zeros(576, G); E.resvDrain = zeros(1, nT);
E.resv_antes = zeros(1, G);

st = mt417_reservorio('init');
for t = 1:nT
    st = mt417_reservorio('inicio_trama', st, bpfEf(t));
    p23 = zeros(1, 2); mdb = st.size / 8;
    for gr = 0:1
        g = 2*(t-1) + gr; k = g + 1;
        if k > G, break; end
        bt = Z.tipo(k);
        xr = Z.xr(:, k); xm = Z.xmin{k};
        if bt == 2, xml = zeros(21, 1); xms = xm; else, xml = xm(:); xms = zeros(12, 3); end
        E.resv_antes(k) = st.size;
        if cfg.reserva
            [st, mx] = mt417_reservorio('max_bits', st, Z.pe(k), mb(t));
        else
            mx = mb(t);
        end
        S = mt417_outer_loop(xr, xml, xms, mx, bt, H, B, cl);
        st = mt417_reservorio('ajustar', st, mb(t), S.part2_3_length);
        p23(gr+1) = S.part2_3_length;
        E.max_bits(k) = mx; E.global_gain(k) = S.global_gain; E.part2_length(k) = S.part2_length;
        E.part2_3_lazo(k) = S.part2_3_length; E.scalefac_compress(k) = S.scalefac_compress; E.preflag(k) = S.preflag;
        E.scalefac_l(:, k) = S.scalefac_l; E.scalefac_s(:, :, k) = S.scalefac_s;
        E.ix(:, k) = S.ix; E.signo(:, k) = sign(xr); E.xr(:, k) = xr;
        E.big_values(k) = S.gi.big_values; E.count1(k) = S.gi.count1; E.count1table_select(k) = S.gi.count1table_select;
        E.table_select(:, k) = S.gi.table_select(:); E.region0_count(k) = S.gi.region0_count; E.region1_count(k) = S.gi.region1_count;
        E.n_outer(k) = S.n_outer; E.n_inner(k) = S.n_inner; E.n_bin(k) = S.n_bin; E.main_data_begin(k) = mdb;
        E.parada(:, k) = [S.parada.sin_exceso; S.parada.todas_amplificadas; S.parada.limite_scalefac];
    end
    [st, fin] = mt417_reservorio('fin_trama', st, p23);
    E.part2_3_length(2*(t-1) + (1:2)) = fin.part2_3_length(1:min(2, G - 2*(t-1)));
    E.resvDrain(t) = fin.resvDrain;
end
E.part2_3_length = E.part2_3_length(1:G);
end

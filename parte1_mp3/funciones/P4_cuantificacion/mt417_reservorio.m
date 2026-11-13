function [st, salida] = mt417_reservorio(accion, st, varargin)
%MT417_RESERVORIO Reserva de bits de Layer III (ISO 11172-3, C.1.5.4.2.2), como reservoir.c de dist10.
%   st = mt417_reservorio('init')                                     estado inicial (reserva vacia)
%   st = mt417_reservorio('inicio_trama', st, bitsPorTrama)           ResvFrameBegin
%   [st, max_bits] = mt417_reservorio('max_bits', st, pe, mean_bits)  ResvMaxBits (por granulo, mono)
%   st = mt417_reservorio('ajustar', st, mean_bits, part2_3_length)   ResvAdjust (tras cada granulo)
%   [st, info] = mt417_reservorio('fin_trama', st, part2_3_length_gr) ResvFrameEnd
%
%   st.size  bits en la reserva (multiplo de 8 al final de cada trama = main_data_begin * 8)
%   st.max   tamano maximo: min(7680 - bitsPorTrama, 4088) (main_data_begin tiene 9 bits en MPEG-1)
%   'fin_trama' recibe part2_3_length de los dos granulos (1 x 2) y devuelve info con:
%     part2_3_length (1 x 2, con el relleno ya sumado), relleno, resvDrain (bits que no caben y se
%     mandan como datos auxiliares), main_data_begin_siguiente.
%   Mono (un canal); la regla de mean_bits impar de dist10 solo afecta a estereo.
%   Reglas de ResvMaxBits (todo con enteros, como en C):
%     max_bits = min(mean_bits, 4095)
%     mas = trunc(3.1 PE - mean_bits); si mas > 100: add = min(floor(6 size / 10), mas)
%     exceso = size - floor(8 max / 10) - add; si exceso > 0: add = add + exceso
%     max_bits = min(max_bits + add, 4095)        (si st.max = 0: max_bits = mean_bits)
%   Relleno (ResvFrameEnd): exceso sobre st.max y bits para alinear a bytes se suman al
%   part2_3_length del granulo 0 (plan a) si el total queda < 4095; si no se reparten (plan b) y el
%   sobrante va a resvDrain. Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
salida = [];
switch accion
    case 'init'
        st = struct('size', 0, 'max', 0);
    case 'inicio_trama'
        bitsPorTrama = varargin{1};
        if bitsPorTrama > 7680, st.max = 0; else, st.max = 7680 - bitsPorTrama; end
        if st.max > 4088, st.max = 4088; end
    case 'max_bits'
        pe = varargin{1}; mean_bits = varargin{2};
        mb = min(mean_bits, 4095);
        if st.max == 0, salida = mb; return; end
        mas = fix(pe * 3.1 - mean_bits);
        add = 0;
        if mas > 100
            frac = floor((st.size * 6) / 10);
            if frac < mas, add = frac; else, add = mas; end
        end
        exceso = st.size - floor((st.max * 8) / 10) - add;
        if exceso > 0, add = add + exceso; end
        salida = min(mb + add, 4095);
    case 'ajustar'
        mean_bits = varargin{1}; p23 = varargin{2};
        st.size = st.size + mean_bits - p23;
    case 'fin_trama'
        p23 = varargin{1}(:)';
        over = max(st.size - st.max, 0);
        st.size = st.size - over;
        relleno = over;
        r = mod(st.size, 8);
        if r ~= 0, relleno = relleno + r; st.size = st.size - r; end
        drain = 0; r0 = relleno;
        if relleno > 0
            if p23(1) + relleno < 4095
                p23(1) = p23(1) + relleno;
            else
                for gr = 1:numel(p23)
                    if relleno == 0, break; end
                    extra = 4095 - p23(gr);
                    esteGr = min(extra, relleno);
                    p23(gr) = p23(gr) + esteGr; relleno = relleno - esteGr;
                end
                drain = relleno;
            end
        end
        salida = struct('part2_3_length', p23, 'relleno', r0, 'resvDrain', drain, ...
                        'main_data_begin_siguiente', st.size / 8);
    otherwise
        error('mt417_reservorio: accion desconocida "%s"', accion);
end
end

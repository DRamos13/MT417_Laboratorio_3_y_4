function varargout = mt417_calc_scfsi(accion, varargin)
%MT417_CALC_SCFSI Seleccion de reutilizacion de factores de escala (scfsi) entre granulos de una trama.
%   f = mt417_calc_scfsi('features', xr, xmin_l, block_type)
%       Magnitudes del granulo que usa la regla (xr y xmin en la escala de la norma, p4g):
%       f.largo (block_type ~= 2), f.nz (xr no es todo cero), f.en_tot, f.en (21 x 1), f.xm (21 x 1)
%       en log2 y truncadas hacia cero a entero, como las arrays int de calc_scfsi de dist10.
%   [scfsi, info] = mt417_calc_scfsi('regla', f0, f1, cfg)
%       scfsi (1 x 4): 1 si el granulo 1 reutiliza los factores de escala del granulo 0 en esa banda
%       (bandas 0-5, 6-10, 11-15, 16-20). info.cond = condiciones cumplidas (de 6), info.tp, info.sum0/sum1.
%       cfg.modo = 'iso' (regla pretendida, por defecto) o 'dist10' (reproduce los indices cruzados del
%       codigo C: nunca activa en mono, hallazgo S).
%
%   Regla pretendida (calc_scfsi, loop.c): se exige 6 condiciones: espectro no nulo en los dos granulos (2),
%   ninguno corto (2), |En_tot0 - En_tot1| < 10 (1) y sum_sfb |en0 - en1| < 100 (1). Si se cumplen, cada banda
%   scfsi se activa si sum |en0 - en1| < 10 y sum |xm0 - xm1| < 10 en esa banda (en: energia, xm: xmin).
%   Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
switch accion
    case 'features'
        [xr, xm, bt] = deal(varargin{:});
        f.largo = (bt ~= 2); f.nz = any(xr(:) ~= 0);
        f.en_tot = lg(sum(xr(:).^2));
        f.en = zeros(21, 1); f.xm = zeros(21, 1);
        if f.largo
            b = [0 4 8 12 16 20 24 30 36 44 52 62 74 90 110 134 162 196 238 288 342 418 576];   % scalefac_band_long (44.1 kHz)
            for s = 1:21
                f.en(s) = lg(sum(xr(b(s)+1:b(s+1)).^2));
                f.xm(s) = lg(xm(s));
            end
        end
        varargout{1} = f;
    case 'regla'
        f0 = varargin{1}; f1 = varargin{2};
        modo = 'iso'; if numel(varargin) >= 3 && isfield(varargin{3}, 'modo'), modo = varargin{3}.modo; end
        bandas = [0 6 11 16 21];
        info = struct('cond', 0, 'tp', NaN, 'sum0', zeros(1, 4), 'sum1', zeros(1, 4));
        scfsi = [0 0 0 0];
        if strcmp(modo, 'iso')
            c = f0.nz + f1.nz + f0.largo + f1.largo;
            c = c + (abs(f0.en_tot - f1.en_tot) < 10);
            if f0.largo && f1.largo
                info.tp = sum(abs(f0.en - f1.en)); c = c + (info.tp < 100);
            end
            info.cond = c;
            if c == 6
                for b = 1:4
                    s = bandas(b)+1:bandas(b+1);
                    info.sum0(b) = sum(abs(f0.en(s) - f1.en(s))); info.sum1(b) = sum(abs(f0.xm(s) - f1.xm(s)));
                    scfsi(b) = double(info.sum0(b) < 10 && info.sum1(b) < 10);
                end
            end
        else
            % dist10 (mono, ch = 0): xrmax[ch][gr2] lee [0][1], nunca escrito => 1 condicion menos;
            % el control de bloques cortos lee dos veces el granulo actual; abs(en_tot[0] - en_tot[1])
            % resta punteros (siempre 2) => cumple; en[0][1] nunca escrito => en1 = 0.
            c = f0.nz + 2*double(f1.largo) + 1;
            if f0.largo, info.tp = sum(abs(f0.en)); c = c + (info.tp < 100); end
            info.cond = c;
            if c == 6, error('mt417_calc_scfsi: la regla de dist10 no puede llegar a 6'); end
        end
        varargout{1} = scfsi; varargout{2} = info;
    otherwise
        error('mt417_calc_scfsi: accion desconocida');
end
end

function v = lg(e)
% log2 truncado hacia cero a entero (int en dist10); energia nula => 0
if e == 0, v = 0; else, v = fix(log(e) / log(2)); end
end

function [S, st] = mt417_imdct_hibrida(xr, tipo, st, mixto)
% MT417_IMDCT_HIBRIDA  IMDCT del decodificador: xr (18 x 32) -> subbandas (18 x 32).
% Autor: Daniel Ramos
%   [S, st] = mt417_imdct_hibrida(xr, tipo, st, mixto)
%   st.sol : 18 x 32, segunda mitad (solapamiento) del bloque anterior; [] al inicio
%   La salida de la llamada g son las muestras de subbanda del granulo g-1 (retardo de
%   un granulo de 576 muestras). Se deshace la inversion de signo del codificador.
if nargin < 4 || isempty(mixto), mixto = false; end
persistent sgn Kl Ks W
if isempty(Kl)
    sgn = ones(18,32);  sgn(2:2:18, 2:2:32) = -1;
    Kl = mt417_mdct_matriz(18).';               % 36 x 18
    Ks = mt417_mdct_matriz(6).';                % 12 x 6
    W  = mt417_ventanas_mdct();
end
if nargin < 3 || isempty(st), st.sol = zeros(18,32); end
y = zeros(36,32);
for sb = 1:32
    t = tipo;
    if mixto && sb <= 2, t = 0; end
    if t == 2
        for l = 0:2
            seg = Ks * xr(3*(0:5)' + l + 1, sb);
            y(6*l + 6 + (1:12), sb) = y(6*l + 6 + (1:12), sb) + W.t2 .* seg;
        end
    else
        y(:,sb) = W.largas(:,t+1) .* (Kl * xr(:,sb));
    end
end
S = (y(1:18,:) + st.sol) .* sgn;
st.sol = y(19:36,:);
end

function [okRango, exc] = mt417_revisar_sfb(S, nPart)
% MT417_REVISAR_SFB  Revisa las bandas de factores de escala (sfb).
% Autor: Daniel Ramos
% Rango de indices y pesos; lista de fronteras donde la particion final
% de una banda no es la inicial de la siguiente o los pesos no suman 1.
okRango = all(S.bu >= 1) && all(S.bo <= nPart) && all(S.bu <= S.bo) && ...
          all(S.w1 >= 0 & S.w1 <= 1) && all(S.w2 >= 0 & S.w2 <= 1) && S.bu(1) == 1;
exc = zeros(0,2);
for s = 1:numel(S.bu)-1
    if S.bo(s) ~= S.bu(s+1) || abs(S.w2(s) + S.w1(s+1) - 1) > 0.0015
        exc(end+1,:) = [s, S.w2(s) + S.w1(s+1)]; %#ok<AGROW>
    end
end
end

function [X, Y, T] = mt417_p4d_pares(ix, gi, bt, B)
% Pares (x, y) y tabla usada, en el orden de dist10: tres regiones de big_values (largo/inicio/parada)
% o, en corto, por banda y ventana con table_select(1) (sfb inicio < 12) o (2).
X = zeros(0,1); Y = X; T = X; ix = abs(ix(:));
if bt == 2
    for sfb = 0:12
        k0 = B.corto(sfb+1); k1 = B.corto(sfb+2);
        if k0 < 12, t = gi.table_select(1); else, t = gi.table_select(2); end
        if t == 0, continue; end
        for w = 0:2
            for k = k0:2:k1-1
                X(end+1,1) = ix(3*k + w + 1); Y(end+1,1) = ix(3*(k+1) + w + 1); T(end+1,1) = t; %#ok<AGROW>
            end
        end
    end
else
    lim = [0 gi.address1; gi.address1 gi.address2; gi.address2 gi.address3];
    for r = 1:3
        t = gi.table_select(r); if t == 0, continue; end
        for k = lim(r,1):2:lim(r,2)-1
            X(end+1,1) = ix(k+1); Y(end+1,1) = ix(k+2); T(end+1,1) = t; %#ok<AGROW>
        end
    end
end
end

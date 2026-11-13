function p = mt417_pretab()
%MT417_PRETAB Tabla de preenfasis de Layer III (ISO 11172-3, Tabla B.6), 21 bandas largas.
%   p = mt417_pretab()   vector columna de 21 enteros (sfb 0..20 en base 0).
%   Con preflag = 1 se suma pretab(sfb) a scalefac_l(sfb): realza las bandas altas
%   (sfb 11 a 20) sin transmitir sus factores de escala. Igual que pretab[] de dist10
%   (lsf/encoder/loop.c). Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
p = [0 0 0 0 0 0 0 0 0 0 0 1 1 1 1 2 2 3 3 3 2]';
end

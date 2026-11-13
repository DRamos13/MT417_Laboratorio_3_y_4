function [bitsPorTrama, mean_bits, padding] = mt417_longitud_trama(kbps, fs, nTramas)
%MT417_LONGITUD_TRAMA Longitud de cada trama MPEG-1 Layer III y bits medios de datos por granulo (mono).
%   [bitsPorTrama, mean_bits, padding] = mt417_longitud_trama(kbps, fs, nTramas)
%   Una trama dura 1152 muestras; a 44.1 kHz y 128 kbit/s mide 417.96 "slots" (bytes): el exceso
%   fraccionario se reparte anadiendo un byte (padding) en algunas tramas (musicin.c de dist10):
%     avg = 1152/fs * kbps*1000/8;   whole = floor(avg);   frac = avg - whole;   lag = -frac
%     por trama: si lag > frac - 1 -> sin padding, lag -= frac; si no -> padding, lag += 1 - frac
%   bitsPorTrama = 8 (whole + padding);  mean_bits = (bitsPorTrama - 168) / 2, con 168 = 32 bits de
%   cabecera + 136 de informacion lateral en mono. Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
avg = 1152 / fs * (kbps * 1000 / 8);
whole = floor(avg); frac = avg - whole; lag = -frac;
bitsPorTrama = zeros(nTramas, 1); padding = zeros(nTramas, 1);
for t = 1:nTramas
    if frac ~= 0
        if lag > frac - 1, lag = lag - frac; padding(t) = 0;
        else, padding(t) = 1; lag = lag + (1 - frac); end
    end
    bitsPorTrama(t) = 8 * whole + 8 * padding(t);
end
mean_bits = (bitsPorTrama - 168) / 2;
end

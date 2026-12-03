function [b, a] = mt417_rbj(tipo, f0, fs, Q, dBgain)
%MT417_RBJ Biquad de Bristow-Johnson (Audio EQ Cookbook), normalizado con a(1) = 1.
%   [b, a] = mt417_rbj(tipo, f0, fs, Q, dBgain)
%   tipo: 'lpf' 'hpf' 'bpf' (pico 0 dB) 'notch' 'peaking' 'lowshelf' 'highshelf'
%   f0 [Hz], fs [Hz], Q (para los shelving, Q = 1/sqrt(2) equivale a S = 1), dBgain [dB]
%   Convencion: H(z) = (b0 + b1 z^-1 + b2 z^-2) / (1 + a1 z^-1 + a2 z^-2)  (la de MATLAB y esp-dsp).
%   Compatible con MATLAB R2021a, sin toolboxes.
if nargin < 5, dBgain = 0; end
A  = 10^(dBgain / 40);
w0 = 2 * pi * f0 / fs;
cs = cos(w0); sn = sin(w0);
al = sn / (2 * Q);
switch lower(tipo)
    case 'lpf'
        b = [(1-cs)/2, 1-cs, (1-cs)/2];        a = [1+al, -2*cs, 1-al];
    case 'hpf'
        b = [(1+cs)/2, -(1+cs), (1+cs)/2];     a = [1+al, -2*cs, 1-al];
    case 'bpf'
        b = [al, 0, -al];                      a = [1+al, -2*cs, 1-al];
    case 'notch'
        b = [1, -2*cs, 1];                     a = [1+al, -2*cs, 1-al];
    case 'peaking'
        b = [1+al*A, -2*cs, 1-al*A];           a = [1+al/A, -2*cs, 1-al/A];
    case 'lowshelf'
        sq = 2 * sqrt(A) * al;
        b = A * [(A+1)-(A-1)*cs+sq, 2*((A-1)-(A+1)*cs), (A+1)-(A-1)*cs-sq];
        a =     [(A+1)+(A-1)*cs+sq, -2*((A-1)+(A+1)*cs), (A+1)+(A-1)*cs-sq];
    case 'highshelf'
        sq = 2 * sqrt(A) * al;
        b = A * [(A+1)+(A-1)*cs+sq, -2*((A-1)+(A+1)*cs), (A+1)+(A-1)*cs-sq];
        a =     [(A+1)-(A-1)*cs+sq, 2*((A-1)-(A+1)*cs), (A+1)-(A-1)*cs-sq];
    otherwise
        error('mt417_rbj: tipo desconocido "%s"', tipo);
end
b = b / a(1);
a = a / a(1);
end

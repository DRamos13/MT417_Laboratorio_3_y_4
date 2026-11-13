function c = mt417_crc16(bits)
% MT417_CRC16  CRC-16 de MPEG audio: polinomio x^16 + x^15 + x^2 + 1 (0x8005), registro inicial 0xFFFF.
% Autor: Daniel Ramos
%   c = mt417_crc16(bits)   bits: vector de 0/1 (MSB primero). c: entero 0..65535.
%   En Layer III mono cubre los bits 16..31 de la cabecera y los 136 bits de la informacion lateral.
c = 65535;
for k = 1:numel(bits)
    msb = bitand(bitshift(c, -15), 1); c = bitand(bitshift(c, 1), 65535);
    if xor(msb == 1, bits(k) == 1), c = bitxor(c, 32773); end
end
end

function b = mt417_p4b_bits_paso(xr, paso, bt, H, B, cfg)
% Bits de Huffman con el paso dado; 100000 si algun ix excede el rango de las tablas (como count_bits).
ix = mt417_quantize(xr, paso, bt);
if max(ix) > 8205, b = 100000; return; end
b = mt417_count_bits(ix, bt, H, B, cfg).bits;
end

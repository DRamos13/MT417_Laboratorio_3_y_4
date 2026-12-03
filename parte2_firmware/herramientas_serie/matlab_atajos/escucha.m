function escucha()
%ESCUCHA Comparacion auditiva: 8 s de tono de 1 kHz por el parlante del ESP32 (suave y luego fuerte)
%   y despues 8 s del mismo tono por el parlante de la laptop.
s = serialport("COM8", 921600, "Timeout", 10); configureTerminator(s, "LF"); c = onCleanup(@() delete(s));
pause(2.5); flush(s); writeline(s, "eq off"); writeline(s, "filtro ninguno");
disp('1) ESP32, tono suave (-20 dBFS), 6 s'); writeline(s, "tono 1000 -20"); pause(6);
disp('2) ESP32, tono fuerte (-6 dBFS), 6 s');  writeline(s, "tono 1000 -6");  pause(6);
writeline(s, "silencio"); pause(2);
disp('3) LAPTOP, mismo tono, 6 s'); fs = 48000; t = (0:6*fs-1)'/fs; sound(0.2*sin(2*pi*1000*t), fs); pause(6.5);
disp('Fin');
end

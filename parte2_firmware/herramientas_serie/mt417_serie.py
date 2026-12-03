"""MT417 - envia un guion de comandos al ESP32 por COM8 y guarda todo lo que responde.
Uso: python mt417_serie.py <guion.txt> <salida.txt> [puerto]
Guion (una orden por linea):
  > comando          envia 'comando' al ESP32 (terminado en LF)
  espera N           registra durante N segundos
  hasta TEXTO N      registra hasta que llegue una linea que contenga TEXTO (maximo N segundos)
  nota TEXTO         escribe TEXTO en el registro (para anotar condiciones)
  # ...              comentario
"""
import sys, time, serial

def main():
    guion, salida = sys.argv[1], sys.argv[2]
    puerto = sys.argv[3] if len(sys.argv) > 3 else "COM8"
    s = serial.Serial()
    s.port, s.baudrate, s.timeout = puerto, 921600, 0.2
    s.dtr = False; s.rts = False            # no reiniciar el ESP32 al abrir el puerto
    s.open()
    out = open(salida, "w", encoding="utf-8", newline="\r\n")
    buf = b""
    def leer(dur, patron=None):
        nonlocal buf
        fin = time.time() + dur
        while time.time() < fin:
            buf += s.read(4096)
            while b"\n" in buf:
                lin, buf = buf.split(b"\n", 1)
                t = lin.decode("utf-8", "replace").rstrip("\r")
                out.write(t + "\n"); out.flush(); print(t, flush=True)
                if patron and patron in t:
                    return True
        return False
    leer(1.0)
    for linea in open(guion, encoding="utf-8"):
        linea = linea.strip()
        if not linea or linea.startswith("#"):
            continue
        if linea.startswith(">"):
            cmd = linea[1:].strip()
            s.write((cmd + "\n").encode()); s.flush(); leer(0.5)
        elif linea.startswith("espera"):
            leer(float(linea.split()[1]))
        elif linea.startswith("hasta"):
            partes = linea.split()
            ok = leer(float(partes[-1]), " ".join(partes[1:-1]))
            if not ok:
                msg = "[guion] AVISO: no llego '%s' en %s s" % (" ".join(partes[1:-1]), partes[-1])
                out.write(msg + "\n"); print(msg)
        elif linea.startswith("nota"):
            out.write(linea[4:].strip() + "\n"); out.flush()
    leer(1.0)
    out.close(); s.close()
    print("\n=== Listo. Registro guardado en:", salida)

if __name__ == "__main__":
    main()

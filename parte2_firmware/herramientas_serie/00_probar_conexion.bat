@echo off
cd /d C:\MT417\MT417_Laboratorio_3\herramientas_serie
C:\Espressif\python_env\idf5.5_py3.11_env\Scripts\python.exe mt417_serie.py guion_prueba.txt prueba_conexion.txt COM8
pause

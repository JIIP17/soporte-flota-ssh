#!/usr/bin/env python3
"""Empaqueta en un .tar las carpetas de diagnóstico de un rango de tiempo.

Se ejecuta EN el equipo (lo copia y lanza snapshot_diagnostico.bash).
Las carpetas de entrada se llaman con una marca de tiempo que ordena bien como
texto (por ejemplo 2026_03_14-10_25_07). Se toman las que caen entre -start y
-end (comparación de texto, el fin incluye todo lo que empiece por esa marca),
se copian a <salida>/<inicio>-<fin>/data y se empaquetan como
<salida>/<inicio>-<fin>_snapshot.tar. La carpeta temporal se borra al final.

Uso:
    python3 recolector_instantaneas.py -input DIR -output DIR -start INICIO -end FIN
"""
import argparse
import os
import shutil
import sys
import tarfile


def en_rango(nombre: str, inicio: str, fin: str) -> bool:
    return nombre >= inicio and (nombre <= fin or nombre.startswith(fin))


def recolectar(entrada: str, salida: str, inicio: str, fin: str) -> str:
    if not os.path.isdir(entrada):
        raise SystemExit(f"No existe la carpeta de entrada: {entrada}")

    nombre = f"{inicio}-{fin}"
    temporal = os.path.join(salida, nombre)
    datos = os.path.join(temporal, "data")
    os.makedirs(datos, exist_ok=True)

    copiadas = 0
    for carpeta in sorted(os.listdir(entrada)):
        ruta = os.path.join(entrada, carpeta)
        if not os.path.isdir(ruta) or not en_rango(carpeta, inicio, fin):
            continue
        for archivo in os.listdir(ruta):
            origen = os.path.join(ruta, archivo)
            if os.path.isfile(origen):
                shutil.copy2(origen, datos)
        copiadas += 1
        print(f"Copiada {carpeta}")

    if copiadas == 0:
        shutil.rmtree(temporal)
        raise SystemExit("Ninguna carpeta cae en el rango pedido.")

    destino = os.path.join(salida, f"{nombre}_snapshot.tar")
    print(f"Empaquetando {copiadas} carpetas en {destino}")
    with tarfile.open(destino, "w") as tar:
        tar.add(temporal, arcname=nombre)
    shutil.rmtree(temporal)
    print("Listo.")
    return destino


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("-input", required=True, help="carpeta con las carpetas por marca de tiempo")
    p.add_argument("-output", required=True, help="carpeta donde dejar el .tar")
    p.add_argument("-start", required=True, help="marca de inicio, p. ej. 2026_03_14-10_25")
    p.add_argument("-end", required=True, help="marca de fin, p. ej. 2026_03_14-10_40")
    a = p.parse_args()
    recolectar(a.input, a.output, a.start, a.end)
    return 0


if __name__ == "__main__":
    sys.exit(main())

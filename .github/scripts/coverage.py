"""Resumen de cobertura de pruebas (paso 3 del plan de mejora).

Lee coverage/lcov.info (de `flutter test --coverage`) y escribe en el
resumen del workflow:
  - el % de líneas cubiertas de lib/ (solo cuenta los archivos que las
    pruebas llegan a cargar),
  - cuántos archivos de lib/ ninguna prueba carga (0 %, y no aparecen
    en lcov),
  - el % por carpeta (features, services, screens, widgets…).

Falla si el % total baja del mínimo de .github/coverage_min.txt.
Si subes la cobertura, sube ese número en el mismo cambio.
"""
import os
import sys
from collections import defaultdict

LCOV = "coverage/lcov.info"
MIN_FILE = ".github/coverage_min.txt"


def main() -> int:
    hit = defaultdict(int)
    found = defaultdict(int)
    cur = None
    with open(LCOV, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line.startswith("SF:"):
                cur = os.path.relpath(line[3:]).replace(os.sep, "/")
            elif line.startswith("LF:") and cur:
                found[cur] += int(line[3:])
            elif line.startswith("LH:") and cur:
                hit[cur] += int(line[3:])

    files = [p for p in found if p.startswith("lib/")]
    total_f = sum(found[p] for p in files)
    total_h = sum(hit[p] for p in files)
    pct = 100.0 * total_h / total_f if total_f else 0.0

    all_lib = []
    for root, _, names in os.walk("lib"):
        for n in names:
            if n.endswith(".dart"):
                all_lib.append(os.path.join(root, n).replace(os.sep, "/"))
    untouched = sorted(set(all_lib) - set(files))

    by_dir = defaultdict(lambda: [0, 0])
    for p in files:
        parts = p.split("/")
        d = parts[1] if len(parts) > 2 else "(raíz)"
        by_dir[d][0] += hit[p]
        by_dir[d][1] += found[p]

    out = [
        f"### Cobertura de pruebas: {pct:.1f} %",
        "",
        f"- Líneas cubiertas: {total_h} de {total_f} "
        f"({len(files)} archivos que las pruebas cargan)",
        f"- Archivos de lib/ que ninguna prueba carga: "
        f"{len(untouched)} de {len(all_lib)}",
        "",
        "| Carpeta | Cobertura | Líneas |",
        "| --- | --- | --- |",
    ]
    for d, (h, t) in sorted(by_dir.items(), key=lambda kv: -kv[1][1]):
        out.append(f"| {d} | {100.0 * h / t:.1f} % | {h}/{t} |")
    text = "\n".join(out)
    print(text)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as f:
            f.write(text + "\n")

    try:
        minimum = float(open(MIN_FILE, encoding="utf-8").read().strip())
    except (OSError, ValueError):
        minimum = 0.0
    if pct + 1e-9 < minimum:
        print(f"::error::La cobertura bajó: {pct:.1f} % < {minimum:.1f} %")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

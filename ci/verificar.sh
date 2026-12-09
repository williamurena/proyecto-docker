#!/usr/bin/env bash
set -u
BASE="http://localhost:5000"

# 1. Esperar a que la app responda (maximo ~60 s)
listo=0
for i in $(seq 1 30); do
  if curl -fsS "$BASE/" 2>/dev/null | grep -q '"status":"ok"'; then listo=1; break; fi
  sleep 2
done
[ "$listo" = 1 ] || { echo "FALLO: la app no respondio"; exit 1; }

# 2. Guardar una nota unica
TEXTO="nota-ci-$(date +%Y%m%d%H%M%S)"
POST=$(curl -fsS -X POST "$BASE/notas" -H "Content-Type: application/json" -d "{\"texto\":\"$TEXTO\"}") \
  || { echo "FALLO: el POST no respondio bien"; exit 1; }
echo "$POST" | grep -qF "\"texto\":\"$TEXTO\"" \
  || { echo "FALLO: POST devolvio '$POST' y se esperaba '$TEXTO'"; exit 1; }

# 3. Consultar y comprobar que la nota esta
LISTA=$(curl -fsS "$BASE/notas") || { echo "FALLO: el GET no respondio bien"; exit 1; }
echo "$LISTA" | grep -qF "\"texto\":\"$TEXTO\"" \
  || { echo "FALLO: la nota guardada no aparece en GET /notas"; exit 1; }

echo "OK: nota '$TEXTO' guardada y consultada"
exit 0
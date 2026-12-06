$ErrorActionPreference = 'Stop'
$base = 'http://localhost:5000'

# 1. Esperar a que la app responda (maximo ~60 s)
$listo = $false
for ($i = 1; $i -le 30; $i++) {
  try { $r = Invoke-RestMethod "$base/"; if ($r.status -eq 'ok') { $listo = $true; break } }
  catch { Start-Sleep -Seconds 2 }
}
if (-not $listo) { Write-Host 'FALLO: la app no respondio'; exit 1 }

# 2. Guardar una nota unica
$texto = 'nota-ci-' + (Get-Date -Format 'yyyyMMddHHmmss')
$body = @{ texto = $texto } | ConvertTo-Json
$post = Invoke-RestMethod -Method Post -Uri "$base/notas" -ContentType 'application/json' -Body $body
if ($post.texto -cne $texto) { Write-Host "FALLO: POST devolvio '$($post.texto)' y se esperaba '$texto'"; exit 1 }

# 3. Consultar y comprobar que la nota esta
$lista = Invoke-RestMethod "$base/notas"
$esta = $lista | Where-Object { $_.texto -ceq $texto }
if (-not $esta) { Write-Host 'FALLO: la nota guardada no aparece en GET /notas'; exit 1 }

Write-Host "OK: nota '$texto' guardada y consultada"
exit 0

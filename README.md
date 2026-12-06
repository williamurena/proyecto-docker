# Notas: Flask + PostgreSQL en Docker, con integración continua en Jenkins

API de notas en **dos contenedores comunicados por una red de Docker**, y un pipeline de **Jenkins** que construye el proyecto, ejecuta una operación de ejemplo y falla si el resultado no es el esperado.

| Contenedor | Qué hace | Imagen |
|---|---|---|
| `app` | API Flask (`POST /notas` guarda, `GET /notas` consulta) servida con gunicorn | Propia, construida con `app/Dockerfile` desde `python:3.12-slim` |
| `db` | Base de datos PostgreSQL donde se guardan las notas | Oficial, `postgres:16-alpine` |

La app encuentra a la base de datos **por el nombre del servicio (`db`)**, no por una IP.

```
Cliente --HTTP :5000--> [app (Flask)] --TCP 5432, host "db"--> [db (PostgreSQL)]
                        └───────── red "backend" ─────────┘
                                          └─ volumen pgdata
```

## Estructura del repositorio

```
proyecto-docker/
├── app/
│   ├── app.py              # API Flask
│   ├── requirements.txt    # Dependencias con versión fija
│   ├── Dockerfile          # Imagen de la app
│   └── .dockerignore
├── ci/
│   └── verificar.ps1       # Operación de ejemplo que decide si Jenkins pasa o falla
├── .env.example            # Plantilla de variables (el .env real NO se sube)
├── .gitignore
├── docker-compose.yml      # Dos servicios, red y volumen
├── Jenkinsfile             # Pipeline de Jenkins
└── README.md
```

---

# Parte 1. Levantar el sistema con Docker

## Requisitos

- Docker Desktop con Docker Compose v2 o superior (`docker compose version`).
- Git.

Probado con: Docker Desktop 4.99.0, Docker Engine 29.9.3, Docker Compose v5.7.0, Git 2.46.0 y Windows 10 22H2.

## Puesta en marcha

1. Clona el repositorio:
   ```
   git clone https://github.com/williamurena/proyecto-docker.git
   cd proyecto-docker
   ```
2. Crea tu archivo de credenciales (no se sube a GitHub):
   - Windows CMD: `copy .env.example .env`
   - Linux, macOS o Git Bash: `cp .env.example .env`

   Variables que contiene el `.env`:

   | Variable | Qué es |
   |---|---|
   | `POSTGRES_USER` | Usuario de la base de datos |
   | `POSTGRES_PASSWORD` | Contraseña (cámbiala por una propia) |
   | `POSTGRES_DB` | Nombre de la base de datos |

3. Abre Docker Desktop y espera el indicador **Engine running**.
4. Levanta el sistema:
   ```
   docker compose up --build -d
   ```
5. Verifica el estado:
   ```
   docker compose ps
   ```
   `db` debe estar en *healthy* y `app` en *running*.

## Operación de ejemplo: guardar y consultar una nota

**Guardar**

PowerShell:
```
Invoke-RestMethod -Method Post -Uri http://localhost:5000/notas -ContentType "application/json" -Body '{"texto":"Hola Docker"}'
```
CMD de Windows:
```
curl -X POST http://localhost:5000/notas -H "Content-Type: application/json" -d "{\"texto\":\"Hola Docker\"}"
```
Linux, macOS o Git Bash:
```
curl -X POST http://localhost:5000/notas -H "Content-Type: application/json" -d '{"texto":"Hola Docker"}'
```
Resultado esperado: `{"id":1,"texto":"Hola Docker"}`

**Consultar**
```
curl http://localhost:5000/notas
```
(En PowerShell: `Invoke-RestMethod http://localhost:5000/notas`)

Resultado esperado: `[{"id":1,"texto":"Hola Docker"}]`

## Comprobar la comunicación por nombre de servicio

```
docker compose exec app python -c "import socket; print(socket.gethostbyname('db'))"
```
Debe mostrar una IP interna de la red de Docker.

## Orden de arranque

1. Compose crea la red `backend` y el volumen `pgdata`.
2. Arranca `db`; su *healthcheck* (`pg_isready`) indica cuándo acepta conexiones.
3. Solo cuando `db` está *healthy* arranca `app` (`depends_on` con `condition: service_healthy`).
4. Como segunda defensa, la app reintenta la conexión hasta 10 veces al iniciar.

La base de datos **no publica puertos** al equipo: solo es accesible desde la red interna. El único puerto publicado es el 5000 de la app.

## Apagar

```
docker compose down        # conserva los datos
docker compose down -v     # borra también el volumen
```

## Errores comunes

| Síntoma | Causa | Solución |
|---|---|---|
| `KeyError: 'POSTGRES_USER'` | Falta el archivo `.env` | Copiar `.env.example` a `.env` |
| `error during connect ... docker_engine` | Docker Desktop apagado | Abrirlo y esperar *Engine running* |
| `Invoke-RestMethod` no se reconoce | Se usó CMD en vez de PowerShell | Usar PowerShell, o en CMD usar `curl` con comillas escapadas (`\"`) |
| `curl` falla en PowerShell | `curl` es un alias de otro comando | Usar `Invoke-RestMethod` o `curl.exe` |
| Puerto 5000 ocupado | Otro programa lo usa (en macOS, AirPlay) | Cambiar a `"5001:5000"` en `docker-compose.yml` |
| Cambié la contraseña y no entra | El volumen conserva la anterior | `docker compose down -v` y volver a levantar |

---

# Parte 2. Integración continua con Jenkins

Jenkins obtiene el código de este repositorio, construye la imagen, levanta los dos contenedores, ejecuta la operación de ejemplo (**falla si el resultado no es el esperado**) y retira los contenedores. Se dispara solo al detectar cambios (Poll SCM).

## Requisitos de infraestructura

| Componente | Versión usada | Nota |
|---|---|---|
| Sistema operativo | Windows 10 Home 22H2 (compilación 19045) | Jenkins se instala directamente en el equipo, sin contenedor |
| Jenkins | 2.580.2 LTS | Instalador MSI como servicio de Windows |
| Java | Eclipse Temurin 21 (21.0.13.1, 64 bits) | Las LTS de Jenkins desde la 2.555.1 requieren Java 21 o 25 |
| Docker Desktop | 4.99.0 con backend WSL 2 | Debe estar abierto durante las construcciones |
| Git | 2.46.0 | |
| PowerShell | Windows PowerShell 5.1 | Lo usa `ci/verificar.ps1` |

Recursos del equipo de pruebas: Intel Core i5-5200U (2 núcleos, 4 hilos), 8 GB de RAM y disco con unos 13 GB libres. Recomendado: 8 GB de RAM o más y 10 GB libres o más.

Puertos: **8080** (interfaz de Jenkins) y **5000** (API, durante la verificación). Ambos deben estar libres. Si el 8080 está ocupado, identifica el proceso con:
```
netstat -ano | findstr ":8080"
tasklist /FI "PID eq <PID>"
```
(En este equipo lo usaba el listener de Oracle Database, `TNSLSNR.EXE`; se detuvieron sus servicios y se pasaron a inicio manual.)

## Instalación y configuración (resumen)

1. **Java:** instalar Temurin 21 de 64 bits. Si el equipo tiene otro Java antiguo, no hace falta desinstalarlo: en el instalador de Jenkins se elige manualmente la carpeta del JDK 21.
2. **Jenkins:** descargar el MSI de la versión LTS desde https://www.jenkins.io/download/ y ejecutarlo. Puerto 8080 y carpeta del JDK 21.
3. **Cuenta del servicio:** usar una cuenta de usuario de Windows (con contraseña) y no LocalSystem. Si el instalador responde «Invalid Logon», instalar con LocalSystem y cambiarla después en `services.msc` → Jenkins → Propiedades → *Iniciar sesión* → *Esta cuenta*, dando permisos sobre `C:\ProgramData\Jenkins` y `C:\Program Files\Jenkins`. Comprobar con `sc qc jenkins`.
4. **Asistente inicial:** abrir `http://localhost:8080`, desbloquear con el archivo `initialAdminPassword`, elegir *Install suggested plugins* y crear un usuario administrador propio.
5. **Trabajo:** *Nueva Tarea* → `notas-ci` → tipo **Pipeline** →

   | Campo | Valor |
   |---|---|
   | Definition | Pipeline script from SCM |
   | SCM | Git |
   | Repository URL | `https://github.com/williamurena/proyecto-docker.git` |
   | Credentials | none (el repositorio es público) |
   | Branch Specifier | `*/main` |
   | Script Path | `Jenkinsfile` |

6. Pulsar **Construir ahora** una vez: esa primera ejecución registra el Poll SCM declarado en el `Jenkinsfile` (`H/2 * * * *`, cada ~2 minutos).

> Este `Jenkinsfile` usa `bat` porque Jenkins corre en Windows. En Linux o macOS se reemplaza `bat` por `sh` y el script de verificación por uno equivalente en shell.

## El pipeline

| Etapa | Qué hace |
|---|---|
| 1. Obtener codigo | `checkout scm` descarga el código |
| 2. Preparar entorno | Copia `.env.example` a `.env` (valores de ejemplo, sin secretos) |
| 3. Construir imagen | `docker compose build` |
| 4. Levantar contenedores | `docker compose up -d` (proyecto `notas_ci`) |
| 5. Verificar operacion | Ejecuta `ci/verificar.ps1` |
| Post (siempre) | Muestra `docker compose ps`, archiva `logs_compose.txt` y ejecuta `docker compose down -v --remove-orphans` |

**Cómo se decide si pasa o falla.** `ci/verificar.ps1` guarda una nota única (`nota-ci-` + fecha y hora) y la consulta. Sale con código 1, y por tanto Jenkins marca la construcción como fallida, si: (a) la API no responde tras ~60 s; (b) el POST devuelve un texto distinto al enviado; (c) la nota no aparece en `GET /notas`. Las comparaciones **distinguen mayúsculas** (`-cne` y `-ceq`).

**Etapa fallida y limpieza.** Cada etapa guarda su nombre en la variable `ETAPA`; al fallar, el pipeline imprime `CONSTRUCCION FALLIDA en la etapa: ...`. Los contenedores se retiran siempre, también cuando falla.

## Cómo lanzar una construcción

- **Automática:** `git push` a `main`; en ~2 minutos Jenkins detecta el cambio («Ejecutado porque se detectaron cambios en el repositorio»).
- **Manual:** trabajo `notas-ci` → **Construir ahora**.
- Antes: Docker Desktop abierto y puerto 5000 libre (`docker compose down -v` si hay una ejecución manual del proyecto).
- Resultado: *Console Output* termina en `Finished: SUCCESS` o `Finished: FAILURE`. Cada construcción archiva `logs_compose.txt`.

## Qué hacer si una construcción falla

1. Abrir la construcción → **Console Output** y buscar la línea `FALLO:` y la etapa indicada.
2. Identificar el commit (*Changes* o `git log --oneline`).
3. Corregirlo o deshacerlo (`git revert <hash>`) y hacer `git push`.
4. Esperar la siguiente construcción automática y comprobar que pasa.

| Síntoma | Causa | Solución |
|---|---|---|
| `FALLO: POST devolvio ...` | La API devuelve un texto distinto al enviado | Revisar el último commit y corregirlo |
| `FALLO: la app no respondio` | La app no arrancó o no llegó a la base | Revisar `logs_compose.txt` |
| `error during connect ... docker_engine` | Docker Desktop apagado o cuenta sin acceso a Docker | Abrir Docker Desktop; reiniciar el servicio de Jenkins |
| `port is already allocated` (5000) | Otro proceso o un `docker compose` manual usa el puerto | `docker compose down -v` en la carpeta de desarrollo |
| `Couldn't find any revision to build` | Rama mal escrita | Usar `*/main` en el trabajo |
| `net stop jenkins`: «Error de sistema 5» | CMD sin permisos de administrador | Abrir CMD como administrador |

## Falla provocada (caso real de este proyecto)

| Construcción | Resultado | Commit | Qué ocurrió |
|---|---|---|---|
| #2 y #3 | Verde | `4c2fbf8` | El POST devolvía el texto en mayúsculas (`texto.upper()`), pero la verificación comparaba con `-ne`/`-eq`, que en PowerShell ignoran mayúsculas: **falso positivo** |
| #4 | **Roja** | `29c5f58` | Con `-cne`/`-ceq` la verificación detecta el cambio y falla en la etapa «Verificar operacion» |
| #5 | Verde | `d06d36b` | `git revert` del cambio: el código restaurado pasa |

Lección: una verificación debe probarse con una falla provocada antes de confiar en ella.

## Seguridad y secretos

- El `.env` real está en `.gitignore` y nunca se sube; solo se versiona `.env.example` con valores de ejemplo.
- Jenkins crea el `.env` de cada construcción a partir de `.env.example`; no hay credenciales reales en el repositorio ni en el pipeline.
- Si el proyecto pasara a un entorno real, la contraseña se guardaría en *Credentials* de Jenkins y se inyectaría con *Credentials Binding*.
- No compartir ni subir el archivo `initialAdminPassword` ni los registros del servicio de Jenkins, que contienen la clave inicial de administrador.
- Revisar periódicamente los plugins: el plugin Gradle mostró un aviso de seguridad (XXE) y se actualizó.

## Referencias

- Docker. (s. f.). *Docker Compose*. https://docs.docker.com/compose/
- Docker. (s. f.). *Install Docker Desktop on Windows*. https://docs.docker.com/desktop/setup/install/windows-install/
- Jenkins. (s. f.). *Windows*. https://www.jenkins.io/doc/book/installing/windows/
- Jenkins. (s. f.). *Java support policy*. https://www.jenkins.io/doc/book/platform-information/support-policy-java/

pipeline {
  agent any
  options { disableConcurrentBuilds() }
  triggers { pollSCM('H/2 * * * *') }
  environment { COMPOSE_PROJECT_NAME = 'notas_ci' }
  stages {
    stage('1. Obtener codigo') {
      steps { script { env.ETAPA = 'Obtener codigo' }
              checkout scm }
    }
    stage('2. Preparar entorno') {
      steps { script { env.ETAPA = 'Preparar entorno' }
              bat 'copy /Y .env.example .env' }
    }
    stage('3. Construir imagen') {
      steps { script { env.ETAPA = 'Construir imagen' }
              bat 'docker compose build' }
    }
    stage('4. Levantar contenedores') {
      steps { script { env.ETAPA = 'Levantar contenedores' }
              bat 'docker compose up -d' }
    }
    stage('5. Verificar operacion') {
      steps { script { env.ETAPA = 'Verificar operacion' }
              bat 'powershell -NoProfile -ExecutionPolicy Bypass -File ci/verificar.ps1' }
    }
  }
  post {
    always {
      bat(returnStatus: true, script: 'docker compose ps')
      bat(returnStatus: true, script: 'docker compose logs --no-color > logs_compose.txt 2>&1')
      archiveArtifacts artifacts: 'logs_compose.txt', allowEmptyArchive: true
      bat(returnStatus: true, script: 'docker compose down -v --remove-orphans')
    }
    success { echo 'CONSTRUCCION EXITOSA: la operacion de ejemplo dio el resultado esperado.' }
    failure { echo "CONSTRUCCION FALLIDA en la etapa: ${env.ETAPA}" }
  }
}

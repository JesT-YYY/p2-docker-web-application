pipeline {
    agent any

    options {
        disableConcurrentBuilds()
    }

    triggers {
        pollSCM('H/2 * * * *')
    }

    stages {
        stage('Version') {
            steps {
                script {
                    def sha = sh(script: 'git rev-parse --short=7 HEAD', returnStdout: true).trim()
                    env.VERSION = "b${env.BUILD_NUMBER}-${sha}"
                }
                sh 'sed -i "s/^APP_VERSION=.*/APP_VERSION=${VERSION}/" .env && cat .env'
            }
        }
        stage('Build + check + scan + push') {
            steps {
                sh './scripts/build-push.sh'
            }
        }
        stage('Deploy') {
            steps {
                sh 'docker compose up -d --wait --wait-timeout 60'
            }
        }
        stage('Smoke test') {
            steps {
                sh './scripts/smoke-test.sh'
            }
        }
    }

    post {
        success { echo "OK: deploy ${env.VERSION} แล้ว" }
        failure { echo "FAIL: ${env.VERSION} ไม่ผ่าน ดูว่าพังที่ stage ไหน" }
    }
}

pipeline {
    agent any

    options {
        disableConcurrentBuilds()
        timeout(time: 20, unit: 'MINUTES')
    }

    stages {
        stage('Version') {
            steps {
                script {
                    env.VERSION = sh(script: './scripts/version.sh', returnStdout: true).trim()
                }
                sh 'rm -rf reports && mkdir reports'
                sh 'sed -i "s/^APP_VERSION=.*/APP_VERSION=${VERSION}/" .env && cat .env'
            }
        }
        stage('Build') {
            steps { sh './scripts/build.sh' }
        }
        stage('Scan') {
            steps { sh './scripts/scan.sh' }
        }
        stage('Pretest') {
            steps { sh './scripts/pretest.sh' }
        }
        stage('Push') {
            when { branch 'main' }
            steps { sh './scripts/push.sh' }
        }
        stage('Deploy') {
            when { branch 'main' }
            steps { sh './scripts/deploy.sh' }
        }
    }

    post {
        always {
            archiveArtifacts artifacts: 'reports/*', allowEmptyArchive: true
        }
        success { echo "OK: ${env.VERSION}" }
        failure { echo "FAIL: ${env.VERSION} ดูว่าพังที่ stage ไหน" }
    }
}

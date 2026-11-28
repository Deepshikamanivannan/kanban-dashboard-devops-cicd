pipeline {
    agent any

    stages {

        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Install Dependencies') {
            steps {
                sh 'npm ci --verbose --no-audit --no-fund'
            }
        }

        stage('React Production Build') {
            steps {
                sh 'npm run build'
            }
        }

        stage('Docker Version') {
            steps {
                sh 'docker --version'
            }
        }

        stage('Docker Build') {
            steps {
                sh 'docker build -t kanban-dashboard:latest .'
            }
        }

        stage('Verify Docker Image') {
            steps {
                sh 'docker images kanban-dashboard'
            }
        }
    }

    post {
        success {
            echo 'Jenkins pipeline completed successfully!'
        }

        failure {
            echo 'Jenkins pipeline failed. Check Console Output.'
        }
    }
}

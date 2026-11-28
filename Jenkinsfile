pipeline {
    agent any

    stages {

        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Docker Version') {
            steps {
                sh 'docker --version'
            }
        }

        stage('Build React Docker Image') {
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

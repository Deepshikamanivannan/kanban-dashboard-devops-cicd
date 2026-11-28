pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
    }

    environment {
        DOCKERHUB_REPO = 'deepshikamanivannan/kanban-dashboard'
        APP_HOST = '172.31.10.8'
        APP_PORT = '8080'
        CONTAINER_NAME = 'kanban-app'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
                script {
                    env.GIT_SHA = sh(
                        script: 'git rev-parse --short=7 HEAD',
                        returnStdout: true
                    ).trim()

                    env.IMAGE_TAG = "${BUILD_NUMBER}-${env.GIT_SHA}"
                    env.IMAGE_NAME = "${DOCKERHUB_REPO}:${IMAGE_TAG}"
                }
            }
        }

        stage('Build Docker Image') {
            steps {
                sh 'docker build -t "$IMAGE_NAME" .'
            }
        }

        stage('Verify Image') {
            steps {
                sh 'docker image inspect "$IMAGE_NAME" >/dev/null'
            }
        }

        stage('Push to Docker Hub') {
            steps {
                withCredentials([usernamePassword(
                    credentialsId: 'dockerhub-creds',
                    usernameVariable: 'DOCKER_USER',
                    passwordVariable: 'DOCKER_PASS'
                )]) {
                    sh '''
                        set +x
                        echo "$DOCKER_PASS" | docker login \
                          -u "$DOCKER_USER" --password-stdin
                        docker push "$IMAGE_NAME"
                        docker logout
                    '''
                }
            }
        }

        stage('Deploy to Application EC2') {
            steps {
                withCredentials([sshUserPrivateKey(
                    credentialsId: 'app-ec2-ssh',
                    keyFileVariable: 'SSH_KEY',
                    usernameVariable: 'SSH_USER'
                )]) {
                    sh '''
                        set -eu

                        ssh -i "$SSH_KEY" \
                          -o StrictHostKeyChecking=yes \
                          "$SSH_USER@$APP_HOST" \
                          "docker pull '$IMAGE_NAME'"

                        ssh -i "$SSH_KEY" \
                          -o StrictHostKeyChecking=yes \
                          "$SSH_USER@$APP_HOST" \
                          "docker rm -f '${CONTAINER_NAME}-candidate' 2>/dev/null || true; docker run -d --name '${CONTAINER_NAME}-candidate' -p ${APP_PORT}:8080 '$IMAGE_NAME'"
                    '''
                }
            }
        }

        stage('Health Check and Promote') {
            steps {
                script {
                    try {
                        sh '''
                            for i in $(seq 1 12); do
                              if curl -fsS "http://${APP_HOST}:${APP_PORT}/" >/dev/null; then
                                exit 0
                              fi
                              sleep 5
                            done
                            echo "Application health check failed"
                            exit 1
                        '''

                        withCredentials([sshUserPrivateKey(
                            credentialsId: 'app-ec2-ssh',
                            keyFileVariable: 'SSH_KEY',
                            usernameVariable: 'SSH_USER'
                        )]) {
                            sh '''
                                ssh -i "$SSH_KEY" \
                                  -o StrictHostKeyChecking=yes \
                                  "$SSH_USER@$APP_HOST" \
                                  "docker rm -f '$CONTAINER_NAME' 2>/dev/null || true; docker rename '${CONTAINER_NAME}-candidate' '$CONTAINER_NAME'"
                            '''
                        }
                    } catch (err) {
                        echo 'Health check or promotion failed. Starting rollback.'

                        withCredentials([sshUserPrivateKey(
                            credentialsId: 'app-ec2-ssh',
                            keyFileVariable: 'SSH_KEY',
                            usernameVariable: 'SSH_USER'
                        )]) {
                            sh '''
                                ssh -i "$SSH_KEY" \
                                  -o StrictHostKeyChecking=yes \
                                  "$SSH_USER@$APP_HOST" \
                                  "docker rm -f '${CONTAINER_NAME}-candidate' 2>/dev/null || true"
                            '''
                        }

                        throw err
                    }
                }
            }
        }
    }

    post {
        success {
            echo "Deployment successful: ${DOCKERHUB_REPO}:${IMAGE_TAG}"
        }
        failure {
            echo 'Pipeline failed. Check the failed stage and deployment logs.'
        }
        always {
            sh 'docker image prune -f || true'
        }
    }
}

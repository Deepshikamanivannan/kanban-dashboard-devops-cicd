pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
    }

    environment {
        DOCKERHUB_REPO = 'deepshikamanivannan/kanban-dashboard'
        APP_HOST = '172.31.5.86'
        APP_PORT = '8080'
        TEST_PORT = '8081'
        CONTAINER_NAME = 'kanban-app'
        CANDIDATE_NAME = 'kanban-app-candidate'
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

        stage('Deploy Candidate') {
            steps {
                withCredentials([sshUserPrivateKey(
                    credentialsId: 'app-ec2-ssh',
                    keyFileVariable: 'SSH_KEY',
                    usernameVariable: 'SSH_USER'
                )]) {
                    sh '''
                        set -eu

                        ssh -i "$SSH_KEY" "$SSH_USER@$APP_HOST" \
                          "docker pull '$IMAGE_NAME'"

                        ssh -i "$SSH_KEY" "$SSH_USER@$APP_HOST" \
                          "docker rm -f '$CANDIDATE_NAME' 2>/dev/null || true; docker run -d --name '$CANDIDATE_NAME' -p ${TEST_PORT}:8080 '$IMAGE_NAME'"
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
                              if curl -fsS "http://${APP_HOST}:${TEST_PORT}/" >/dev/null; then
                                echo "Candidate health check passed"
                                exit 0
                              fi
                              sleep 5
                            done
                            echo "Candidate health check failed"
                            exit 1
                        '''

                        withCredentials([sshUserPrivateKey(
                            credentialsId: 'app-ec2-ssh',
                            keyFileVariable: 'SSH_KEY',
                            usernameVariable: 'SSH_USER'
                        )]) {
                            sh '''
                                ssh -i "$SSH_KEY" "$SSH_USER@$APP_HOST" \
                                  "docker rm -f '$CONTAINER_NAME' 2>/dev/null || true; docker stop '$CANDIDATE_NAME'; docker rename '$CANDIDATE_NAME' '$CONTAINER_NAME'; docker rm -f kanban-app-previous 2>/dev/null || true; docker run -d --name kanban-app-previous -p 8082:8080 \$(docker inspect -f '{{.Config.Image}}' '$CONTAINER_NAME' 2>/dev/null || echo '')"
                            '''
                        }
                    } catch (err) {
                        echo 'Candidate failed. Removing candidate; existing app is retained.'
                        withCredentials([sshUserPrivateKey(
                            credentialsId: 'app-ec2-ssh',
                            keyFileVariable: 'SSH_KEY',
                            usernameVariable: 'SSH_USER'
                        )]) {
                            sh '''
                                ssh -i "$SSH_KEY" "$SSH_USER@$APP_HOST" \
                                  "docker rm -f '$CANDIDATE_NAME' 2>/dev/null || true"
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
            echo "Deployment successful: ${IMAGE_NAME}"
        }
        failure {
            echo 'Pipeline failed. Check the failed stage and deployment logs.'
        }
    }
}

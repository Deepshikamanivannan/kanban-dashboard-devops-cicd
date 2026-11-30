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
        PREVIOUS_NAME = 'kanban-app-previous'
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
                        set -eu
                        set +x
                        trap 'docker logout >/dev/null 2>&1 || true' EXIT

                        echo "$DOCKER_PASS" | docker login \
                          -u "$DOCKER_USER" --password-stdin

                        docker push "$IMAGE_NAME"
                    '''
                }
            }
        }

        stage('Deploy and Verify') {
            steps {
                withCredentials([sshUserPrivateKey(
                    credentialsId: 'app-ec2-ssh',
                    keyFileVariable: 'SSH_KEY',
                    usernameVariable: 'SSH_USER'
                )]) {
                    sh '''
                        set -eu

                        ssh -i "$SSH_KEY" \
                          -o BatchMode=yes \
                          -o StrictHostKeyChecking=yes \
                          "$SSH_USER@$APP_HOST" \
                          "APP_IMAGE='$IMAGE_NAME' \
                           APP_PORT='$APP_PORT' \
                           TEST_PORT='$TEST_PORT' \
                           CONTAINER_NAME='$CONTAINER_NAME' \
                           CANDIDATE_NAME='$CANDIDATE_NAME' \
                           PREVIOUS_NAME='$PREVIOUS_NAME' bash -s" <<'REMOTE'

                        set -eu

                        echo "Pulling new image..."
                        docker pull "$APP_IMAGE"

                        echo "Starting candidate on port $TEST_PORT..."
                        docker rm -f "$CANDIDATE_NAME" 2>/dev/null || true

                        docker run -d \
                          --name "$CANDIDATE_NAME" \
                          -p "127.0.0.1:${TEST_PORT}:8080" \
                          "$APP_IMAGE"

                        echo "Checking candidate health..."
                        CANDIDATE_OK=0

                        for i in $(seq 1 12); do
                            if docker exec "$CANDIDATE_NAME" \
                              wget -q -O /dev/null \
                              http://127.0.0.1:8080/; then
                                CANDIDATE_OK=1
                                break
                            fi
                            sleep 5
                        done

                        if [ "$CANDIDATE_OK" -ne 1 ]; then
                            echo "Candidate health check failed."
                            docker rm -f "$CANDIDATE_NAME" || true
                            exit 1
                        fi

                        echo "Candidate health check passed."

                        HAD_PREVIOUS=0

                        if docker container inspect "$CONTAINER_NAME" >/dev/null 2>&1; then
                            echo "Preserving existing application..."

                            docker rm -f "$PREVIOUS_NAME" 2>/dev/null || true
                            docker stop "$CONTAINER_NAME"
                            docker rename "$CONTAINER_NAME" "$PREVIOUS_NAME"
                            HAD_PREVIOUS=1
                        fi

                        echo "Promoting new application..."

                        docker rm -f "$CANDIDATE_NAME"

                        if ! docker run -d \
                          --name "$CONTAINER_NAME" \
                          -p "${APP_PORT}:8080" \
                          "$APP_IMAGE"; then

                            echo "New application failed to start."

                            if [ "$HAD_PREVIOUS" -eq 1 ]; then
                                docker rename "$PREVIOUS_NAME" "$CONTAINER_NAME"
                                docker start "$CONTAINER_NAME"
                                echo "Previous application restored."
                            fi

                            exit 1
                        fi

                        echo "Checking promoted application..."
                        PROMOTION_OK=0

                        for i in $(seq 1 12); do
                            if docker exec "$CONTAINER_NAME" \
                              wget -q -O /dev/null \
                              http://127.0.0.1:8080/; then
                                PROMOTION_OK=1
                                break
                            fi
                            sleep 5
                        done

                        if [ "$PROMOTION_OK" -ne 1 ]; then
                            echo "Promotion health check failed."
                            docker rm -f "$CONTAINER_NAME" || true

                            if [ "$HAD_PREVIOUS" -eq 1 ]; then
                                docker rename "$PREVIOUS_NAME" "$CONTAINER_NAME"
                                docker start "$CONTAINER_NAME"
                                echo "Rollback successful."
                            fi

                            exit 1
                        fi

                        echo "Deployment successful!"
                        echo "Active image: $APP_IMAGE"

                        REMOTE
                    '''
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

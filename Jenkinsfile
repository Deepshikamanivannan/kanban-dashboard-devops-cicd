pipeline {
    agent any

    environment {
        DOCKERHUB_REPO = 'deepshikamanivannan/kanban-dashboard'

        APP_HOST = '172.31.5.86'
        APP_USER = 'ubuntu'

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

                    env.IMAGE_TAG = "${BUILD_NUMBER}-${GIT_SHA}"
                    env.IMAGE_NAME = "${DOCKERHUB_REPO}:${IMAGE_TAG}"
                }

                echo "Building image: ${IMAGE_NAME}"
            }
        }

        stage('Docker Build') {
            steps {
                sh '''
                    set -e

                    docker build -t "$IMAGE_NAME" .

                    docker image inspect "$IMAGE_NAME" > /dev/null

                    echo "Docker image build successful"
                '''
            }
        }

        stage('Docker Hub Push') {
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'dockerhub-creds',
                        usernameVariable: 'DOCKERHUB_USER',
                        passwordVariable: 'DOCKERHUB_TOKEN'
                    )
                ]) {
                    sh '''
                        set -e

                        echo "$DOCKERHUB_TOKEN" | docker login \
                            -u "$DOCKERHUB_USER" \
                            --password-stdin

                        docker push "$IMAGE_NAME"

                        docker logout
                    '''
                }
            }
        }

        stage('Deploy to Application EC2') {
            steps {
                sshagent(credentials: ['app-ec2-ssh']) {
                    sh '''
                        set -e

                        ssh -o BatchMode=yes \
                            -o StrictHostKeyChecking=yes \
                            "$APP_USER@$APP_HOST" \
                            "APP_IMAGE='$IMAGE_NAME' \
                             APP_PORT='$APP_PORT' \
                             TEST_PORT='$TEST_PORT' \
                             CONTAINER_NAME='$CONTAINER_NAME' \
                             CANDIDATE_NAME='$CANDIDATE_NAME' \
                             PREVIOUS_NAME='$PREVIOUS_NAME' bash -s" <<'REMOTE'

set -eu

echo "Pulling Docker image..."
docker pull "$APP_IMAGE"

echo "Removing old candidate if present..."
docker rm -f "$CANDIDATE_NAME" >/dev/null 2>&1 || true

echo "Starting candidate container..."
docker run -d \
    --name "$CANDIDATE_NAME" \
    -p "127.0.0.1:$TEST_PORT:8080" \
    "$APP_IMAGE"

echo "Checking candidate health..."

CANDIDATE_HEALTHY=false

for attempt in $(seq 1 10); do
    if docker exec "$CANDIDATE_NAME" \
        wget -q -O /dev/null http://127.0.0.1:8080/; then
        CANDIDATE_HEALTHY=true
        break
    fi

    sleep 3
done

if [ "$CANDIDATE_HEALTHY" != "true" ]; then
    echo "Candidate health check failed"
    docker rm -f "$CANDIDATE_NAME" || true
    exit 1
fi

echo "Candidate health check passed"

echo "Preparing production deployment..."

docker rm -f "$PREVIOUS_NAME" >/dev/null 2>&1 || true

if docker container inspect "$CONTAINER_NAME" >/dev/null 2>&1; then
    docker stop "$CONTAINER_NAME"
    docker rename "$CONTAINER_NAME" "$PREVIOUS_NAME"
    echo "Previous application saved"
fi

docker rm -f "$CANDIDATE_NAME" >/dev/null 2>&1 || true

echo "Starting new production container..."

if ! docker run -d \
    --restart unless-stopped \
    --name "$CONTAINER_NAME" \
    -p "$APP_PORT:8080" \
    "$APP_IMAGE"; then

    echo "New container failed to start"

    if docker container inspect "$PREVIOUS_NAME" >/dev/null 2>&1; then
        docker rename "$PREVIOUS_NAME" "$CONTAINER_NAME"
        docker start "$CONTAINER_NAME"
        echo "Previous application restored"
    fi

    exit 1
fi

echo "Checking production health..."

PRODUCTION_HEALTHY=false

for attempt in $(seq 1 10); do
    if docker exec "$CONTAINER_NAME" \
        wget -q -O /dev/null http://127.0.0.1:8080/; then
        PRODUCTION_HEALTHY=true
        break
    fi

    sleep 3
done

if [ "$PRODUCTION_HEALTHY" != "true" ]; then
    echo "Production health check failed"

    docker rm -f "$CONTAINER_NAME" || true

    if docker container inspect "$PREVIOUS_NAME" >/dev/null 2>&1; then
        docker rename "$PREVIOUS_NAME" "$CONTAINER_NAME"
        docker start "$CONTAINER_NAME"
        echo "Rollback successful: previous application restored"
    else
        echo "No previous application available for rollback"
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
            echo 'CI/CD pipeline completed successfully!'
        }

        failure {
            echo 'CI/CD pipeline failed. Check the failed stage in console output.'
        }

        always {
            echo 'Pipeline execution completed.'
        }
    }
}

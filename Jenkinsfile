pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '10'))
        skipDefaultCheckout()
        timeout(time: 15, unit: 'MINUTES')
    }

    environment {
        IMAGE_NAME = 'foodexpress'
        NODE_IMAGE = 'node:22-bookworm-slim'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Environment Verification') {
            steps {
                sh '''
                    whoami
                    git --version
                    docker --version
                    docker compose version
                    docker run --rm "$NODE_IMAGE" node --version
                    docker run --rm "$NODE_IMAGE" npm --version
                '''
            }
        }

        stage('Code Validation') {
            steps {
                sh '''
                    docker run --rm \
                      --user "$(id -u):$(id -g)" \
                      -v "$WORKSPACE:/app" \
                      -w /app \
                      "$NODE_IMAGE" \
                      sh -c 'node --check server.js && node --check public/app.js'
                '''
            }
        }

        stage('Install Dependencies') {
            steps {
                sh '''
                    docker run --rm \
                      --user "$(id -u):$(id -g)" \
                      -e npm_config_cache=/tmp/npm-cache \
                      -v "$WORKSPACE:/app" \
                      -w /app \
                      "$NODE_IMAGE" \
                      npm ci --no-audit --no-fund
                '''
            }
        }

        stage('Security Audit') {
            steps {
                sh '''
                    docker run --rm \
                      --user "$(id -u):$(id -g)" \
                      -e npm_config_cache=/tmp/npm-cache \
                      -v "$WORKSPACE:/app" \
                      -w /app \
                      "$NODE_IMAGE" \
                      npm audit --omit=dev --audit-level=high
                '''
            }
        }

        stage('Docker Build') {
            steps {
                sh '''
                    docker build \
                      -t "$IMAGE_NAME:$BUILD_NUMBER" .
                '''
            }
        }

        stage('Image Validation') {
            steps {
                sh '''
                    docker image inspect \
                      "$IMAGE_NAME:$BUILD_NUMBER" >/dev/null

                    docker run --rm \
                      --entrypoint node \
                      "$IMAGE_NAME:$BUILD_NUMBER" \
                      --check server.js
                '''
            }
        }

        stage('Runtime Smoke Test') {
            steps {
                sh '''
                    bash ops/ci-smoke-test.sh \
                      "$IMAGE_NAME:$BUILD_NUMBER"
                '''
            }
        }
    }

    post {
        success {
            echo 'FoodExpress CI pipeline completed successfully.'
        }

        failure {
            echo 'Pipeline failed. Review the console output.'
        }

        always {
            echo "Build number: ${BUILD_NUMBER}"
        }
    }
}

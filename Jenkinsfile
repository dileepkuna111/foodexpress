pipeline {
  agent any
  options { timestamps(); disableConcurrentBuilds() }
  environment {
    IMAGE = 'foodexpress'
    NEXUS_REGISTRY = 'localhost:8082'
  }
  stages {
    stage('Checkout') {
      steps { git branch: 'main', url: 'https://github.com/dileepkuna111/foodexpress.git' }
    }
    stage('Validate') {
      steps {
        sh 'node --check server.js && node --check public/app.js'
        sh 'npm install --package-lock-only --ignore-scripts --no-audit --no-fund && npm ci --no-audit --no-fund'
        sh 'npm audit --omit=dev --audit-level=high'
      }
    }
    stage('SonarQube') {
      steps {
        withSonarQubeEnv('SonarQube') {
          sh 'sonar-scanner -Dsonar.projectKey=foodexpress -Dsonar.sources=server.js,public -Dsonar.exclusions="**/node_modules/**"'
        }
      }
    }
    stage('Docker Build') {
      steps { sh 'docker build -t foodexpress:${BUILD_NUMBER} .' }
    }
    stage('Image Smoke Test') {
      steps {
        sh '''
          docker image inspect foodexpress:${BUILD_NUMBER} >/dev/null
          docker run --rm --entrypoint=node foodexpress:${BUILD_NUMBER} --check server.js
        '''
      }
    }
    stage('Push Nexus') {
      steps {
        withCredentials([usernamePassword(credentialsId: 'nexus-docker', usernameVariable: 'NEXUS_USER', passwordVariable: 'NEXUS_PASS')]) {
          sh '''
            set +x
            echo "$NEXUS_PASS" | docker login "$NEXUS_REGISTRY" -u "$NEXUS_USER" --password-stdin
            docker tag foodexpress:${BUILD_NUMBER} "$NEXUS_REGISTRY/foodexpress:${BUILD_NUMBER}"
            docker push "$NEXUS_REGISTRY/foodexpress:${BUILD_NUMBER}"
            docker logout "$NEXUS_REGISTRY"
          '''
        }
      }
    }
  }
}

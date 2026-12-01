pipeline {
    agent any

    triggers {
        githubPush()
        pollSCM('H/5 * * * *')
    }

    parameters {
        choice(name: 'ACTION', choices: ['deploy', 'rollback'], description: 'Deploy current commit or rollback EC2 to previous tag')
        string(name: 'ROLLBACK_TAG', defaultValue: '', description: 'Optional ECR tag for rollback (leave empty to use .previous_tag on EC2)')
    }

    environment {
        AWS_REGION      = 'ap-south-1'
        PROJECT_NAME    = 'microservices-cicd'
        SERVICES        = 'user-service product-service order-service'
        REMOTE_APP_DIR  = '/opt/microservices'
    }

    options {
        timestamps()
        buildDiscarder(logRotator(numToKeepStr: '15'))
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
                script {
                    env.GIT_SHORT_SHA = sh(script: 'git rev-parse --short HEAD', returnStdout: true).trim()
                    env.IMAGE_TAG     = "v${env.BUILD_NUMBER}-${env.GIT_SHORT_SHA}"
                    echo "Checked out commit ${env.GIT_SHORT_SHA}; release tag = ${env.IMAGE_TAG}"
                }
            }
        }

        stage('Validate') {
            when { expression { params.ACTION == 'deploy' } }
            steps {
                sh '''
                    set -e
                    echo "Validating Docker Compose configurations..."
                    docker compose -f docker-compose.yml config --quiet
                    ECR_REGISTRY=placeholder.dkr.ecr.ap-south-1.amazonaws.com IMAGE_TAG=validate docker compose -f docker-compose.prod.yml config --quiet

                    echo "Validating Python syntax across all three microservices..."
                    python3 -m py_compile user-service/app.py product-service/app.py order-service/app.py

                    echo "Validating Nginx configuration..."
                    docker run --rm -v "$PWD/nginx/nginx.conf:/etc/nginx/conf.d/default.conf:ro" nginx:1.27-alpine nginx -t
                '''
            }
        }

        stage('Build') {
            when { expression { params.ACTION == 'deploy' } }
            steps {
                sh '''
                    set -e
                    docker build --build-arg SERVICE_NAME=user-service    --build-arg HEALTH_PATH=/users    -t ${PROJECT_NAME}-user-service:${IMAGE_TAG} .
                    docker build --build-arg SERVICE_NAME=product-service --build-arg HEALTH_PATH=/products -t ${PROJECT_NAME}-product-service:${IMAGE_TAG} .
                    docker build --build-arg SERVICE_NAME=order-service   --build-arg HEALTH_PATH=/orders   -t ${PROJECT_NAME}-order-service:${IMAGE_TAG} .
                '''
            }
        }

        stage('Tag') {
            when { expression { params.ACTION == 'deploy' } }
            steps {
                withCredentials([[
                    $class: 'AmazonWebServicesCredentialsBinding',
                    credentialsId: 'aws-credentials',
                    accessKeyVariable: 'AWS_ACCESS_KEY_ID',
                    secretKeyVariable: 'AWS_SECRET_ACCESS_KEY'
                ]]) {
                    script {
                        env.AWS_ACCOUNT_ID = sh(script: 'aws sts get-caller-identity --query Account --output text', returnStdout: true).trim()
                        env.ECR_REGISTRY   = "${env.AWS_ACCOUNT_ID}.dkr.ecr.${env.AWS_REGION}.amazonaws.com"
                        sh '''
                            set -e
                            for svc in ${SERVICES}; do
                                docker tag ${PROJECT_NAME}-${svc}:${IMAGE_TAG} ${ECR_REGISTRY}/${PROJECT_NAME}-${svc}:${IMAGE_TAG}
                                docker tag ${PROJECT_NAME}-${svc}:${IMAGE_TAG} ${ECR_REGISTRY}/${PROJECT_NAME}-${svc}:latest
                            done
                        '''
                    }
                }
            }
        }

        stage('Test') {
            when { expression { params.ACTION == 'deploy' } }
            steps {
                sh '''
                    set -e
                    echo "Running unit tests inside built service containers..."
                    docker run --rm ${PROJECT_NAME}-user-service:${IMAGE_TAG} python test-app.py
                    docker run --rm ${PROJECT_NAME}-product-service:${IMAGE_TAG} python test-app.py
                    docker run --rm ${PROJECT_NAME}-order-service:${IMAGE_TAG} python -c "from app import app; c=app.test_client(); r=c.get('/orders'); assert r.status_code==200, r.status_code; print('order-service smoke test OK')"
                '''
            }
        }

        stage('Push to ECR') {
            when { expression { params.ACTION == 'deploy' } }
            steps {
                withCredentials([[
                    $class: 'AmazonWebServicesCredentialsBinding',
                    credentialsId: 'aws-credentials',
                    accessKeyVariable: 'AWS_ACCESS_KEY_ID',
                    secretKeyVariable: 'AWS_SECRET_ACCESS_KEY'
                ]]) {
                    sh '''
                        set -e
                        aws ecr get-login-password --region ${AWS_REGION} | docker login --username AWS --password-stdin ${ECR_REGISTRY}
                        for svc in ${SERVICES}; do
                            docker push ${ECR_REGISTRY}/${PROJECT_NAME}-${svc}:${IMAGE_TAG}
                            docker push ${ECR_REGISTRY}/${PROJECT_NAME}-${svc}:latest
                        done
                    '''
                }
            }
        }

        stage('Deploy to EC2') {
            steps {
                withCredentials([
                    sshUserPrivateKey(credentialsId: 'ec2-ssh-key', keyFileVariable: 'SSH_KEY', usernameVariable: 'EC2_USER'),
                    string(credentialsId: 'ec2-host', variable: 'EC2_HOST'),
                    string(credentialsId: 'ecr-registry', variable: 'CRED_ECR_REGISTRY')
                ]) {
                    script {
                        def targetRegistry = env.ECR_REGISTRY ?: env.CRED_ECR_REGISTRY
                        if (params.ACTION == 'deploy') {
                            sh """
                                set -e
                                chmod 600 "\${SSH_KEY}"
                                scp -o StrictHostKeyChecking=no -i "\${SSH_KEY}" docker-compose.prod.yml \${EC2_USER}@\${EC2_HOST}:${REMOTE_APP_DIR}/
                                scp -o StrictHostKeyChecking=no -i "\${SSH_KEY}" -r nginx monitoring scripts \${EC2_USER}@\${EC2_HOST}:${REMOTE_APP_DIR}/
                                ssh -o StrictHostKeyChecking=no -i "\${SSH_KEY}" \${EC2_USER}@\${EC2_HOST} "chmod +x ${REMOTE_APP_DIR}/scripts/*.sh && ${REMOTE_APP_DIR}/scripts/deploy.sh '${targetRegistry}' '${IMAGE_TAG}' '${AWS_REGION}'"
                            """
                        } else {
                            sh """
                                set -e
                                chmod 600 "\${SSH_KEY}"
                                ssh -o StrictHostKeyChecking=no -i "\${SSH_KEY}" \${EC2_USER}@\${EC2_HOST} "${REMOTE_APP_DIR}/scripts/rollback.sh '${targetRegistry}' '${AWS_REGION}' '${params.ROLLBACK_TAG}'"
                            """
                        }
                    }
                }
            }
        }

        stage('Verify') {
            steps {
                withCredentials([
                    sshUserPrivateKey(credentialsId: 'ec2-ssh-key', keyFileVariable: 'SSH_KEY', usernameVariable: 'EC2_USER'),
                    string(credentialsId: 'ec2-host', variable: 'EC2_HOST')
                ]) {
                    sh '''
                        set -e
                        sleep 5
                        for path in /health /users /products /orders; do
                            code=$(curl -s -o /dev/null -w "%{http_code}" "http://${EC2_HOST}${path}")
                            echo "GET http://${EC2_HOST}${path} -> HTTP ${code}"
                            [ "$code" = "200" ]
                        done
                        ssh -o StrictHostKeyChecking=no -i "${SSH_KEY}" ${EC2_USER}@${EC2_HOST} "cd ${REMOTE_APP_DIR} && docker compose -f docker-compose.prod.yml ps"
                    '''
                }
            }
        }
    }

    post {
        failure {
            echo "Pipeline failed! Collecting container diagnostics if EC2 is reachable..."
            catchError(buildResult: 'FAILURE', stageResult: 'FAILURE') {
                withCredentials([
                    sshUserPrivateKey(credentialsId: 'ec2-ssh-key', keyFileVariable: 'SSH_KEY', usernameVariable: 'EC2_USER'),
                    string(credentialsId: 'ec2-host', variable: 'EC2_HOST')
                ]) {
                    sh '''
                        chmod 600 "${SSH_KEY}"
                        ssh -o StrictHostKeyChecking=no -i "${SSH_KEY}" ${EC2_USER}@${EC2_HOST} "cd ${REMOTE_APP_DIR} && docker compose -f docker-compose.prod.yml ps && docker compose -f docker-compose.prod.yml logs --tail=40"
                    '''
                }
            }
        }
        success {
            echo "Pipeline succeeded! Microservices deployed and verified."
        }
        always {
            cleanWs()
        }
    }
}

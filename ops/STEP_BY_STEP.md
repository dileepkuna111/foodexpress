# FoodExpress: step-by-step DevOps lab (December 2026)

## Intended architecture and budget

GitHub -> GitLab -> GitLab CI validation -> Jenkins CI -> SonarQube code analysis -> Docker image -> Nexus repository -> k3s Kubernetes on AWS EC2 -> MySQL.

One AWS EC2 server for k3s app; a laptop/desktop with >=12-16GB RAM for Jenkins, SonarQube, Nexus; local MySQL is only suitable for local builds. If you do not have a large workstation, rent a larger EC2 for a few HOURS for CI tools, terminate it after, and use a t3.small for the deployed app and database. AWS RDS and EKS are not included to stay within $20. A test-only MySQL instance could run on the EC2 host using Docker with persistent volume and private network, but this is not production grade.

## 0. Local prerequisites

Git, Node.js 22, MySQL, Docker, AWS CLI, Terraform CLI, an EC2 key pair. Install Jenkins and scanners locally separately. Configure `aws configure sso` with IAM identity if possible. Make an AWS $20 monthly budget alert at 50% and 80%, and inspect EC2/RDS/VPC costs daily. Costs are not capped by budgets.

## 1. Git

```
git clone https://github.com/dileepkuna111/foodexpress.git
cd foodexpress
git branch --show-current
git status
# Copy the provided DevOps overlay files into this directory, then:
git add Dockerfile .dockerignore .gitignore .gitlab-ci.yml Jenkinsfile terraform k8s ops
git commit -m "Add DevOps learning pipeline, Docker, Terraform and Kubernetes"
git push origin main
```

If HTTPS push asks for password, use GitHub credential manager or a fine-grained GitHub token. GitLab: create blank project, no README; then:

```
git remote add gitlab https://gitlab.com/YOUR_NAMESPACE/foodexpress.git
git push -u gitlab main
```

Subsequent changes: `git push origin main && git push gitlab main`. This is explicit dual-push, NOT automatic mirroring.

## 2. Local test

```
node -v
npm install --package-lock-only
npm ci
cp .env.example .env
# Set local DB_USER/DB_PASSWORD/JWT_SECRET in .env and initialize schema.sql
node --check server.js
npm start
curl http://localhost:3000/health
```

A database must be available; local MySQL works for local development. `/health` returns 500 if DB isn't reachable.

## 3. Docker, first locally

```
docker build -t foodexpress:lab .
docker run --rm -p 3000:3000 --env-file .env --add-host=host.docker.internal:host-gateway foodexpress:lab
```

Use `DB_HOST=host.docker.internal` in a special `.env.docker` copy if connecting to MySQL on your local Linux/Docker Desktop host. Ensure your MySQL listens to that interface and user grants permit it; never publish TCP 3306 publicly. Prefer Docker Compose with a private MySQL container for reproducibility.

## 4. AWS Terraform (one EC2)

In AWS console create EC2 key pair named `foodexpress-key`. Configure IAM access through AWS SSO; `aws sts get-caller-identity`. Determine your public IPv4: `curl -4 https://checkip.amazonaws.com`.

```
cd terraform
cp terraform.tfvars.example terraform.tfvars
# Edit SSH key name and my_ip_cidr to YOUR current public IPv4 /32.
terraform init
terraform fmt -check
terraform validate
terraform plan
terraform apply
terraform output -raw public_ip
```

No RDS, EKS, NAT gateway or load balancer is created. Expect EC2/EBS/public IPv4 costs. Default VPC must exist; otherwise initialize a VPC or adapt module. This is for a controlled lab; SSH restricted /32, HTTP open for demo only.

## 5. EC2 install k3s and Docker

```
ssh -i ~/.ssh/foodexpress-key.pem ubuntu@EC2_PUBLIC_IP
sudo apt-get update
sudo apt-get install -y curl git ca-certificates
curl -sfL https://get.k3s.io | sudo sh -
sudo k3s kubectl get nodes
```

For Docker installation, follow official Docker apt repository instructions at https://docs.docker.com/engine/install/ubuntu/ . Docker is not required on k3s if you build image locally and import into its embedded containerd. The app requires MySQL reachable from EC2, not from laptop localhost.

## 6. Database: cheap tutorial choice

Demo only: install MySQL on the EC2 host or run it as a local Docker container with persistent disk; grant access ONLY from the Kubernetes workload, never 0.0.0.0/0. If cost permits, prefer private RDS (extra money). For simplest standalone tutorial, MySQL host on the same EC2:

```
sudo apt-get install -y mysql-server
sudo systemctl enable --now mysql
sudo mysql -e "CREATE DATABASE IF NOT EXISTS foodexpress CHARACTER SET utf8mb4;"
# Replace the sample password in interactive SQL with your own and restrict network access.
```

To make MySQL reachable from Kubernetes pod, use node private IP rather than 127.0.0.1. Update MySQL bind-address to host private IP, and grant an application user for the specific pod CIDR or host network as appropriate. DO NOT expose 3306 via the EC2 security group. Test with mysql CLI first. For an easier lab, use k8s MySQL StatefulSet with PVC instead, and set DB_HOST=mysql (service); however, do not confuse this with highly available storage.

## 7. Import Docker image to Kubernetes

On laptop:
```
docker build -t foodexpress:lab .
docker save foodexpress:lab -o foodexpress-image.tar
scp -i ~/.ssh/foodexpress-key.pem foodexpress-image.tar ubuntu@EC2_PUBLIC_IP:/tmp/
```

On server, after cloning repo:
```
git clone https://github.com/dileepkuna111/foodexpress.git
cd foodexpress
sudo k3s ctr images import /tmp/foodexpress-image.tar
sudo k3s kubectl create namespace foodexpress
# Create /home/ubuntu/.env.k8s containing DB_HOST, DB_PORT, DB_USER, DB_PASSWORD, DB_NAME, JWT_SECRET, PORT.
sudo k3s kubectl -n foodexpress create secret generic foodexpress-env --from-env-file=/home/ubuntu/.env.k8s
sudo k3s kubectl apply -f k8s/deployment.yaml
sudo k3s kubectl -n foodexpress get pods
sudo k3s kubectl -n foodexpress rollout status deployment/foodexpress
sudo k3s kubectl -n foodexpress logs deploy/foodexpress
```

In separate SSH terminal on EC2:
```
sudo k3s kubectl -n foodexpress port-forward --address 127.0.0.1 svc/foodexpress 8080:80
```
On laptop:
```
ssh -i ~/.ssh/foodexpress-key.pem -L 8080:127.0.0.1:8080 ubuntu@EC2_PUBLIC_IP
```
Open http://localhost:8080; no public app URL until HTTPS ingress configured. For real public access terminate TLS through a domain/certificate/ingress and test session security.

## 8. GitLab and Jenkins

GitLab `.gitlab-ci.yml` runs syntax, dependency installation and audit. It has a manual trigger stage. Jenkinsfile requires the Jenkins NodeJS, Docker CLI, SonarScanner plugin/tool, SonarQube connection `SonarQube`, credential `nexus-docker` and Docker registry created in Nexus. The Jenkins controller should not be reachable by the public Internet without protected HTTPS/authentication. To learn manually, create a Pipeline job pointing to GitHub `main` and click Build Now, observe logs. Trigger GitLab -> Jenkins only after a secure private GitLab runner or webhook relay exists. For Jenkins to push Nexus image, Docker daemon must trust the Nexus TLS certificate; localhost:8082 only works when Jenkins agent and Nexus Docker registry share localhost. The sample pipeline illustrates the sequence and must be tailored to your network setup.

## 9. SonarQube and Nexus

Use Docker Compose in ops/compose-tools.yml on a separate workstation with >=12GB RAM and adequate disk. SonarQube uses PostgreSQL, NOT your FoodExpress MySQL. The compose file starts SonarQube and Nexus; both are heavyweight and should generally be started one at a time for this cost-constrained lab. Keep their UIs bound to 127.0.0.1. Sonar requires Linux vm.max_map_count setting in accordance with product docs. Nexus Docker hosted repository requires an explicit Docker connector port (8082) and credentials. Do not expose an insecure registry to the Internet.

## 10. Cleanup

```
cd terraform
terraform destroy
```

Check AWS console for EBS volumes, elastic IPs, NAT gateways, load balancers, RDS snapshots and other resources. Stop and remove local containers and data volumes only if backups are not needed. Cleanup is necessary to contain expenses.

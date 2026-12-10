# FoodExpress DevOps learning notes

This lab is for a **single EC2 node** and **separate local workstation**. Jenkins, SonarQube, Nexus and PostgreSQL are resource intensive; running them all on t3.small will fail. A reliable learner setup uses local Docker Desktop with >= 12 GB RAM for tools and AWS EC2 for k3s + application, or uses a larger short-lived EC2 and shuts it down after experiments.

## GitHub and GitLab

Repository inspected: https://github.com/dileepkuna111/foodexpress (branch main). Clone it, then set `gitlab` remote to your own GitLab project. Do not push .env or passwords.

```
git clone https://github.com/dileepkuna111/foodexpress.git
cd foodexpress
git remote add gitlab https://gitlab.com/YOUR_NAMESPACE/foodexpress.git
git push -u gitlab main
```

GitLab pipeline validates source and intentionally leaves Jenkins trigger as a **manual** job. Set GitLab CI/CD masked variables JENKINS_JOB_TOKEN and JENKINS_TRIGGER_URL; do not expose Jenkins to the internet just to make the trigger work. A GitLab SaaS runner cannot call localhost or a private tunnel URL. For secure triggering, use your own GitLab runner on the same host or trigger Jenkins manually through its UI.

## Local image and database

```
npm install --package-lock-only
npm ci
node --check server.js
node --check public/app.js
docker build -t foodexpress:lab .
```

Kubernetes env `foodexpress-env` should be created with `kubectl create secret generic` and `--from-env-file` using a deliberately created `.env.k8s` **outside Git**. Do not attempt to connect an AWS Kubernetes pod to laptop `localhost`: it refers to the pod itself.

## k3s import and launch (on EC2)

```
sudo k3s ctr images import /tmp/foodexpress-image.tar
sudo k3s kubectl create namespace foodexpress
sudo k3s kubectl -n foodexpress create secret generic foodexpress-env --from-env-file=/home/ubuntu/.env.k8s
sudo k3s kubectl apply -f k8s/deployment.yaml
sudo k3s kubectl -n foodexpress rollout status deployment/foodexpress
sudo k3s kubectl -n foodexpress port-forward --address 127.0.0.1 svc/foodexpress 8080:80
```

Open through SSH forwarding: `ssh -L 8080:127.0.0.1:8080 ubuntu@EC2_IP`, then http://localhost:8080. For external demonstration use HTTPS ingress and domain, not an unencrypted credential login page.

## Real infrastructure and cost

Terraform uses default VPC and latest Ubuntu 24.04 AMI. `terraform apply` creates **one** t3.small and 20 GB EBS volume, not a multi-node production cluster. Terraform local state is sensitive; do not commit it. Create an AWS Budget first. Use `terraform destroy` to remove resources, and manually check snapshots, EIPs, storage and billing.

## Security

Keep Jenkins, Nexus, SonarQube, databases and Kubernetes API off the open internet. Restrict SSH to your /32. Never store AWS access keys or DB passwords in Git. Prefer AWS SSO or short-lived IAM roles; use Jenkins credential store for Nexus. Avoid mounting Docker socket into untrusted Jenkins builds. Jenkinsfile demonstrates the steps; tune tool installation, credential IDs and Jenkins/GitLab network access before running.

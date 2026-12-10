# FoodExpress
A multi-page Indian food delivery demo using Express, vanilla HTML/CSS/JS and MySQL 8. Requires Node.js 22+ and npm.

## Local setup
1. Create a MySQL database and dedicated account as a database administrator:
```sql
CREATE DATABASE foodexpress CHARACTER SET utf8mb4;
CREATE USER 'foodexpress'@'localhost' IDENTIFIED BY 'your_strong_password';
GRANT SELECT, INSERT, UPDATE, DELETE ON foodexpress.* TO 'foodexpress'@'localhost';
```
2. Import schema as a database administrator: `mysql -u root -p --default-character-set=utf8mb4 foodexpress < schema.sql`
3. `cp .env.example .env` (Windows: copy the file manually). Set DB credentials and generate JWT secret with `node -e "console.log(require('crypto').randomBytes(48).toString('hex'))"`.
4. `npm install` then `npm start`. Open http://localhost:3000.
5. Register a customer. To create an admin, register a separate account and run as database administrator: `UPDATE users SET role='admin' WHERE email='your-admin@example.com';` Log out and back in. No default admin password is provided.

## AWS deployment (EC2 + RDS)
Architecture: Browser -> HTTPS Nginx on EC2 -> Node.js port 3000 -> private RDS MySQL port 3306.
1. Create a VPC or use an existing VPC with suitable public and private subnets in two availability zones. Launch Ubuntu EC2 in a public subnet and MySQL 8 RDS in private subnets, public access disabled. Use the same VPC. Allow EC2 inbound 80/443 from internet, SSH 22 only from your IP (or use Systems Manager). RDS inbound 3306 only from EC2 security group. Do not expose 3000.
2. Install Node.js 22+ using a supported Node distribution, plus `sudo apt update && sudo apt install -y nginx mysql-client unzip`. Verify `node -v` and `npm -v`.
3. Upload ZIP via SCP or another secure method, extract and enter FoodExpress. Run `npm install --omit=dev`.
4. Download the official RDS CA bundle from https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem. Connect using `mysql -h YOUR_RDS_ENDPOINT -u YOUR_MASTER_USER -p --ssl-mode=VERIFY_IDENTITY --ssl-ca=global-bundle.pem`. Create database as above, create a dedicated app user with host '%' instead of localhost, grant only SELECT, INSERT, UPDATE, DELETE. Import schema using the master account and the same TLS options, adding `foodexpress < schema.sql`.
5. Copy .env.example to .env. Set DB_HOST to RDS endpoint, DB_USER and DB_PASSWORD to dedicated credentials, DB_CA_FILE to absolute path of CA bundle, JWT_SECRET to random secret. `chmod 600 .env`. Never commit .env.
6. Run `npm start` for initial test. `curl http://localhost:3000/health` should return {"ok":true}. Stop the foreground process. For persistence use systemd: copy deploy/foodexpress.service to /etc/systemd/system/foodexpress.service, edit User, WorkingDirectory and ExecStart for your actual user and Node path (`which node`). Then `sudo systemctl daemon-reload && sudo systemctl enable --now foodexpress`.
7. Copy deploy/nginx.conf to /etc/nginx/sites-available/foodexpress, edit server_name to your domain, enable it via symlink in sites-enabled, remove default site if appropriate, then `sudo nginx -t && sudo systemctl reload nginx`. Point domain DNS to EC2 Elastic IP. Configure HTTPS with Certbot or an AWS Application Load Balancer and ACM before accepting real credentials. If using ALB, configure its security groups and health check /health.
8. Check `sudo journalctl -u foodexpress -n 100` for errors. Enable RDS backups and monitoring; AWS resources may incur charges. Delete unused resources after testing.

## Smoke test
Register, log in, search menu, add dishes, change quantities, checkout, confirm order history. Promote a separate admin, log in, update order to Preparing, then Out for delivery, then Delivered; check customer order history. Test menu disable and enable, incorrect credentials, and unauthorized admin API access. Verify /health.

## Scope and limitations
Demo/MVP, not production-ready. Cash on delivery only; no real payment gateway, live GPS, delivery partner dispatch, restaurant onboarding, or OTP. Status is manually updated by admin. Illustrations are emoji, not restaurant photography. Browser local storage holds cart and short-lived JWT; production should use secure HttpOnly cookies, stronger operational security, idempotent checkout, pagination, audit logs, and automated integration tests. Prices are verified server-side and delivery fee is fixed at INR 40. Mixed restaurant carts are allowed for this demo. JavaScript syntax checked; database integration and AWS deployment have not been executed in this environment. Dependencies are not bundled; npm install requires internet.


## DevOps lab
See `ops/STEP_BY_STEP.md`, `ops/TESTING.md`, `Dockerfile`, `Jenkinsfile`, `.gitlab-ci.yml`, `terraform/`, and `k8s/` for a low-cost hands-on deployment path. This lab is **not** a ready-made production deployment.

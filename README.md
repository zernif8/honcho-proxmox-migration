Migrating Self-Hosted Honcho & OpenConcho from AWS EC2 to Proxmox VE (Docker-in-LXC)
A complete guide and troubleshooting log for migrating a self-hosted Honcho + OpenConcho Docker Compose stack (including PostgreSQL + pgvector data) from an AWS EC2 instance to an unprivileged Proxmox VE LXC container behind a Wi-Fi NAT bridge.
________________________________________
Architecture Overview
Because the Proxmox host (teemo) connects to the LAN over Wi-Fi (wlo1), standard Layer-2 bridging (vmbr0) drops container MAC frames. The container (honcho-local, CT ID 102) runs on an internal NAT bridge (vmbr1) and exposes services to the local network via iptables port forwarding on the Proxmox host.

[Client PC / Browser on LAN]
       │
       ├──► http://192.168.0.200:8000 ──(DNAT)──► 10.10.10.201:8000 (honcho-api-container)
       ├──► http://192.168.0.200:8080 ──(DNAT)──► 10.10.10.201:8080 (openconcho-web)
       └──► ssh -p 2222 192.168.0.200  ──(DNAT)──► 10.10.10.201:22   (LXC SSH)
                                                        │
                                            [Docker Compose Network]
                                              ├── api (FastAPI :8000)
                                              ├── deriver (Background worker)
                                              ├── database (pgvector :5432)
                                              └── openconcho-web (Nginx :8080)

Environment Specifications
•	Source: AWS EC2 (Ubuntu) running Docker Compose (api, deriver, database, openconcho-web)
•	Target Host: Proxmox VE (teemo, LAN IP 192.168.0.200 on wlo1, NAT bridge vmbr1 at 10.10.10.1/24)
•	Target Container: Unprivileged LXC (honcho-local, CT ID 102, Ubuntu 26.10, IP 10.10.10.201/24, 2+ vCPUs, 4 GB RAM, 25–32 GB disk)
________________________________________
Step-by-Step Migration Guide
Phase 1: Export Database & Config from AWS
1.	Navigate to the Honcho project directory and pause write services while leaving PostgreSQL running:
bash
cd ~/honcho
sudo docker compose stop api deriver

2.	Verify database credentials in .env and docker-compose.yml:
bash
grep -E "POSTGRES|DATABASE_URL" docker-compose.yml .env

3.	Dump the PostgreSQL database in custom compressed format (.dump) inside the container's /tmp directory, copy it out, and clean up:
bash
sudo docker exec -e PGPASSWORD="<POSTGRES_PASSWORD>" honcho-database \
  pg_dump -U honcho_user -Fc -f /tmp/honcho_aws_backup.dump honcho

sudo docker cp honcho-database:/tmp/honcho_aws_backup.dump ./honcho_aws_backup.dump
sudo docker exec honcho-database rm /tmp/honcho_aws_backup.dump

4.	Bundle configuration files (docker-compose.yml and .env):
bash
sudo tar -czf honcho_aws_config.tar.gz docker-compose.yml .env

5.	Download both archives to your local machine:
bash
scp -i "your-key.pem" "ubuntu@<AWS_PUBLIC_IP>:~/honcho/{honcho_aws_backup.dump,honcho_aws_config.tar.gz}" .

________________________________________
Phase 2: Provision the Proxmox LXC & Networking
1.	Download an LXC template in Proxmox (local storage → CT Templates → Templates → download ubuntu-26.10-standard).
2.	Create an Unprivileged LXC (CT 102) with Start after created unchecked:
o	Resources: 2+ vCPUs, 4096 MiB RAM, 512 MiB Swap, 25–32 GiB Disk.
o	Network: Bridge vmbr1, Static IPv4 10.10.10.201/24, Gateway 10.10.10.1.
o	DNS: 1.1.1.1 8.8.8.8.
3.	Enable Docker features before starting the container:
o	Go to CT 102 → Options → Features → Edit and check Nesting and keyctl.
4.	Configure iptables port forwarding on the Proxmox host (teemo):
bash
iptables -t nat -A PREROUTING -i wlo1 -p tcp --dport 2222 -j DNAT --to 10.10.10.201:22
iptables -t nat -A PREROUTING -i wlo1 -p tcp --dport 8000 -j DNAT --to 10.10.10.201:8000
iptables -t nat -A PREROUTING -i wlo1 -p tcp --dport 8080 -j DNAT --to 10.10.10.201:8080
iptables -A FORWARD -i wlo1 -o vmbr1 -p tcp --syn -m conntrack --ctstate NEW -j ACCEPT
iptables -A FORWARD -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT

(To persist across Proxmox host reboots, append these rules as post-up directives under vmbr1 in /etc/network/interfaces.)
5.	Start the LXC and install Docker:
bash
apt update && apt install -y curl git docker.io docker-compose-v2

________________________________________
Phase 3: Transfer, Restore & Migrate Schema
1.	Push the backup archives from your local PC to Proxmox (teemo) and into CT 102:
bash
# From local PC
scp honcho_aws_backup.dump honcho_aws_config.tar.gz root@192.168.0.200:/tmp/

# On Proxmox host (teemo)
pct push 102 /tmp/honcho_aws_backup.dump /root/honcho_aws_backup.dump
pct push 102 /tmp/honcho_aws_config.tar.gz /root/honcho_aws_config.tar.gz
rm /tmp/honcho_aws_backup.dump /tmp/honcho_aws_config.tar.gz
pct enter 102

2.	Unpack the config and start PostgreSQL first:
bash
mkdir -p /opt/honcho && cd /opt/honcho
tar -xzf /root/honcho_aws_config.tar.gz
docker compose up -d database

3.	Restore the AWS database dump:
bash
docker cp /root/honcho_aws_backup.dump honcho-database:/tmp/honcho_aws_backup.dump
docker exec -e PGPASSWORD="<POSTGRES_PASSWORD>" honcho-database \
  pg_restore --clean --if-exists --no-owner -U honcho_user -d honcho /tmp/honcho_aws_backup.dump
docker exec honcho-database rm /tmp/honcho_aws_backup.dump

4.	Start the remaining services and run Alembic database migrations (required when pulling a newer Honcho image than the AWS backup):
bash
docker compose up -d
docker compose exec api /app/.venv/bin/alembic upgrade head
docker compose restart api deriver

5.	Verify health and clean up:
bash
curl -fsS http://localhost:8000/health
rm /root/honcho_aws_backup.dump /root/honcho_aws_config.tar.gz

________________________________________
Phase 4: Connect OpenConcho Dashboard
1.	Open http://192.168.0.200:8080 in your browser.
2.	Configure the instance connection:
o	Instance Name: Proxmox Local
o	Honcho Base URL: http://api:8000 (uses internal Docker DNS so OpenConcho's server-side proxy reaches the API directly without NAT hairpinning)
o	API Token: Your bearer token (if auth is enabled)
3.	Click Test → Save Connection.
________________________________________
Troubleshooting & Lessons Learned
Every issue encountered during the migration and its root-cause fix:
Stage	Issue / Error	Root Cause	Solution
Proxmox LXC Creation	Empty Template dropdown in Create CT	No OS container templates had been downloaded to local Proxmox storage yet.	Downloaded ubuntu-26.10-standard via local → CT Templates → Templates.
AWS DB Dump	service "postgres" is not running	Compose service was named database (honcho-database), not postgres.	Checked docker compose ps -a and targeted database / honcho-database.
AWS DB Dump	docker compose exec -T appeared frozen / hung	pg_dump was waiting interactively for POSTGRES_PASSWORD while -T suppressed the prompt; stdout redirection hid errors.	Passed -e PGPASSWORD=... inline and wrote the dump to -f /tmp/... inside the container before copying out with docker cp.
AWS DB Dump	FATAL: role "honcho" does not exist & role "postgres" does not exist	Custom database user was configured in .env.	Inspected .env (grep -E "POSTGRES|DATABASE_URL") and used -U honcho_user.
File Transfer	scp syntax error (@@ and >)	Typo in the second remote path during multi-file scp.	Used brace expansion: scp -i key.pem "ubuntu@IP:~/honcho/{file1,file2}" ..
LXC Networking	Destination Host Unreachable on 192.168.0.201 (vmbr0 / vmbr1)	Proxmox host uses Wi-Fi (wlo1), which rejects L2 bridge MACs on vmbr0, while vmbr1 was configured for NAT on 10.10.10.0/24.	Assigned static IP 10.10.10.201/24 with gateway 10.10.10.1 on vmbr1 and DNS 1.1.1.1 8.8.8.8.
Proxmox Hotplug	hotplug problem - bridge 'vmbr1' does not have a physical device	Proxmox cannot hot-swap an LXC NIC onto a bridge-ports none bridge while running.	Stopped CT 102, updated net0 to vmbr1, and started the container.
Docker Install	sh: 2: Syntax error: newline unexpected	Curled https://docker.com (HTML webpage) instead of https://docker.com.	Installed Docker directly via Ubuntu packages (apt install -y docker.io docker-compose-v2).
File Upload to LXC	ssh: connect to host 192.168.0.200 port 2222: Connection refused & misplaced iptables rules	openssh-server wasn't installed in the LXC, and PREROUTING rules were initially run inside the container instead of the Proxmox host.	Flushed container iptables, added PREROUTING + FORWARD rules on teemo, and used pct push 102 via Proxmox host /tmp.
API Startup	curl: (56) Recv failure: Connection reset by peer	Tested localhost:8000 5 seconds after boot while FastAPI was still initializing.	Waited a few seconds for startup to complete ({"status":"ok"}).
OpenConcho Connect	Unreachable: Server returned 502 on localhost:8000 and 192.168.0.200:8000	OpenConcho proxies API requests server-side from inside its container; localhost pointed to itself, and 192.168.0.200 failed Wi-Fi NAT hairpinning.	Configured OpenConcho's Honcho Base URL as http://api:8000 over the internal Docker network.
Database Schema	500 Internal Server Error (relation "public.ingest_records" does not exist)	Proxmox pulled a newer honcho:latest image than the 7-week-old AWS backup, leaving pending schema migrations.	Ran docker compose exec api /app/.venv/bin/alembic upgrade head (using the venv binary directly since uv wasn't in $PATH) and restarted api and deriver.

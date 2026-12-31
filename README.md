Migrating Self-Hosted Honcho & OpenConcho from AWS EC2 to Proxmox VE (Docker-in-LXC)
A complete guide and troubleshooting log for migrating a self-hosted Honcho + OpenConcho Docker Compose stack (including PostgreSQL + pgvector data) from an AWS EC2 instance to an unprivileged Proxmox VE LXC container behind a Wi-Fi NAT bridge.
________________________________________
Architecture Overview
Because the Proxmox host (teemo) connects to the LAN over Wi-Fi (wlo1), standard Layer-2 bridging (vmbr0) drops container MAC frames. The container (honcho-local, CT ID 102) runs on an internal NAT bridge (vmbr1) and exposes services to the local network via iptables port forwarding on the Proxmox host.
<svg class="light" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 765 270" width="765" height="270" id="m3d9e96__root" data-diagram-type="ascii"><style>.mercat text{font-family:'Google Sans',Roboto,Arial,sans-serif;fill:var(--m-text);dominant-baseline:central}.mercat .m-node .m-shape{fill:var(--m-node-fill);stroke:var(--m-node-stroke);stroke-width:1.5px}.mercat .m-edge .m-path{fill:none;stroke:var(--m-line);stroke-width:1.5px}.mercat .m-note .m-shape{fill:var(--m-note-fill);stroke:var(--m-note-stroke);stroke-width:1px}.mercat .m-note .m-label{fill:var(--m-note-text)}.mercat .t-label{font-size:13px;font-weight:500}#m3d9e96__root{--m-bg:#ffffff;--m-text:#1f1f1f;--m-line:#80868b;--m-node-fill:#f8f9fa;--m-node-stroke:#747775;--m-note-fill:#fef9e7;--m-note-stroke:#f39c12;--m-note-text:#1f1f1f}#m3d9e96__root.dark{--m-bg:#1f1f1f;--m-text:#e3e3e3;--m-line:#ababab;--m-node-fill:#2d2e30;--m-node-stroke:#8e918f;--m-note-fill:#69550d;--m-note-stroke:#f39c12;--m-note-text:#e3e3e3}#m3d9e96__root .rect-pill,#m3d9e96__root .stadium-pill{fill:var(--m-bg);stroke:var(--m-node-stroke);stroke-width:1.5px}#m3d9e96__root .label-text{fill:var(--m-text);font-size:13px;font-weight:500;white-space:pre}#m3d9e96__root .arrow-line,#m3d9e96__root .bus-line{fill:none;stroke:var(--m-line);stroke-width:1.5px;stroke-linecap:round;stroke-linejoin:round}#m3d9e96__root .annotation-text{fill:var(--m-text);font-size:12px;font-weight:500;white-space:pre}#m3d9e96__root text{font-family:Google Sans Mono, Roboto Mono, monospace}</style><g class="mercat mercat-ascii"><defs><marker id="m3d9e96__mk-arrow" refX="9.45" refY="3.4" markerWidth="10.8" markerHeight="6.8" markerUnits="userSpaceOnUse" orient="auto-start-reverse"><path d="M 0 0 L 10.8 3.4 L 0 6.8 Z" class="m-marker" fill="var(--m-line)" stroke="none"/></marker></defs><g class="m-node shape inner" id="m3d9e96__node__n0" data-role="step"><rect x="15" y="15" width="234" height="20" rx="3" ry="3" class="m-shape rect-pill"/><text x="132" y="25" class="m-label t-label label-text" text-anchor="middle">Client PC / Browser on LAN</text></g><g class="m-node shape inner" id="m3d9e96__node__n1" data-role="step"><rect x="344.9" y="59" width="67.2" height="20" rx="10" ry="10" class="m-shape stadium-pill"/><text x="378.5" y="69" class="m-label t-label label-text" text-anchor="middle">DNAT</text></g><g class="m-node shape inner" id="m3d9e96__node__n2" data-role="step"><rect x="344.9" y="81" width="67.2" height="20" rx="10" ry="10" class="m-shape stadium-pill"/><text x="378.5" y="91" class="m-label t-label label-text" text-anchor="middle">DNAT</text></g><g class="m-node shape inner" id="m3d9e96__node__n3" data-role="step"><rect x="353.4" y="103" width="67.2" height="20" rx="10" ry="10" class="m-shape stadium-pill"/><text x="387" y="113" class="m-label t-label label-text" text-anchor="middle">DNAT</text></g><g class="m-node shape inner" id="m3d9e96__node__n4" data-role="step"><rect x="389" y="147" width="200" height="20" rx="3" ry="3" class="m-shape rect-pill"/><text x="489" y="157" class="m-label t-label label-text" text-anchor="middle">Docker Compose Network</text></g><g class="m-edge" id="m3d9e96__edge__pt__a0__0" data-role="connector"><line x1="76.75" y1="69" x2="105.15" y2="69" class="m-path arrow-line" marker-end="url(#m3d9e96__mk-arrow)"/></g><g class="m-edge" id="m3d9e96__edge__n1__n2__0" data-role="connector"><line x1="340.25" y1="69" x2="344.9" y2="69" class="m-path bus-line"/></g><g class="m-edge" id="m3d9e96__edge__n1__a1__0" data-role="connector"><line x1="412.1" y1="69" x2="428.15" y2="69" class="m-path arrow-line" marker-end="url(#m3d9e96__mk-arrow)"/></g><g class="m-edge" id="m3d9e96__edge__pt__a2__0" data-role="connector"><line x1="76.75" y1="91" x2="105.15" y2="91" class="m-path arrow-line" marker-end="url(#m3d9e96__mk-arrow)"/></g><g class="m-edge" id="m3d9e96__edge__n2__n1__0" data-role="connector"><line x1="340.25" y1="91" x2="344.9" y2="91" class="m-path bus-line"/></g><g class="m-edge" id="m3d9e96__edge__n2__n3__0" data-role="connector"><line x1="412.1" y1="91" x2="428.15" y2="91" class="m-path arrow-line" marker-end="url(#m3d9e96__mk-arrow)"/></g><g class="m-edge" id="m3d9e96__edge__pt__a4__0" data-role="connector"><line x1="76.75" y1="113" x2="105.15" y2="113" class="m-path arrow-line" marker-end="url(#m3d9e96__mk-arrow)"/></g><g class="m-edge" id="m3d9e96__edge__n3__n2__0" data-role="connector"><line x1="348.75" y1="113" x2="353.4" y2="113" class="m-path bus-line"/></g><g class="m-edge" id="m3d9e96__edge__n3__a5__0" data-role="connector"><line x1="420.6" y1="113" x2="436.65" y2="113" class="m-path arrow-line" marker-end="url(#m3d9e96__mk-arrow)"/></g><g class="m-edge" id="m3d9e96__edge__n4__a7__0" data-role="connector"><line x1="408.25" y1="179" x2="425.25" y2="179" class="m-path bus-line"/></g><g class="m-edge" id="m3d9e96__edge__pt__a8__0" data-role="connector"><line x1="408.25" y1="201" x2="425.25" y2="201" class="m-path bus-line"/></g><g class="m-edge" id="m3d9e96__edge__pt__a9__0" data-role="connector"><line x1="408.25" y1="223" x2="425.25" y2="223" class="m-path bus-line"/></g><g class="m-edge" id="m3d9e96__edge__pt__a10__0" data-role="connector"><line x1="408.25" y1="245" x2="425.25" y2="245" class="m-path bus-line"/></g><g class="m-edge" id="m3d9e96__edge__n0__pt__0" data-role="connector"><line x1="76.75" y1="35" x2="76.75" y2="113" class="m-path bus-line"/></g><g class="m-edge" id="m3d9e96__edge__n4__pt__0" data-role="connector"><line x1="408.25" y1="167" x2="408.25" y2="245" class="m-path bus-line"/></g><g class="m-edge" id="m3d9e96__edge__n4__pt__1" data-role="connector"><line x1="493.25" y1="135" x2="493.25" y2="147" class="m-path bus-line"/></g><g class="m-node m-note" id="m3d9e96__note__a0" data-role="annotation"><text x="115" y="69" class="m-label t-label annotation-text" text-anchor="start">http://192.168.0.200:8000</text></g><g class="m-node m-note" id="m3d9e96__note__a1" data-role="annotation"><text x="438" y="69" class="m-label t-label annotation-text" text-anchor="start">10.10.10.201:8000 (honcho-api-container)</text></g><g class="m-node m-note" id="m3d9e96__note__a2" data-role="annotation"><text x="115" y="91" class="m-label t-label annotation-text" text-anchor="start">http://192.168.0.200:8080</text></g><g class="m-node m-note" id="m3d9e96__note__a3" data-role="annotation"><text x="438" y="91" class="m-label t-label annotation-text" text-anchor="start">10.10.10.201:8080 (openconcho-web)</text></g><g class="m-node m-note" id="m3d9e96__note__a4" data-role="annotation"><text x="115" y="113" class="m-label t-label annotation-text" text-anchor="start">ssh -p 2222 192.168.0.200</text></g><g class="m-node m-note" id="m3d9e96__note__a5" data-role="annotation"><text x="446.5" y="113" class="m-label t-label annotation-text" text-anchor="start">10.10.10.201:22</text></g><g class="m-node m-note" id="m3d9e96__note__a6" data-role="annotation"><text x="599.5" y="113" class="m-label t-label annotation-text" text-anchor="start">(LXC SSH)</text></g><g class="m-node m-note" id="m3d9e96__note__a7" data-role="annotation"><text x="438" y="179" class="m-label t-label annotation-text" text-anchor="start">api (FastAPI :8000)</text></g><g class="m-node m-note" id="m3d9e96__note__a8" data-role="annotation"><text x="438" y="201" class="m-label t-label annotation-text" text-anchor="start">deriver (Background worker)</text></g><g class="m-node m-note" id="m3d9e96__note__a9" data-role="annotation"><text x="438" y="223" class="m-label t-label annotation-text" text-anchor="start">database (pgvector :5432)</text></g><g class="m-node m-note" id="m3d9e96__note__a10" data-role="annotation"><text x="438" y="245" class="m-label t-label annotation-text" text-anchor="start">openconcho-web (Nginx :8080)</text></g></g></svg>
<img width="765" height="270" alt="diagram" src="https://github.com/user-attachments/assets/fad74fc7-7ddb-4c4a-a04a-d863b255f748" />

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

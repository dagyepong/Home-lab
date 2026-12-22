Corvus Dashboard Configuration Steps
Access the Corvus Dashboard: Open [https://corvus.linuxpad.blog](https://corvus.linuxpad.blog) (protected via Traefik + Authelia/CrowdSec) or use your local/SSH fallback at [https://127.0.0.1:9443](https://127.0.0.1:9443).

Configure Trusted Proxies: In Corvus proxy/security settings, enable trusted proxy handling and include the traefik Docker network subnet (172.18.0.0/16) so client IPs (X-Forwarded-For) are preserved accurately.

Create / Edit the pdf.linuxpad.blog Proxy Host:

Domains: pdf.linuxpad.blog

Forward target: Forward to a service

Scheme: http

Host / IP: bentopdf (use the Docker container name on the traefik network rather than 192.168.1.187:8080, which collides with link.linuxpad.blog)

Port: 8080

Save and Monitor: Save the proxy host, open [https://pdf.linuxpad.blog](https://pdf.linuxpad.blog), and inspect the Corvus dashboard logs/traffic view to confirm incoming hits and client IPs.

Apply compose changes and verify container labels:

```yaml
cd ~/corvus-proxy
docker compose config
docker compose up -d --force-recreate
docker inspect corvus-proxy-corvus-1 --format '{{json .Config.Labels}}' | tr ',' '\n' | grep 'corvus-pdf'
```


Verify admin and site endpoints:

```bash
curl -I https://corvus.linuxpad.blog
curl -s https://pdf.linuxpad.blog | grep -iE 'bentopdf|link\.linuxpad\.blog|Dennis Agyepong' | head -n 10
```

Commands to View and Inspect the traefik Network:

List Docker networks and filter for traefik:

```bash
docker network ls | grep traefik
```

Inspect full network details (subnet, gateway, attached containers, and IPs):

```bash
docker network inspect traefik
```

Show a compact list of attached container names and IP addresses on traefik:

```bash
docker network inspect traefik --format '{{range .Containers}}{{.Name}} -> {{.IPv4Address}}{{"\n"}}{{end}}'
```

Verify the subnet CIDR (such as 172.18.0.0/16) used for Corvus trusted proxies:

```bash
docker network inspect traefik --format '{{range .IPAM.Config}}{{.Subnet}}{{end}}'
```

Get Public IP:

```bash
 curl ifconfig.me
 ```
 

 Note for vantage Dashboard SErvice:

 Generate or read Vantage's setup code:

 ```bash
 docker compose exec backend python -m app.cli setup-code
 ```

 Extract master_key from the backend container:

 ```bash
 umask 077
docker compose cp backend:/run/vantage/key/master_key /tmp/vantage-master.key
```

Corvus UI Dashboard settings:

Domains:  vantage.linuxpad.blog
Host / IP : vantage-frontend
Port: 8443

Always open the server address 'vantage.linuxpad.blog' in private window in brave browser


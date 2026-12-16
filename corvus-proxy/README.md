Add a File-Provider ServersTransport and Label1.Create a ServersTransport file in Traefik's dynamic directory:Uses existing @file provider.Add a YAML file (for example, corvus-transport.yml) inside the dynamic configuration folder already mounted into your Traefik container:

```yaml
http:
  serversTransports:
    corvus-insecure:
      insecureSkipVerify: true

```

Verification: Check docker logs <traefik-container> to confirm Traefik reloads the file provider without YAML or transport errors.

Add Traefik Router Labels for Hosted Sites
In the compose file for the service(s) you want routed through Corvus—or on a dedicated router/service definition attached to the external traefik network—add Traefik labels targeting corvus:80:

```yaml
networks:
      - traefik
    labels:
      - "traefik.enable=true"
      - "traefik.docker.network=traefik"
      - "traefik.http.routers.corvus-site.rule=Host(`app.linuxpad.blog`)"
      - "traefik.http.routers.corvus-site.entrypoints=https"
      - "traefik.http.routers.corvus-site.tls=true"
      - "traefik.http.routers.corvus-site.tls.certresolver=le"
      - "traefik.http.routers.corvus-site.middlewares=crowdsec@file"
      - "traefik.http.services.corvus-site.loadbalancer.server.port=80"
      - "traefik.http.services.corvus-site.loadbalancer.server.scheme=http"
```


Router naming: Give each hosted site its own unique router/service name in Traefik labels (for example, corvus-site vs. corvus for the admin console) so rules and middlewares do not collide.

Middleware choice: You can apply crowdsec@file to public sites and reserve authelia@docker for corvus.linuxpad.blog (the admin console) or private apps.

Host ports 83:80 and 441:443: Once sites are routed through Traefik to Corvus over the traefik network, you only need host port mappings on Corvus if you have a specific reason to bypass Traefik on those ports.

Example Traefik Labels for Multiple Subdomains

```yaml
labels:
  - "traefik.enable=true"
  - "traefik.docker.network=traefik"
  - "traefik.http.routers.corvus-sites.rule=Host(`app1.linuxpad.blog`) || Host(`app2.linuxpad.blog`)"
  - "traefik.http.routers.corvus-sites.entrypoints=https"
  - "traefik.http.routers.corvus-sites.tls=true"
  - "traefik.http.routers.corvus-sites.tls.certresolver=le"
  - "traefik.http.routers.corvus-sites.middlewares=crowdsec@file"
  - "traefik.http.services.corvus-sites.loadbalancer.server.port=80"
  - "traefik.http.services.corvus-sites.loadbalancer.server.scheme=http"
```


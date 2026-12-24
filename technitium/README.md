Create data and log directories on the host:

```bash

sudo mkdir -p ./data/dns1 ./data/dns2 ./logs/dns1 ./logs/dns2
```

Apply the mount and start both Technitium nodes:

```bash

docker compose up -d 
```




Check dns1 and dns2 IPs on the Docker Network
Run these on your Docker host to see the exact IPv4 addresses assigned to both containers on traefik:

```bash

docker inspect -f '{{.Name}} -> {{range $k,$v := .NetworkSettings.Networks}}{{$k}}={{.IPAddress}} {{end}}' technitium-dns1 technitium-dns2
```
eg:

```bash

[nana@nana technitium]$ docker inspect -f '{{.Name}} -> {{range $k,$v := .NetworkSettings.Networks}}{{$k}}={{.IPAddress}} {{end}}' technitium-dns1 technitium-dns2
/technitium-dns1 -> traefik=172.18.0.28 
/technitium-dns2 -> traefik=172.18.0.29 
```




You can also verify the full subnet and container map directly:

```bash

docker network inspect traefik --format '{{range .Containers}}{{.Name}} {{.IPv4Address}}{{"\n"}}{{end}}'
```



Custer Join in dns2 settings:


```bash

Exact Field Check Before SubmittingFieldValue to UseWhySecondary Node IP Addresses172.18.0.29Matches technitium-dns2's current traefik IP.Primary Node URL[https://dns1.cluster.linuxpad.blog:53443](https://dns1.cluster.linuxpad.blog:53443)Satisfies the domain-name validator and matches cluster.config.
Primary Node IP Address (Optional)172.18.0.28. Bypasses the 76.141.179.149 lookup during the join handshake.Certificate ValidationIgnore Certificate Validation ErrorsRequired for initial join against self-signed-cert.pfx; post-join auth switches to DANE-EE (TLSA).Primary Node Username / Password

```


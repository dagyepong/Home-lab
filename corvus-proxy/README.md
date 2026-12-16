Add a File-Provider ServersTransport and Label1.Create a ServersTransport file in Traefik's dynamic directory:Uses existing @file provider.Add a YAML file (for example, corvus-transport.yml) inside the dynamic configuration folder already mounted into your Traefik container:

```yaml
http:
  serversTransports:
    corvus-insecure:
      insecureSkipVerify: true

```

Verification: Check docker logs <traefik-container> to confirm Traefik reloads the file provider without YAML or transport errors.
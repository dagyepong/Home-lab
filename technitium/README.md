Create data and log directories on the host:

```bash

sudo mkdir -p ./data/dns1 ./data/dns2 ./logs/dns1 ./logs/dns2
```

Apply the mount and start both Technitium nodes:

```bash

docker compose up -d 
```

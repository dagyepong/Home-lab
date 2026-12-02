For example, you can generate a random secret key with:

```bash
openssl rand -hex 32
```

If you don’t configure email sending or inbound email pings, you can leave those related values blank. Restrict the file’s permissions so other local users can’t read the credentials:

```bash
chmod 600 .env
```

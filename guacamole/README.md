Initialize the schema before starting the stack:

```bash
docker run --rm guacamole/guacamole:1.6.0 \
  /opt/guacamole/bin/initdb.sh --postgresql > initdb.sql
```

Then start it with docker compose up -d. If the database volume already exists, Postgres won’t rerun the initialization script automatically; you’ll need to apply initdb.sql to that database manually. Once the schema is initialized, the initial login is typically guacadmin / guacadmin—change that password immediately after signing in. 
The Apache Software Foundation

the instance is available at: 

```bash
https://remote.linuxpad.blog/guacamole
```
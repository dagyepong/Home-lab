Do this before you start the container:
create wesbsecure_password without trailing error:
To create a password file without a trailing newline, run this from ~/duplicati. It prompts without displaying the password, then writes exactly what you type:

```bash

cd ~/duplicati
read -rsp 'New web password: ' PW
printf '\n'
printf '%s' "$PW" > secrets/webservice_password
unset PW
chmod 600 secrets/webservice_password
docker compose up -d --force-recreate duplicati
```
The important part is printf '%s'—unlike echo, it doesn’t append a newline. Your Compose setup already reads that file, based on the startup log.

The “connect to console” link is optional. It’s for registering this Duplicati instance with the separate Duplicati Console remote-management service, not the URL for your local web interface. If you just want local backups and the local UI, skip or decline it. If you do want remote management, create a registration link in your Duplicati Console account and paste that link there. 
duplicati.com

You posted the old password and encryption key earlier, so consider the password compromised and keep the replacement private. Don’t rotate the encryption key casually: back up /config first and make sure you understand how your existing encrypted settings depend on it.

Backsup directory permission error fix:

That’s the neighboring hidden directory, so grant the same read-only ACL if you want it backed up:

```bash
sudo setfacl -R -m u:1000:rX /home/nana/docker/traefik/app/.flare-search-backups
sudo find /home/nana/docker/traefik/app/.flare-search-backups -type d \
  -exec setfacl -m d:u:1000:rX {} +
```
Also exclude ghost blog MySQL directory from live backups. Incase this error happens:

```bash
Access to the path '/source/ghost/backup/ghost/mysql/#innodb_redo' is denied.

```
Fix:
In the backup job, exclude the whole MySQL data directory at `/source/ghost/backup/ghost/mysql` rather than excluding only `#innodb_redo`. Back up Ghost’s database using a proper logical dump, then include the dump file from /dumps. The current Duplicati pre-backup script can’t make that dump yet because its container lacks the Docker CLI, so leave the database directory excluded until you’ve set up a separate dump method and verified a dump completes.


Scripts Directory:

Make them executable:

```bash
chmod 755 /home/nana/duplicati/scripts/pre-backup.sh \
          /home/nana/duplicati/scripts/post-backup.sh
```
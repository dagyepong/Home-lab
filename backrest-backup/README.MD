# Back up your Docker apps with Backrest, and bring them back on a new server

These are the files and commands from my Backrest video, in the same order. I back up three Docker apps to a second machine every night, then I turn the server off and rebuild all three on a fresh Ubuntu.

▶️ Video: https://youtu.be/Ds762IF4Zh0

It covers the apps and their data. It doesn't back up Ubuntu itself, or anything outside `/opt/stacks` unless you add it. [What about the whole server?](#what-about-the-whole-server) shows how to add your settings and your own files.

I ran it in my lab in December 2026 with these versions:

| Software | Version |
|---|---|
| Ubuntu | 26.04.1 LTS |
| Docker | 29.10.2 |
| rest-server | 0.15.0 |
| Backrest | 1.15.1 (restic 0.20.0 inside) |
| Homepage | 2.10.0 |
| Paperless-ngx | 3.6.3 with PostgreSQL 18 |
| Uptime Kuma | 2.5.13 |

A few parts go further than what I ran in my lab. Those say so where they start, so try them on something you can afford to lose first.

## Contents

- [Back up your Docker apps with Backrest, and bring them back on a new server](#back-up-your-docker-apps-with-backrest-and-bring-them-back-on-a-new-server)
  - [Contents](#contents)
  - [What you need](#what-you-need)
    - [Docker](#docker)
    - [Your apps](#your-apps)
    - [When the machines don't know each other's names](#when-the-machines-dont-know-each-others-names)
  - [1. Set up the backup box](#1-set-up-the-backup-box)
    - [The folder and the compose file](#the-folder-and-the-compose-file)
    - [The certificate](#the-certificate)
    - [Start it](#start-it)
    - [The storage login](#the-storage-login)
  - [2. Install and connect Backrest](#2-install-and-connect-backrest)
    - [The folder and the compose file](#the-folder-and-the-compose-file-1)
    - [Get the certificate and compare it](#get-the-certificate-and-compare-it)
    - [Start it and set up the page](#start-it-and-set-up-the-page)
    - [Add the repository](#add-the-repository)
    - [What to keep outside this server](#what-to-keep-outside-this-server)
  - [3. Prepare the databases](#3-prepare-the-databases)
    - [See where each app keeps its data](#see-where-each-app-keeps-its-data)
    - [The export script](#the-export-script)
    - [The restore script](#the-restore-script)
    - [Run it every night](#run-it-every-night)
  - [4. The plan and the first backup](#4-the-plan-and-the-first-backup)
    - [Add the plan](#add-the-plan)
    - [Add the check](#add-the-check)
    - [Make the first backup](#make-the-first-backup)
  - [5. Get one file back](#5-get-one-file-back)
  - [6. Rebuild everything on a new server](#6-rebuild-everything-on-a-new-server)
    - [Docker and Backrest](#docker-and-backrest)
    - [The old backups](#the-old-backups)
    - [The files](#the-files)
    - [The new name](#the-new-name)
    - [Homepage](#homepage)
    - [Paperless-ngx and Uptime Kuma](#paperless-ngx-and-uptime-kuma)
    - [The nightly backup](#the-nightly-backup)
  - [What about the whole server?](#what-about-the-whole-server)
    - [Let Backrest see the two folders](#let-backrest-see-the-two-folders)
    - [A second plan](#a-second-plan)
    - [Get a file back](#get-a-file-back)
    - [If you want the exact same server back](#if-you-want-the-exact-same-server-back)
  - [Error messages](#error-messages)
    - [Test Configuration](#test-configuration)
    - [Everything else](#everything-else)
  - [Apps that keep files in a Docker volume, and the official Paperless file](#apps-that-keep-files-in-a-docker-volume-and-the-official-paperless-file)
  - [Apps with other databases](#apps-with-other-databases)
    - [PostgreSQL](#postgresql)
    - [MariaDB and MySQL](#mariadb-and-mysql)
    - [SQLite](#sqlite)
    - [The check](#the-check)
  - [Renewing the certificate](#renewing-the-certificate)
  - [Moving from http to https](#moving-from-http-to-https)
  - [Protecting Backrest's own page](#protecting-backrests-own-page)
  - [What this doesn't cover](#what-this-doesnt-cover)

## What you need

You need two machines with Ubuntu, or another Linux that runs Docker. The commands here are from Ubuntu.

| Name in this guide | What it is | IP address in this guide |
|---|---|---|
| `homeserver` | the Docker server your apps run on | use your own |
| `backupbox` | the backup box, which only keeps the backups | `10.32.0.20` |
| `newserver` | the empty server in part 6 | use your own |

Put in your own names and addresses wherever you see these. Give the backup box a fixed IP address, or reserve one for it in your router, because its address goes into the certificate.

You type the commands in a terminal on the machine itself, or from your own computer with `ssh your-user@the-ip-address`. The name in front of every command tells you which machine you're on.

The first `sudo` command asks for your own Linux password. Nothing shows up while you type it, and that's normal.

### Docker

Both machines need Docker. If `docker ps` doesn't work yet, this installs it:

```bash
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER
exit
```

Log in again after that, because the group only counts from your next login. If Docker still says permission denied, you haven't logged in again yet.

### Your apps

All of my apps are in `/opt/stacks`, with one folder for each app:

| App | Folder | Where its data is |
|---|---|---|
| Homepage | `/opt/stacks/homepage` | text files in `config` |
| Paperless-ngx | `/opt/stacks/paperless-ngx` | documents in `media`, more files in `data`, the database in `pgdata` |
| Uptime Kuma | `/opt/stacks/uptime-kuma` | a Docker volume called `kuma-data` |

If yours are in another folder, you change it in four places: the left side of the `/opt/stacks` line in Backrest's compose file, the `cd` line in `backup-databases.sh`, the `cd` lines in `restore-databases.sh`, and the path in crontab.

If `/opt/stacks` belongs to root, make yourself the owner of the folder. This doesn't change the owner of the files your apps already have in it:

```bash
sudo chown $USER /opt/stacks
```

### When the machines don't know each other's names

Try this on the Docker server:

```bash
ping -c 3 backupbox
```

If it can't find the name, you have two choices. You can use the IP address of the backup box everywhere this guide says `backupbox` in an address, as long as that IP address is in the certificate. I tested the repository address that way.

Or you add the name on the Docker server, with your own IP address:

```bash
echo '10.32.0.20  backupbox' | sudo tee -a /etc/hosts
```

On Ubuntu, Backrest's container finds the name then too. On another system, use the IP address. The new server in part 6 needs the same line.

For the web pages, you can open `http://` with the server's IP address instead of its name. Homepage and Paperless only open under the address that's written in their own settings, so use the one you already use for them.

## 1. Set up the backup box

All of this is on the backup box.

### The folder and the compose file

```bash
sudo mkdir -p /opt/rest-server
sudo chown $USER /opt/rest-server
cd /opt/rest-server
nano compose.yaml
```

Paste this in. It's also in [rest-server.compose.yaml](rest-server.compose.yaml).

```yaml
services:
  rest-server:
    image: restic/rest-server:latest
    container_name: rest-server
    restart: unless-stopped
    ports:
      - 8000:8000
    environment:
      OPTIONS: >-
        --private-repos
        --tls
        --tls-cert /certs/backupbox.crt
        --tls-key /certs/backupbox.key
    volumes:
      - ./data:/data
      - ./certs:/certs:ro
```

Ctrl+O and Enter saves the file, Ctrl+X closes it. In most Linux terminals you paste with Ctrl+Shift+V.

The backups end up in the `data` folder next to this file. If you want them on a bigger drive, change `./data` to a folder on that drive. `--private-repos` gives every login its own folder, and the `tls` lines turn on HTTPS.

Print it once to check it:

```bash
cat compose.yaml
```

Don't open port 8000 on your router.

### The certificate

Restic encrypts the backup files before they leave the server, but Backrest also has to send a username and a password. HTTPS protects those. You don't need a domain for it.

```bash
mkdir certs
```

Change `backupbox` and `10.32.0.20` in the last line to the name and IP address of your backup box. Leave the file names as they are.

```bash
openssl req -x509 -newkey rsa:2048 -nodes \
  -days 3650 \
  -keyout certs/backupbox.key -out certs/backupbox.crt \
  -subj "/CN=backupbox" \
  -addext "subjectAltName=DNS:backupbox,IP:10.32.0.20"
```

Backrest only connects to a name or an address that's written in that last line.

```bash
ls certs
```

There are two files now. `backupbox.key` is the private key, and it stays on this machine. `backupbox.crt` is the certificate, and it isn't a secret. It's good for 3650 days, about ten years. [Renewing it](#renewing-the-certificate) is further down.

Show the fingerprint and leave it on the screen, because you compare it in part 2:

```bash
openssl x509 -in certs/backupbox.crt \
  -noout -fingerprint -sha256
```

### Start it

```bash
docker compose up -d
docker compose ls
```

It should say `running(1)`.

### The storage login

```bash
docker exec -it rest-server create_user homeserver
```

The last word is the username. I named it after the server that uses it. It asks for the password twice and shows nothing while you type. Use a long one, and save it in your password manager as the storage login.

A new login can be refused with `401` for up to 30 seconds, because rest-server only reads its list of logins every 30 seconds. Wait a moment and try again before you change anything.

## 2. Install and connect Backrest

This is on the Docker server.

### The folder and the compose file

```bash
cd /opt/stacks
ls
mkdir backrest
cd backrest
nano compose.yaml
```

It's also in [backrest.compose.yaml](backrest.compose.yaml).

```yaml
services:
  backrest:
    image: ghcr.io/garethgeorge/backrest:v1.15.1
    container_name: backrest
    hostname: backrest
    restart: unless-stopped
    ports:
      - 9898:9898
    environment:
      BACKREST_DATA: /data
      BACKREST_CONFIG: /config/config.json
      XDG_CACHE_HOME: /cache
      TMPDIR: /tmp
      TZ: Etc/UTC
    volumes:
      - ./data:/data
      - ./config:/config
      - ./cache:/cache
      - ./tmp:/tmp
      - ./certs:/certs:ro
      - /opt/stacks:/stacks:ro
      - ./restore:/restore
```

Check two lines before you save it.

The first is `TZ`, your time zone. My server is on `Etc/UTC`. In a second terminal, run this on the same server:

```bash
timedatectl
```

Copy the name behind `Time zone:`, without the part in brackets, and put it in place of `Etc/UTC`. The database export follows the server's clock and Backrest follows this line, so they have to be the same. If you change it later, run `docker compose up -d` again.

The second is `/opt/stacks:/stacks:ro`. If your apps are somewhere else, change only the left side. `ro` means read-only, so Backrest can copy your files but can't change them.

`restore` is the folder where files land when you get them back.

### Get the certificate and compare it

```bash
mkdir certs
```

If your backup box has another name, or only an IP address, change `backupbox` behind `-connect` and leave the file name alone:

```bash
openssl s_client \
  -connect backupbox:8000 \
  </dev/null 2>/dev/null \
  | openssl x509 -out certs/backupbox.crt
```

```bash
openssl x509 -in certs/backupbox.crt \
  -noout -fingerprint -sha256
```

The fingerprint has to be exactly the same as the one on the backup box. If it's different, stop there, because another machine answered or the certificate was made again. If the first command prints an error, no certificate came back. Check the name, and check that rest-server is running on the backup box.

### Start it and set up the page

```bash
docker compose up -d
```

Open `http://homeserver:9898` in your browser, with your own server's name or IP address.

1. Instance ID: `homeserver`. Don't use spaces. You can't change it on this page later.
2. Turn off Disable Authentication.
3. Click Add user, and choose a username and a password. This login is only for this page.
4. Save changes, reload the page and sign in.

This page is plain HTTP. [Protecting Backrest's own page](#protecting-backrests-own-page) shows how I would close it.

### Add the repository

Click Add Repo.

| Field | What goes in |
|---|---|
| Repo Name | `backupbox` |
| Repository URI | `rest:https://backupbox:8000/homeserver/` |
| Password | the repository password, a new long one |

The last part of the address is the username from `create_user`, because that login can only use the folder with its own name.

Save the repository password right away. It's what encrypts your backups, and nobody can reset it for you.

Under Env Vars, click Add for each of these three lines:

```
RESTIC_REST_USERNAME=homeserver
RESTIC_REST_PASSWORD=CHANGE_ME
RESTIC_CACERT=/certs/backupbox.crt
```

Put your storage login in the first two. The third one stays the way it is. Backrest shows the storage password on this page, so be careful with screenshots.

Click Test Configuration. The first time it says it connected successfully, and that there's no repository there yet and it will make a new one. Then click Submit. If you get an error, look under [Error messages](#error-messages).

### What to keep outside this server

You have three logins now:

| Login | What it opens |
|---|---|
| Backrest login | the web page on port 9898 |
| Storage login | the connection to the backup box |
| Repository password | the backups themselves |

If the server dies, these four things are how you get back in. Keep them somewhere that isn't on this server:

- the repository password
- the storage login, both username and password
- the repository address, `rest:https://backupbox:8000/homeserver/`
- Backrest's `compose.yaml`

You don't have to save the certificate, because a new server gets it from the backup box again. I'd keep a copy of its fingerprint with the rest, so you can compare it. You can also read it on the backup box whenever you need it.

## 3. Prepare the databases

### See where each app keeps its data

`docker ps` shows the names of your containers. Put each name at the end of this command:

```bash
docker inspect -f \
  '{{range .Mounts}}{{.Source}} -> {{.Destination}}{{println}}{{end}}' \
  homepage
```

I ran it for `homepage`, `paperless-webserver-1`, `paperless-db-1` and `uptime-kuma`. The path in front of the arrow is the real place on your server.

If it starts with `/opt/stacks`, Backrest can see it. If it starts with `/var/lib/docker/volumes`, it's a Docker volume, and Backrest can't see it. A database in a volume is handled by the export below. Other files in a volume need [an extra step](#apps-that-keep-files-in-a-docker-volume-and-the-official-paperless-file), and that includes your documents if you use the official Paperless compose file as it comes.

### The export script

A database can be in the middle of a change when it's copied, so I export it to a complete file first and back up that file.

```bash
cd /opt/stacks
nano backup-databases.sh
```

It's also in [backup-databases.sh](backup-databases.sh).

```bash
#!/usr/bin/env bash
# Exports the databases into /opt/stacks/db-exports, where Backrest sees them.
set -euo pipefail   # stop at the first error, the last good export stays
cd /opt/stacks
mkdir -p db-exports
chmod 700 db-exports
rm -f db-exports/last-success

# Paperless-ngx (PostgreSQL)
docker exec paperless-db-1 \
  pg_dump -U paperless -Fc paperless > db-exports/paperless.tmp
mv db-exports/paperless.tmp db-exports/paperless.dump

# Uptime Kuma (SQLite)
docker exec uptime-kuma sqlite3 /app/data/kuma.db ".backup /tmp/kuma.db"
docker cp -q uptime-kuma:/tmp/kuma.db db-exports/kuma.tmp
mv db-exports/kuma.tmp db-exports/kuma.db

# Last step: only written when every export above worked
date > db-exports/last-success
echo "Database exports finished: $(date)"
```

Check the name `paperless-db-1` against `docker ps`. The two words `paperless` in the `pg_dump` line are the database user and the database name. You find both in the app's compose file, as `POSTGRES_USER` and `POSTGRES_DB`.

If you don't run one of these apps, delete its lines here, and its file name from the check in part 4. For another app, see [Apps with other databases](#apps-with-other-databases).

The Uptime Kuma lines save its database, which holds the monitors, the history and the login. Pictures you uploaded to a status page aren't in it.

Make it executable and run it once:

```bash
chmod +x backup-databases.sh
./backup-databases.sh
ls -l db-exports
```

You should see `kuma.db`, `last-success` and `paperless.dump`. If `last-success` is missing, one of the exports failed, and the message above it says which one.

### The restore script

This is the other half. It isn't needed now, but it goes next to the export script, so it's in the backup when you need it on a new server.

```bash
nano restore-databases.sh
```

It's also in [restore-databases.sh](restore-databases.sh).

```bash
#!/usr/bin/env bash
# Loads the exports from /opt/stacks/db-exports and starts the apps.
# For a new server. An app that already has data is skipped.
set -euo pipefail   # stop at the first error
stop() { echo "Stopped: $1"; exit 1; }

# Every export has to be here
cd /opt/stacks
for f in paperless.dump kuma.db; do
  [ -s "db-exports/$f" ] || stop "db-exports/$f is missing or empty."
done

# Paperless-ngx (PostgreSQL): first the database, then the app
cd /opt/stacks/paperless-ngx
docker compose up -d db
SECONDS=0
until docker exec paperless-db-1 pg_isready -q -h 127.0.0.1; do
  [ $SECONDS -lt 120 ] || stop "the Paperless database doesn't start."
  sleep 1
done
tables=$(docker exec paperless-db-1 psql -U paperless -d paperless \
  -Atc "select count(*) from pg_tables where schemaname = 'public'")
if [ "$tables" = 0 ]; then
  docker exec -i paperless-db-1 \
    pg_restore -U paperless -d paperless --single-transaction \
    < ../db-exports/paperless.dump
  echo "Paperless: database restored."
else
  echo "Paperless already has data, skipped."
fi
docker compose up -d

# Uptime Kuma (SQLite): first the file, then the app
cd /opt/stacks/uptime-kuma
docker compose create
files=$(docker cp uptime-kuma:/app/data - | tar -t)
if [[ $files != *kuma.db* ]]; then
  docker cp -q ../db-exports/kuma.db uptime-kuma:/app/data/kuma.db
  echo "Uptime Kuma: database restored."
else
  echo "Uptime Kuma already has data, skipped."
fi
docker compose up -d

echo "Done, the apps are started."
```

If you changed a container name, a user or a database name in the export script, change it here too. If you deleted an app there, delete its lines here, and its file name in the `for` line.

```bash
chmod +x restore-databases.sh
```

You don't run it on this server. If you do it by accident, it skips both apps, because they already have data.

### Run it every night

```bash
crontab -e
```

If it asks for an editor, press Enter for nano. Add this line at the bottom:

```
0 2 * * * /opt/stacks/backup-databases.sh
```

It runs at two o'clock every night. Pick a time when nobody uses the apps. A document you add after the export and before the backup can be in that backup without its entry in the database. The next night picks up both.

Your user has to be in the `docker` group for this, as in the Docker part above.

## 4. The plan and the first backup

### Add the plan

In Backrest, click Add Plan.

| Field | What goes in |
|---|---|
| Plan Name | `docker-apps` |
| Repository | `backupbox` |
| Paths | `/stacks` |
| Schedule | Cron, `30 2 * * *` |
| Retention | By Time Period: Hourly 0, Daily 7, Weekly 4, Monthly 6 |

Backrest shows `At 02:30 AM` under the schedule, so you can see that you typed it correctly. It's half an hour after the export.

Add these five under Excludes, one line each:

```
/stacks/paperless-ngx/pgdata
/stacks/backrest/data
/stacks/backrest/cache
/stacks/backrest/tmp
/stacks/backrest/restore
```

The first one is the live Paperless database, which the export replaces. If another app has its live database in `/opt/stacks`, add it to the export script first, and then exclude its folder here too.

### Add the check

Without this, a failed export would leave yesterday's file in place, and Backrest would save it as if nothing happened.

In the plan, under Advanced, click Add Hook and choose Command. Set Trigger Conditions to Snapshot Start, paste the text below into Script, and set Error Behavior to Cancel operation. It's also in [check-exports.sh](check-exports.sh).

```bash
# Snapshot Start hook, Error Behavior: Cancel operation.
# Every file must be there, not empty and less than two hours old.
cd /stacks/db-exports || exit 1
for f in last-success paperless.dump kuma.db; do
  [ -s "$f" ] && [ -n "$(find "$f" -mmin -120)" ] && continue
  echo "Missing, empty or too old: $f"
  exit 1
done
echo "Database exports OK"
```

If you added or removed an app in the export script, change the names in the `for` line to match. Leave `last-success` in.

Click Submit.

### Make the first backup

The check wants a fresh export, so run that first, every time you start a backup by hand:

```bash
./backup-databases.sh
```

You have to be in `/opt/stacks` for that. In Backrest, open `docker-apps` and click Backup Now. When it's done, click the backup, open the Snapshot Browser and go into `stacks`. Every one of your apps has to be in there, and `db-exports` with your database files. An app that isn't in the backup can't come back.

Look again the next morning for a backup from 02:30, so you know it runs without you.

If the check stops a backup, the entry turns orange in the list. Click it, and it says cancelled. The output under Hooks Triggered names the file that was missing or too old. No backup is made that time, not even of your other files, and nobody gets a message about it.

## 5. Get one file back

I deleted `services.yaml`, the file with the links on my Homepage dashboard. Only do this after you've seen the file in your backup.

```bash
cd /opt/stacks/homepage/config
ls
rm services.yaml
ls
```

Reload the dashboard, and the links are gone.

1. In Backrest, open the backup and its Snapshot Browser, and go to `stacks`, `homepage`, `config`.
2. Open the menu next to `services.yaml` and choose Restore to path.
3. Type `/restore/homepage` and click Restore.
4. The button changes and asks you to confirm. It only waits about two seconds, so click it again right away.

Then copy the file back on the server:

```bash
cd /opt/stacks
ls backrest
sudo cp -a \
  backrest/restore/homepage/services.yaml homepage/config/
```

The restore folder belongs to root, so this needs `sudo`. `-a` keeps the owner and the permissions of the file. Reload the dashboard, and the links are back.

## 6. Rebuild everything on a new server

Before you replace a server that still works, run the export and one more backup, and then shut the server down with `sudo poweroff`. Leave it off while you do this, so you don't have two servers with the same apps running.

You need the backup box and the four things you saved. All commands are on the new server. Mine was a fresh Ubuntu with an empty `/opt` and no Docker, which these three show:

```bash
lsb_release -d
ls /opt
docker ps
```

### Docker and Backrest

```bash
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER
exit
```

Log in again, and check that this works without `sudo`:

```bash
docker ps
```

```bash
sudo mkdir -p /opt/stacks/backrest
sudo chown -R $USER:$USER /opt/stacks
cd /opt/stacks/backrest
nano compose.yaml
```

Paste in the Backrest compose file you saved. Run `timedatectl` here too, and make sure `TZ` has the zone it shows.

If the new server doesn't know the name `backupbox`, add it to `/etc/hosts` as in [What you need](#when-the-machines-dont-know-each-others-names), or use the IP address.

Get the certificate again and compare the fingerprint with the one on the backup box:

```bash
mkdir certs
```

```bash
openssl s_client \
  -connect backupbox:8000 \
  </dev/null 2>/dev/null \
  | openssl x509 -out certs/backupbox.crt
```

```bash
openssl x509 -in certs/backupbox.crt \
  -noout -fingerprint -sha256
```

```bash
docker compose up -d
```

Open `http://newserver:9898`. Set the instance ID to `newserver`, turn off Disable Authentication, add your user, save, reload and sign in.

### The old backups

Click Add Repo and fill it in as in part 2, with the same address, the same storage login, the same certificate line and your old repository password. Don't make a new password here, because the old backups only open with the old one.

Test Configuration now says it `found an existing repo`. Submit it and click `backupbox` on the left. The backups from `homeserver` are listed there.

### The files

Open the newest backup and its Snapshot Browser, and check that all of your apps are in it. Open the menu next to the `stacks` folder, choose Restore to path, type `/restore/everything`, click Restore and confirm it.

When the restore is green in the list, copy the files to their place:

```bash
cd /opt/stacks
R=backrest/restore/everything/stacks
sudo cp -a \
  $R/{homepage,paperless-ngx,uptime-kuma,db-exports} \
  $R/{backup,restore}-databases.sh .
ls
```

Backrest's own folder stays out, because Backrest is already running here.

### The new name

My Homepage and Paperless refuse to open under a name they don't know, and the old name is still in three files. This replaces `homeserver` with `newserver`:

```bash
sed -i 's/homeserver/newserver/' \
  homepage/compose.yaml \
  homepage/config/services.yaml \
  paperless-ngx/docker-compose.env
```

This shows the lines that have the new name now:

```bash
grep -h newserver \
  homepage/compose.yaml \
  homepage/config/services.yaml \
  paperless-ngx/docker-compose.env
```

If you use IP addresses, put in the old and the new one, with a backslash in front of every dot of the old one, like `s/192\.168\.1\.10/192.168.1.20/`. I only ran this with names. If your new server gets the same name and address as the old one, skip this step.

### Homepage

```bash
cd /opt/stacks/homepage
docker compose up -d
```

Open `http://newserver:3000`. The other two apps still show an error on it until they're running.

### Paperless-ngx and Uptime Kuma

Both need their old database before they start for the first time, so don't start them yourself. One script does it for both:

```bash
cd /opt/stacks
./restore-databases.sh
```

It loads the two exports and starts both apps. It's finished when it says `Done, the apps are started.` The first time, Docker also has to download the images, so it can take a few minutes.

Look for `database restored` for each app. If an export is missing or empty, the script stops before it starts anything. If an app already has data, it says `already has data, skipped` and goes on with the next one. It never replaces a database that has something in it, so you can run it again.

Paperless needs a little while before the page opens. In my lab it was a few seconds, and with more documents or a slower machine it can take longer. If the page doesn't load, wait a minute and reload it.

Open it at the address you use for Paperless, which was `http://newserver:8010` for me, and sign in with your old account. Open a document, and search for a word that's only printed inside one of them.

Then open Uptime Kuma at `http://newserver:3001` and sign in with your old login. Monitors that point to the old server turn red. Open each one, click Edit, change the address and save.

### The nightly backup

The plan and the crontab line were on the old server, so add both again:

1. Add the plan from [part 4](#add-the-plan) with the same settings, including the check.
2. Run `crontab -e` and add the same line, `0 2 * * * /opt/stacks/backup-databases.sh`.
3. Run the export and click Backup Now.

```bash
cd /opt/stacks
./backup-databases.sh
```

The new backup is in the same repository, next to the old ones.

## What about the whole server?

Everything up to here is about the apps. The settings of Ubuntu itself are in `/etc`, and the files of your users are in `/home`. You can add both to Backrest.

That still isn't a copy of the server you can start from. It has no partitions and no boot loader, and live databases still need the export from part 3. It helps when you need an old setting or one of your own files again.

`/etc` and `/home` can hold passwords and keys, like the password hashes of your Linux users, SSH keys and the history of what you typed. Restic encrypts all of it, but anyone who can sign in to Backrest can restore those files. So use a good password for it, and look at [Protecting Backrest's own page](#protecting-backrests-own-page).

### Let Backrest see the two folders

On the Docker server:

```bash
cd /opt/stacks/backrest
cp compose.yaml compose.yaml.before
nano compose.yaml
```

Add these two lines under the `/opt/stacks:/stacks:ro` line. With `ro`, Backrest can read the folders but can't change them:

```yaml
      - /etc:/host/etc:ro
      - /home:/host/home:ro
```

```bash
docker compose up -d
```

Your login, the repository and the plan are still there after that. Save the new `compose.yaml` outside this server too, in place of the old one.

### A second plan

I made a second plan for this. The check in the first plan cancels everything in it when an export fails, and your settings don't need to wait for a database.

Click Add Plan:

| Field | What goes in |
|---|---|
| Plan Name | `server-files` |
| Repository | `backupbox` |
| Paths | `/host/etc` and `/host/home` |
| Schedule | Cron, `45 2 * * *` |
| Retention | By Time Period: Hourly 0, Daily 7, Weekly 4, Monthly 6 |

It doesn't need the hook. Add these two under Excludes, one line each. They leave out caches and the trash, for every user:

```
/host/home/*/.cache
/host/home/*/.local/share/Trash
```

This shows the biggest folders in `/home`, in case there's something else you don't need, like downloads you can get again:

```bash
sudo du -xh --max-depth=2 /home | sort -h | tail -n 15
```

Submit it, open `server-files` and click Backup Now. On my small lab server it was 897 files and 2.4 MB, with no warnings. Files that only root can read were in it too. The second backup added nothing, because nothing had changed.

### Get a file back

It works like in [part 5](#5-get-one-file-back). In the Snapshot Browser, the files are under `host`, then `etc` or `home`. Use a new folder name every time you restore, because Backrest refuses a target folder that already exists.

I restored `/host/home/demo/.bashrc` to `/restore/bashrc` and copied it back. Put in your own username for `your-user`:

```bash
cd /opt/stacks
sudo cp -a \
  backrest/restore/bashrc/.bashrc /home/your-user/
```

For a file from `/etc`, look at the difference first. This is for `/host/etc/hosts`, restored to `/restore/hosts`. If it prints nothing, both files are the same:

```bash
cd /opt/stacks
sudo diff backrest/restore/hosts/hosts /etc/hosts
```

Only copy back the single files you need. Never copy the whole `etc` folder over the one of a running server, and not onto a new server either. It has the disk, network and user settings of the old machine in it, and the new one may not start or let you in anymore.

### If you want the exact same server back

For that you need an image of the whole disk. For a virtual machine on Proxmox, look at Proxmox Backup Server. For a physical PC, look at a disk imaging tool such as Clonezilla. I haven't tested either of them for this guide. I'd still keep the backups from this guide next to it, because getting one file or one app back is easier with them.

## Error messages

### Test Configuration

Most of these take about half a minute to show up, because restic tries a few times first. The message is long and repeats itself, so look for these words in it:

| It says | What to do |
|---|---|
| `401 Unauthorized` | The storage login is wrong. Check the username and password under Env Vars. If you just made the login, wait 30 seconds and test again |
| it can't find or reach the server | Check the name in the address and that rest-server is running. If the name isn't known on your network, use the IP address |
| `certificate signed by unknown authority` | The `RESTIC_CACERT` line is missing, or the backup box has a different certificate now. Get it again as in part 2, and compare the fingerprints |
| `certificate is valid for backupbox, not ...` | The name or IP address you typed isn't in the certificate. Use one that is, or make a new certificate with the right ones |
| `unable to read root certificate` | The file name in `RESTIC_CACERT` is wrong, or the `certs` line is missing in Backrest's compose file |
| `certificate has expired or is not yet valid` | [Renew it](#renewing-the-certificate). If you just made it, check the date and time on both machines |
| `unexpected HTTP response (400)` | The address starts with `rest:http`. Change it to `rest:https`, and then change the storage password as in [Moving from http to https](#moving-from-http-to-https), because it was already sent in readable form |

Don't use `--insecure-tls` to get past a certificate error. It turns the check off, and then the certificate protects nothing.

### Everything else

| It says | What to do |
|---|---|
| `Missing, empty or too old: last-success` | The last export failed or is more than two hours old. Run `./backup-databases.sh`, read what it says, and start the backup again |
| `container ... is not running` in the export | Start that app, and check its container name with `docker ps` |
| `Stopped: db-exports/... is missing or empty.` | The export wasn't in the backup, or `db-exports` wasn't copied to `/opt/stacks`. Nothing was started or changed |
| `Paperless already has data, skipped.` or `Uptime Kuma already has data, skipped.` | The script didn't change that app. That's normal when you run it a second time. If it says this the first time, the app was started before the script and made its own new database, so your old one isn't loaded |
| `pg_restore: error: could not read from input file` | The Paperless export is damaged. Nothing was loaded. Restore `db-exports` from another backup and run the script again |
| `permission denied` from Docker | Your user isn't in the `docker` group yet, or you haven't logged in again |
| `Permission denied` when you copy a restored file | Put `sudo` in front of `cp` |
| `Host validation failed` in Homepage | Change `HOMEPAGE_ALLOWED_HOSTS` in its compose file to the address in your browser, then run `docker compose up -d` |
| `Bad Request (400)` in Paperless | Change `PAPERLESS_URL` in `docker-compose.env`, then run `docker compose up -d`. `docker compose restart` isn't enough |

## Apps that keep files in a Docker volume, and the official Paperless file

Backrest only sees `/opt/stacks`. If `docker inspect` shows `/var/lib/docker/volumes/...` for files that aren't a database, I move those files into the app's own folder. After that they're backed up and restored like everything else in this guide.

I ran these steps with the official file of Paperless-ngx 3.6.3 and 14 documents, made a backup, and restored it on the new server. All the documents came back. I typed the restore commands by hand there, and the restore script does the same steps. The steps only copy, so your old volumes stay as they were.

The official Paperless file for PostgreSQL has four volumes:

| Volume | What is in it | What to do |
|---|---|---|
| `media` | your documents | move it into the folder |
| `data` | search index and other files | move it into the folder |
| `pgdata` | the live database | leave it, the export covers it |
| `redisdata` | short-lived tasks | leave it |

See what your volumes are called. With the official `.env` file they start with `paperless_`:

```bash
docker volume ls
```

Go to the folder with your Paperless compose file and stop it. Don't add `-v` to this command, because that deletes the volumes.

```bash
docker compose down
```

If the folder isn't in `/opt/stacks` yet, move it there now. Move the whole folder and keep its name, because the hidden `.env` file has to come along. Mine is `paperless-ngx`:

```bash
sudo mv ~/paperless-ngx /opt/stacks/
cd /opt/stacks/paperless-ngx
ls
```

There must not be a folder called `data` or `media` in it yet. Copy both volumes:

```bash
sudo cp -a \
  /var/lib/docker/volumes/paperless_data/_data data
sudo cp -a \
  /var/lib/docker/volumes/paperless_media/_data media
```

In the compose file, under `webserver`, put `./` in front of these two and leave all other lines alone:

```yaml
      - ./data:/usr/src/paperless/data
      - ./media:/usr/src/paperless/media
```

Start it again, sign in, and open a few documents:

```bash
docker compose up -d
```

Run the `docker inspect` command from part 3 again. Both paths have to start with `/opt/stacks` now. Keep the old volumes until you've made a backup and restored a document from it.

The rest of the guide stays the same. The container is still called `paperless-db-1`, and the `pgdata` line under Excludes does no harm. The official file uses port 8000 where mine uses 8010.

The official file also says `paperless-ngx:latest`. I'd write the version you're running in its place, so a restore brings back the same version your export came from.

If `docker ps` shows no Paperless database container, your Paperless uses SQLite, and the Paperless lines in my script don't fit. I haven't tested that setup, so this guide doesn't cover it.

For another app it's the same idea: stop it, copy the volume into its folder, put the folder in its compose file in place of the volume, and start it. I've only done it with Paperless, so check that your app still has everything before you delete an old volume.

## Apps with other databases

Look at the image of the database container in `docker ps`. Each app needs three things: lines in `backup-databases.sh`, its file name in the check, and an exclude if its live database is in `/opt/stacks`. `restore-databases.sh` only knows Paperless and Uptime Kuma, so another app comes back with the commands below, before its first start.

Add the lines above `# Last step`. `MYAPP`, `MYUSER` and `MYDATABASE` are stand-ins. The user and database names are in the app's compose file or its `.env` file.

I ran the PostgreSQL way with Paperless and the SQLite way with Uptime Kuma. I haven't run them with other apps, and I haven't run the MariaDB and MySQL lines at all. Whatever you use, restore it once on a test machine before you rely on it.

### PostgreSQL

```bash
# MYAPP (PostgreSQL)
docker exec MYAPP-db \
  pg_dump -U MYUSER -Fc MYDATABASE > db-exports/myapp.tmp
mv db-exports/myapp.tmp db-exports/myapp.dump
```

On a new server, go into the app's folder, start only its database, wait until it's ready, load the export, and then start the app. `db` is the name of the database service in its compose file:

```bash
docker compose up -d db
until docker exec MYAPP-db \
  pg_isready -h 127.0.0.1; do sleep 1; done
docker exec -i MYAPP-db \
  pg_restore -U MYUSER -d MYDATABASE --exit-on-error \
  < ../db-exports/myapp.dump
docker compose up -d
```

### MariaDB and MySQL

```bash
# MYAPP (MariaDB)
docker exec MYAPP-db \
  sh -c 'mariadb-dump --single-transaction -uroot -p"$MARIADB_ROOT_PASSWORD" MYDATABASE' > db-exports/myapp.tmp
mv db-exports/myapp.tmp db-exports/myapp.dump
```

This reads the root password from the container's own settings, so you don't have to write it in the script. Check what it's called in the app's compose file, because many use `MYSQL_ROOT_PASSWORD` with MariaDB too. For MySQL, also write `mysqldump` in place of `mariadb-dump`.

On a new server, start only the database and wait until `docker logs MYAPP-db` says `ready for connections`. Then load the export and start the app. For MySQL, write `mysql` in place of `mariadb`:

```bash
docker exec -i MYAPP-db \
  sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" MYDATABASE' \
  < ../db-exports/myapp.dump
docker compose up -d
```

### SQLite

SQLite has no container of its own. The database is one file, often ending in `.db` or `.sqlite3`. This only works if the app's container has the `sqlite3` program in it, so check that first:

```bash
docker exec MYAPP sqlite3 --version
```

If it shows a version, add these lines with the right path to the file:

```bash
# MYAPP (SQLite)
docker exec MYAPP sqlite3 /path/to/app.db ".backup /tmp/app.db"
docker cp -q MYAPP:/tmp/app.db db-exports/myapp.tmp
mv db-exports/myapp.tmp db-exports/myapp.db
```

If it says the program isn't found, this way doesn't work for that app, and this guide doesn't cover it.

On a new server, go into the app's folder and copy the file in before the first start, like the script does for Uptime Kuma: `docker compose create`, then `docker cp ../db-exports/myapp.db MYAPP:/path/to/app.db`, then `docker compose up -d`.

### The check

Add the new file name to the `for` line in the hook. With a PostgreSQL app added it looks like this:

```bash
for f in last-success paperless.dump kuma.db myapp.dump; do
```

Run the export and click Backup Now after every change, and look for the new file in the Snapshot Browser.

## Renewing the certificate

See when it runs out, on the backup box:

```bash
openssl x509 -in /opt/rest-server/certs/backupbox.crt -noout -enddate
```

Put a date about a month before that in your calendar, and renew it before it runs out.

On the backup box, make a new one with your own name and IP address in the last line. It replaces both files:

```bash
cd /opt/rest-server
openssl req -x509 -newkey rsa:2048 -nodes \
  -days 3650 \
  -keyout certs/backupbox.key -out certs/backupbox.crt \
  -subj "/CN=backupbox" \
  -addext "subjectAltName=DNS:backupbox,IP:10.32.0.20"
docker compose restart
openssl x509 -in certs/backupbox.crt \
  -noout -fingerprint -sha256
```

The restart is needed, because rest-server only reads the certificate when it starts. `docker compose up -d` doesn't do it here.

Then on every server that backs up to it:

```bash
cd /opt/stacks/backrest
openssl s_client \
  -connect backupbox:8000 \
  </dev/null 2>/dev/null \
  | openssl x509 -out certs/backupbox.crt
openssl x509 -in certs/backupbox.crt \
  -noout -fingerprint -sha256
```

Compare the fingerprints, and click Test Configuration in Backrest once. Backrest doesn't need a restart for this. Your old backups open like before, because the certificate only protects the connection.

I also let one run out to see what happens. Test Configuration said `certificate has expired`. Backup Now didn't show an error: after 11 minutes it still said Backup in progress, and no backup was made. I didn't wait to see how it ends. So don't count on Backrest to tell you. If it happened to you, renew the certificate as above, and then run `docker compose restart` in `/opt/stacks/backrest` too, because a backup that's already hanging doesn't pick up the new certificate.

## Moving from http to https

If you set up rest-server without HTTPS before, you keep your backups.

1. On the backup box, make the certificate as in [part 1](#the-certificate). Add the `tls` lines and the `certs` line to your compose file, and run `docker compose up -d`.
2. On the Docker server, get the certificate and compare it as in [part 2](#get-the-certificate-and-compare-it). Add the `certs` line to Backrest's compose file and run `docker compose up -d`.
3. In Backrest, click the repository and then Edit Repo. Change `rest:http` to `rest:https`, and add the line `RESTIC_CACERT=/certs/backupbox.crt` under Env Vars. Test it and submit it. Backrest warns you that the new address must be the same repository, and it is.

All of your old backups are still in the list.

Then change the storage password. The old one has been going over your network in readable form. On the backup box, use your own username:

```bash
docker exec -it rest-server create_user homeserver
```

If the login already exists, this gives it a new password. I tested the change with `htpasswd`, the program that `create_user` runs. Type the new password twice, and put it into `RESTIC_REST_PASSWORD` in Edit Repo. Wait 30 seconds before you test it, and update it in your password manager. The repository password stays the same.

## Protecting Backrest's own page

The page on port 9898 is plain HTTP, so someone listening on your network could read its login. I close it by letting the page answer only on the server itself, and opening it through SSH, which is encrypted.

In `/opt/stacks/backrest/compose.yaml`, change the port line:

```yaml
      - 127.0.0.1:9898:9898
```

```bash
docker compose up -d
```

`http://homeserver:9898` doesn't answer anymore. To open Backrest, run this on your own computer, with your own user and server name:

```bash
ssh -N -L 9898:localhost:9898 your-user@homeserver
```

It looks like nothing happens after you sign in. Leave that window open and go to `http://localhost:9898`. Close the window when you're done. The nightly backups don't need it.

## What this doesn't cover

A fire or a theft can take both machines, so keep one more copy of anything you can't replace somewhere else.

The storage login is saved in Backrest and can also delete backups, so somebody who takes over the Docker server could do that too. rest-server has an append-only mode against this. I haven't tested it, and cleaning up old backups has to be done differently with it.

Every few months, restore one file as in part 5, so you know it still works.


Backrest add repo error fix (UI BUG FOR SCHEMA: VERSION 7):

TLS, authentication, and --private-repos routing to rest:https://homeserver:***@192.168.1.227:8000/homeserver/ are all working now. Fatal: repository does not exist: unable to open config file: <config/> does not exist simply means the repository has not been initialized yet.


Initialize and Register the Repository(mAIN Docker Server/Arch):

```bash

docker exec -it backrest /bin/restic --insecure-tls -r 'rest:https://homeserver:akwasi123@192.168.1.227:8000/homeserver/' init
```
This server ip is from rest-server(Proxmox Lxc). Change the IP when needed.


Verification: Prompts for a restic repository encryption password (keep this separate from backrest psswd), confirms it twice, and prints
created restic repository ....

Confirm restic can read the new config
Verify repo:

```bash
docker exec -it backrest /bin/restic --insecure-tls -r 'rest:https://homeserver:akwasi123@192.168.1.227:8000/homeserver/' cat config
```

Verification: Prints the repository config JSON instead of <config/> does not exist.

3.Add the repository in Backrest:Backrest UI.Repo URI: rest:[https://homeserver:akwasi123@192.168.1.227:8000/homeserver/](https://homeserver:akwasi123@192.168.1.227:8000/homeserver/)Password: The restic repository encryption password you just created in Step 1.Flags / Env: Add --insecure-tls (or mount backupbox.crt into ./certs and set SSL_CERT_FILE=/certs/backupbox.crt so you can drop --insecure-tls).Verification: Backrest saves the repo and Check / Stats succeeds without 401, 400, or cat failed errors. Or bypass this and skip to config.json FIX.





1. Stop Backrest (Arch-server/Main Docker Server):

```bash
cd /home/nana/docker/backrest
docker compose stop
```

2. Edit config.json
Open /home/nana/docker/backrest/config/config.json with nano (use sudo or doas since it's owned by root):

```bash

sudo nano /home/nana/docker/backrest/config/config.json
```

Add the "repos" block right before the final } (make sure there is a comma after the closing } of "sync"):

```json

{
  "modno": 1,
  "version": 7,
  "instance": "homeserver",
  "auth": {
    "users": [
      {
        "name": "nana",
        "passwordBcrypt": "JDJhJDEwJHBxZ1FmWDJVOHhrSkRUdDE4Z1J6Zy5DanU2L1BSeWVERzBwU3ZrWmFvWEJNb0lhN285c3pH"
      }
    ]
  },
  "sync": {
    "identity": {
      "keyId": "ed25519.S5nDXH_KZk4dtZYahI86BDHV_p71ZEkA6fSUKQn1oq0",
      "ed25519priv": "+jcBhsHZLc59uRG7eoA8hjyu5xpmgxuzg7KW7dsg9X0",
      "ed25519pub": "8F4RU6I2mDTG3GhTGXdB6OIbZ8jJics3+CpImUbZrg8"
    }
  },
  "repos": [
    {
      "id": "backupbox",
      "uri": "rest:https://homeserver:akwasi123@192.168.1.227:8000/homeserver/",
      "password": "YOUR_RESTIC_ENCRYPTION_PASSWORD",
      "env": [
        "SSL_CERT_FILE=/certs/backupbox.crt"
      ]
    }
  ]
}

```

NOTE: Replace YOUR_RESTIC_ENCRYPTION_PASSWORD with the repository encryption password you chose during restic init

3. Validate JSON & Start Backrest:

```bash

sudo python3 -m json.tool /home/nana/docker/backrest/config/config.json > /dev/null
docker compose start

```

If python3 -m json.tool prints nothing, the JSON syntax is valid. Open the Backrest UI, click on backupbox, and run Stats or Check—it should read c8d96ebd09 cleanly without any unknown field error.


Backup Plan:


Because your compose.yaml mounts /home/nana/docker/ to /stacks:ro inside the Backrest container, Backrest will back up all your Docker stacks (including technitium-dns1, technitium-dns2, Traefik, Authelia, CrowdSec, and Backrest's own config) in one plan. The main things to get right are excluding Backrest's own hot cache/tmp files (which bloat repos and cause warnings) and setting a sane GFS (Grandfather-Father-Son) retention policy so rest-server on the Proxmox LXC stays lean.

1. Plan Settings (in Backrest UI → Add Plan)

Field       Recommended Value                       Why

Plan ID         `arch-stacks`                       Clear, single-purpose name for the /stacks mount.

Repo            `backupbox`                         Targets your initialized c8d96ebd09 repo on 192.168.1.227:8000

Paths            `/stacks`                          Matches your read-only bind mount - /home/nana/docker/:/stacks:ro

Schedule (Cron)  `0 3 * * *`                        Runs daily at 3:00 AM America/Chicago (low I/O window).

Backup Flags     `--one-file-system`                Prevents accidentally crossing into nested bind mounts or virtual filesystems if   

                                                    you add any later.


Exclusions (Exclude Patterns)
Backrest passes these directly to restic --exclude. Paste these one per line to skip volatile caches, temp files, and redundant runtime data:

```bash

/stacks/backrest/cache
/stacks/backrest/tmp
/stacks/backrest/restore
**/cache/**
**/tmp/**
**/logs/*.log
**/*.sock
**/*.pid
```

Why skip backrest/cache and backrest/tmp: Those hold restic's own index cache and scratch files—backing them up wastes space and triggers file-changed-during-read warnings.

Note on SQLite/Databases: For stacks with active SQLite databases (like Backrest's oplog in /stacks/backrest/data or Authelia/CrowdSec state), backing them up live usually works, but adding a quick pre-backup hook or keeping a periodic dump ensures zero mid-write corruption.


Retention Policy (Retention Policy in the Plan)
Use a standard GFS (count-based) policy so you can roll back a bad config change from this week or recover a deleted stack from months ago without filling up the LXC disk:


Prune & Check Schedule (on the backupbox Repo settings)
Retention (forget) only removes snapshot pointers—prune actually frees disk space on 192.168.1.227. Configure these on the backupbox repo itself:

Prune Policy: Run Weekly (e.g., Sundays at 4:00 AM — 0 4 * * 0, after the 3:00 AM backup finishes) with Max Unused: 10% so restic doesn't repack unnecessarily on small changes.

Check Policy: Run Monthly (e.g., 0 5 1 * *) with a small data subset (5% or default metadata check) to verify repository integrity and catch silent disk corruption on the LXC.
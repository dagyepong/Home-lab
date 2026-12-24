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
    - [Install \& Schedule with cronie](#install--schedule-with-cronie)
  - [5. Get one file back](#5-get-one-file-back)
  - [6. Rebuild everything on a new server](#6-rebuild-everything-on-a-new-server)
    - [Docker and Backrest](#docker-and-backrest)
    - [The old backups](#the-old-backups)
    - [Restore files](#restore-files)
    - [The new name](#the-new-name)
    - [Homepage](#homepage)
    - [Paperless-ngx and Uptime Kuma](#paperless-ngx-and-uptime-kuma)
  - [What about the whole server?](#what-about-the-whole-server)
    - [Let Backrest see the two folders](#let-backrest-see-the-two-folders)
    - [A second plan](#a-second-plan)
  - [Renewing the certificate](#renewing-the-certificate)
  - [Moving from http to https](#moving-from-http-to-https)
  - [Protecting Backrest's own page](#protecting-backrests-own-page)
  - [What this doesn't cover](#what-this-doesnt-cover)
  - [Backrest add repo error fix (UI BUG FOR SCHEMA: VERSION 7):](#backrest-add-repo-error-fix-ui-bug-for-schema-version-7)
  - [Initialize and Register the Repository(MAIN Docker Server/Arch):](#initialize-and-register-the-repositorymain-docker-serverarch)
  - [Backup Plan:](#backup-plan)
  - [Exclusions (Exclude Patterns)](#exclusions-exclude-patterns)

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
| Repository URI | `rest:https://homeserver:psswd@192.168.1.227:8000/homeserver/` |
| Password | the repository password, a new long one |

The last part of the address is the username from `create_user`, because that login can only use the folder with its own name.

Save the repository password right away. It's what encrypts your backups, and nobody can reset it for you.

Under Env Vars, click Add for each of these three lines:

```
SSL_CERT_FILE=/certs/backupbox.crt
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
- the repository address, `rest:https://homeserver:psswd@192.168.1.227:8000/homeserver/`
- Backrest's `compose.yaml`

You don't have to save the certificate, because a new server gets it from the backup box again. I'd keep a copy of its fingerprint with the rest, so you can compare it. You can also read it on the backup box whenever you need it.

## 3. Prepare the databases

Run backup-database.sh at 2:30 AM (30 2 * * *) via cronie so it has a 30-minute buffer before the 3:00 AM arch-stacks Backrest snapshot. Your check-exports.sh hook checks that files are under 2 hours old (-mmin -120), so a 2:30 AM export stays well inside the freshness window while giving pg_dump and SQLite backups plenty of time to finish.


Because backup-database.sh uses set -euo pipefail and removes last-success at the top, a failed export stops before writing last-success. When check-exports.sh runs at 3:00 AM with ON_ERROR_CANCEL, Backrest aborts the snapshot instead of uploading a half-baked or stale export.

### Install & Schedule with cronie

Install backup-database.sh and make sure PATH includes docker and sqlite3 (since cronie runs with a minimal environment):

```bash

sudo install -m 750 /home/nana/docker/backrest/backup-database.sh /usr/local/bin/backup-database.sh
```

Add the crontab entry (using doas or root's crontab since the script calls docker and reads /home/nana/docker database files):

```bash

sudo crontab -e
```

Add:

```bash

SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

30 2 * * * /usr/local/bin/backup-database.sh >> /var/log/backrest-db-export.log 2>&1
```

Confirm cronie is active on your Arch host:

```bash

systemctl status cronie --no-pager
```


## 5. Get one file back

I deleted `services.yaml`, the file with the links on my Homepage dashboard. Only do this after you've seen the file in your backup.

```bash
cd /home/nana/docker/homepage/config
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
cd /home/nana/docker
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
sudo mkdir -p /home/nana/docker/backrest
cd /home/nana/docker/backrest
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

### Restore files

Stage the restored files into /home/nana/docker while excluding backrest/ (and adjust the stack directory names to match what you actually run, such as authelia, crowdsec, paperless-ngx, uptime-kuma):

```bash

cd /home/nana/docker
R=backrest/restore/everything/stacks

doas cp -a \
  "$R"/db-exports \
  "$R"/paperless-ngx \
  "$R"/uptime-kuma \
  "$R"/authelia \
  "$R"/crowdsec \
  .
  ```

  Verification: ls -la /home/nana/docker/db-exports/last-success exists and matches the snapshot date.3.Run restore-database.sh before starting all apps:Database import.Execute your restore script so PostgreSQL (paperless-ngx) and SQLite databases (uptime-kuma, authelia, crowdsec) are populated before app containers boot against empty volumes:

  ```bash
  sudo /usr/local/bin/restore-database.sh
```

Verification: Output reports databases restored (or skipped where data already existed) and exits 0.4.Remove the temporary /restore/everything staging tree:Cleanup.Once every container is healthy and verified, remove the extracted copy so you don't duplicate gigabytes of data on disk:

```bash
sudo rm -rf /home/nana/docker/backrest/restore/everything
```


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
cd /home/nana/docker/homepage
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


## Backrest add repo error fix (UI BUG FOR SCHEMA: VERSION 7):

TLS, authentication, and --private-repos routing to rest:https://homeserver:***@192.168.1.227:8000/homeserver/ are all working now. Fatal: repository does not exist: unable to open config file: <config/> does not exist simply means the repository has not been initialized yet.


## Initialize and Register the Repository(MAIN Docker Server/Arch):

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


## Backup Plan:


Because your compose.yaml mounts /home/nana/docker/ to /stacks:ro inside the Backrest container, Backrest will back up all your Docker stacks (including technitium-dns1, technitium-dns2, Traefik, Authelia, CrowdSec, and Backrest's own config) in one plan. The main things to get right are excluding Backrest's own hot cache/tmp files (which bloat repos and cause warnings) and setting a sane GFS (Grandfather-Father-Son) retention policy so rest-server on the Proxmox LXC stays lean.

1. Plan Settings (in Backrest UI → Add Plan)

Field       Recommended Value                       Why

Plan ID         `arch-stacks`                       Clear, single-purpose name for the /stacks mount.

Repo            `backupbox`                         Targets your initialized c8d96ebd09 repo on 192.168.1.227:8000

Paths            `/stacks`                          Matches your read-only bind mount - /home/nana/docker/:/stacks:ro

Schedule (Cron)  `0 3 * * *`                        Runs daily at 3:00 AM America/Chicago (low I/O window).

Backup Flags     `--one-file-system`                Prevents accidentally crossing into nested bind mounts or virtual filesystems if   

                                                    you add any later.


## Exclusions (Exclude Patterns)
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
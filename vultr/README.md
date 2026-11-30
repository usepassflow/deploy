# Passflow on Vultr

Vultr has no deploy button. [`cloud-init.sh`](cloud-init.sh) sets up a server for you. Docker runs Passflow, and Caddy serves it over https with its own certificate. The script needs Ubuntu LTS (tested on 24.04 LTS x64 with Passflow v0.85.0) and installs Docker from Ubuntu's `docker.io` package.

1. Create a Vultr Managed Database for PostgreSQL, or use Neon or Supabase. Copy its connection URL.
2. In Network > Reserved IPs, create a reserved IP in the [location](https://docs.vultr.com/products/network/reserved-ips/provisioning) you want for the server. Point your domain's DNS A record at it.
3. Copy `cloud-init.sh` and fill in the three values at the top:
   - `DOMAIN`: the host name only, such as `auth.example.com`. No `https://`, path or port.
   - `DATABASE_URL`: the URL from step 1. It must have `sslmode=require` (or `verify-ca`, `verify-full`) in its query, such as `postgresql://<user>:<password>@<host>:<port>/<database>?sslmode=require`. Without it the connection may fall back to plain text, so the script refuses to run.
   - `PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS`: your first admin sign-in, as `email:password`. No comma in the password.

   Each value must be on one line, with no space at the start or end. The script checks the values before it changes anything.
4. Deploy a Vultr Cloud Compute server with 1 GB RAM or more, in the same location. Choose these in the form:
   - Operating system: Ubuntu 24.04 LTS x64. The form's default is Ubuntu 26.10.
   - On Deploy > Configure, Server Settings > IP Address: the reserved IP from step 2.
   - On the same page, under Additional Features: turn on Cloud-Init User-Data and paste the script.
   - Automatic Backups are on by default and cost extra. Keep them or turn them off.

   The test server had no firewall group attached.
5. Add the server's IP to the database's trusted sources.
6. Open `https://<domain>/adminpanel` and follow [Sign in the first time](../README.md#sign-in-the-first-time).

   Logs: `docker logs passflow` and `docker logs caddy`. The setup log is `/var/log/cloud-init-output.log`.
7. Remove the sign-in after you add a passkey. This starts the same image again, without pulling a new one:
   ```sh
   sudo sed -i '/^PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS=/d' /etc/passflow/passflow.env
   IMAGE="$(sudo docker inspect --format '{{.Config.Image}}' passflow)"
   sudo docker rm -f passflow
   sudo docker run -d --name passflow --network passflow --restart unless-stopped \
     --env-file /etc/passflow/passflow.env "$IMAGE"
   ```

## Cost

In November 2026, `vc2-1c-1gb` in New York (NJ) showed $5 a month, plus $1 for Automatic Backups: $6.00. The database is extra. A reserved IP is billed separately: the form showed $0.004 an hour while it is not attached to a server. Delete it if you stop using it.

## Updates

The script pins `docker.io/passflow/passflow:v0.100.1`. To update, pick a newer release from the [tags on Docker Hub](https://hub.docker.com/r/passflow/passflow/tags) and run:

```sh
IMAGE="docker.io/passflow/passflow:<tag>"
sudo docker pull "$IMAGE"
sudo docker rm -f passflow
sudo docker run -d --name passflow --network passflow --restart unless-stopped \
  --env-file /etc/passflow/passflow.env "$IMAGE"
```

## User-data stays on the server

The script and its values stay readable on the server, in `/var/lib/cloud/instance/user-data.txt` and through the metadata service. After setup, remove the emergency sign-in as in step 7. Consider changing the database password too.

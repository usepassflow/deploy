# Passflow on Vultr

Vultr has no deploy button. [`cloud-init.sh`](cloud-init.sh) sets up a server for you. Docker runs Passflow, and Caddy serves it over https with its own certificate.

1. Create a Vultr Managed Database for PostgreSQL, or use Neon or Supabase. Copy its connection URL.
2. Create a DNS A record for your domain. You point it at the server in step 4, once you know its IP.
3. Copy `cloud-init.sh` and fill in the three values at the top:
   - `DOMAIN`: the host name only, such as `auth.example.com`.
   - `DATABASE_URL`: the URL from step 1.
   - `PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS`: your first admin sign-in, as `email:password`. No comma in the password.
4. Deploy a Vultr Cloud Compute server (Ubuntu LTS, 1 GB RAM or more). Under Additional Features, turn on Cloud-Init User-Data and paste the script. Point the A record at the server's IP.
5. Add the server's IP to the database's trusted sources.
6. Open `https://<domain>/adminpanel` and follow [Sign in the first time](../README.md#sign-in-the-first-time).

   Logs: `docker logs passflow` and `docker logs caddy`. The setup log is `/var/log/cloud-init-output.log`.
7. Remove the sign-in after you add a passkey:
   ```sh
   sudo sed -i '/^PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS=/d' /etc/passflow/passflow.env
   sudo docker rm -f passflow
   sudo docker run -d --name passflow --network passflow --restart unless-stopped \
     --env-file /etc/passflow/passflow.env docker.io/passflow/passflow:latest
   ```
   To update Passflow, run `sudo docker pull docker.io/passflow/passflow:latest`, then the last two commands.

## User-data stays on the server

The script and its values stay readable on the server, in `/var/lib/cloud/instance/user-data.txt` and through the metadata service. After setup, remove the emergency sign-in as in step 7. Consider changing the database password too.

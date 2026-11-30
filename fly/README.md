# Passflow on Fly.io

Fly.io has no deploy button. These commands set up Passflow with `flyctl`.

Passflow keeps its settings in a Tigris bucket and its data in Postgres.

1. Install `flyctl` and sign in:
   ```sh
   fly auth login
   ```
2. Get the config:
   ```sh
   mkdir passflow && cd passflow
   curl -fsSLO https://raw.githubusercontent.com/usepassflow/deploy/main/fly/fly.toml
   ```
3. Create the app without deploying:
   ```sh
   fly launch --copy-config --no-deploy --ha=false --name <your-app-name>
   ```
   The image comes from `[build] image`, pinned to a Passflow release. Your address will be `https://<your-app-name>.fly.dev`.
4. Create the settings bucket. This sets `BUCKET_NAME`, `AWS_ENDPOINT_URL_S3`, `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` on the app:
   ```sh
   fly storage create
   ```
5. Add a database. Pick one:
   - Fly Managed Postgres, in the app's region:
     ```sh
     fly mpg create
     fly mpg attach <cluster-id>
     ```
     `attach` sets `DATABASE_URL`. Fly says SSL is on by default for all Managed Postgres connections.
   - Neon or Supabase. Type the URL into stdin so it stays out of your shell history:
     ```sh
     fly secrets import
     DATABASE_URL=postgresql://<user>:<password>@<host>:<port>/<database>?sslmode=require
     ```
     Then press Ctrl-D. Keep `sslmode=require` (or `verify-full`) in the URL. Neon's URL already has it. For Supabase, use the session pooler URL on port 5432 and add it.
6. Set the first admin sign-in the same way. Run `fly secrets import`, type the line below, then press Ctrl-D:
   ```
   PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS=you@example.com:<password>
   ```
   The password must not contain a comma.
7. Deploy. `--ha=false` is needed here too: without it, the first deploy makes two machines. One is cheaper.
   ```sh
   fly deploy --ha=false
   ```
8. Open `https://<your-app-name>.fly.dev/adminpanel` and follow [Sign in the first time](../README.md#sign-in-the-first-time).
9. After you add a passkey, remove the sign-in. This restarts the machines:
   ```sh
   fly secrets unset PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS
   ```
10. More machines later:
    ```sh
    fly scale count 2
    ```
    Servers that start together take turns setting up the database.

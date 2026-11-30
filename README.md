# Passflow deploy templates

Deploy Passflow, a source-available auth server, on a platform you already use.

## Deploy

| Platform | Button | Database | Settings and keys stored in | Rough cost per month |
|---|---|---|---|---|
| Render | [![Deploy to Render](https://render.com/images/deploy-to-render-button.svg)](https://render.com/deploy?repo=https://github.com/usepassflow/deploy) | Render Postgres (basic-256mb) | Postgres | about $13 |
| DigitalOcean | [![Deploy to DO](https://www.deploytodo.com/do-btn-blue.svg)](https://cloud.digitalocean.com/apps/new?repo=https://github.com/usepassflow/deploy/tree/main) | your managed cluster `passflow-db` | Postgres | about $27 |
| Vercel | [![Deploy with Vercel](https://vercel.com/button)](https://vercel.com/new/clone?repository-url=https%3A%2F%2Fgithub.com%2Fusepassflow%2Fdeploy%2Ftree%2Fmain%2Fvercel&project-name=passflow&repository-name=passflow&env=PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS&envDescription=Your%20first%20admin%20sign-in%2C%20typed%20as%20email%3Apassword.%20Remove%20it%20after%20you%20add%20a%20passkey.&envLink=https%3A%2F%2Fgithub.com%2Fusepassflow%2Fdeploy%23sign-in-the-first-time&stores=%5B%7B%22type%22%3A%22integration%22%2C%22integrationSlug%22%3A%22neon%22%2C%22productSlug%22%3A%22neon%22%2C%22protocol%22%3A%22storage%22%7D%5D) | Neon (created for you) | Postgres | $0 on Hobby (personal use), $20 on Pro |
| Fly.io | [commands](fly/README.md) | Fly Managed Postgres, Neon or Supabase | Tigris bucket | about $8 |
| Koyeb | [![Deploy to Koyeb](https://www.koyeb.com/static/images/deploy/button.svg)](https://app.koyeb.com/deploy?type=docker&name=passflow&image=docker.io%2Fpassflow%2Fpassflow%3Av0.100.1&ports=8765%3Bhttp%3B%2F&env%5BPORT%5D=8765&env%5BDATABASE_URL%5D=REQUIRED&env%5BPASSFLOW_EMERGENCY_LOGIN_CREDENTIALS%5D=REQUIRED) | Neon or Supabase (you paste the URL) | Postgres | Pro plan, from $29 for new accounts |
| Railway | [![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/deploy/passflow?utm_medium=integration&utm_source=template&utm_campaign=generic) ([spec](railway/README.md)) | Railway Postgres | Railway bucket | from $5 ([Hobby plan](https://docs.railway.com/pricing/plans), usage over $5 is extra) |
| Railway | [![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/deploy/passflow-with-your-own-postgres?utm_medium=integration&utm_source=template&utm_campaign=generic) ([spec](railway/README.md)) | Neon or Supabase (you paste the URL) | Railway bucket | from $5 ([Hobby plan](https://docs.railway.com/pricing/plans), usage over $5 is extra) |
| Vultr | [script](vultr/README.md) | Vultr Managed Database, Neon or Supabase | Postgres | about $20 |

Costs are rough, from each platform's pricing page in November 2026. Check before you deploy.

Every template runs the same pinned image, `docker.io/passflow/passflow:v0.100.1`. It listens on port 8765 and answers health checks at `/ping`.

Passflow keeps an activity log in its own Postgres and deletes entries after 90 days. The admin panel's Event logs tab shows the sign-ins. To change the 90 days, set `retention_days` on the logger in the settings (`-1` keeps everything).

## Before you click

**DigitalOcean.** Create a managed PostgreSQL cluster named `passflow-db` first. Use the control panel, or run:

```sh
doctl databases create passflow-db --engine pg --version 17 --size db-s-1vcpu-1gb --region <region> --num-nodes 1
```

Wait until the cluster is online. Deploy the app in the same region. The button does not attach the cluster for you: the review page shows no database, only "Create dev database" and "Attach DigitalOcean database". Click "Attach DigitalOcean database", pick `passflow-db`, and leave "Add app as a trusted source" ticked. That closes the database to everything but the app. Then replace `<REQUIRED>` with your first admin sign-in.

Trusted sources block every other connection, so if you connect from your machine, add your own IP under Databases, `passflow-db`, Network Access.

The template sets `CLIENT_IP_HEADER`, so Passflow records the visitor's address.

The cluster costs about $15 a month ($13 for the node, $2.15 for storage) and the app $12: about $27 in total.

**Koyeb.** New Koyeb accounts get no free plan: they need a card and the Pro plan. Replace both `REQUIRED` values on the review page before you deploy. The database URL must have `sslmode=require` (or `verify-full`). For the sign-in, a Koyeb Secret (`{{ secret.NAME }}`) keeps it out of the plain variable list. After the deploy, set the service health check to HTTP `/ping` on port 8765 in the service settings.

**Vercel.** The Neon step creates the database for you. The template runs Passflow in Vercel's Washington, D.C., USA (East) `iad1` region, so pick Neon's US East (N. Virginia) `aws-us-east-1` region when the button asks. A database far from the app makes the first start time out, because the first start sets up the database over many round trips, and it slows every request after that. If the first request still answers `500 FUNCTION_INVOCATION_FAILED`, wait a minute and reload: the setup finishes over the next starts. The Neon step also ticks its Auth option by default. Passflow doesn't need it, so you can untick it.

**Render.** The template sets an empty IP allow list on the database. That blocks every connection from outside Render.

The template sets `CLIENT_IP_HEADER`, so Passflow records the visitor's address.

Render needs a card on file for the paid plans, and the Blueprint page shows no price. The template uses Starter ($7) and Basic-256mb ($6): about $13 a month.

The placeholders `REQUIRED` and `<REQUIRED>` are not usable values. If you leave one in place, the server stops at start and says why. It never starts with a default sign-in, and it never starts with an empty database setting.

## Sign in the first time

1. When you deploy, type `PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS` as `email:password`, for example `you@example.com:<password>`. Use a long password with no comma.
2. Open `https://<your-address>/adminpanel` and sign in with that email and password.
3. Add a passkey to your account.
4. Delete `PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS` in the platform's settings and redeploy. The redeploy runs the same image tag as before:
   - Render: the service's Environment page.
   - DigitalOcean: the app's Settings.
   - Vercel: Settings, then Environment Variables. Then Redeploy.
   - Fly.io: `fly secrets unset PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS`.
   - Koyeb: the service's Settings. Then Redeploy.
   - Railway: the service's Variables.
   - Vultr: see [its README](vultr/README.md).

## Environment variables

| Variable | Who sets it | Render | DigitalOcean | Vercel | Fly.io | Koyeb | Railway | Vultr |
|---|---|---|---|---|---|---|---|---|
| `DATABASE_URL` | template or you | from the Render database | `${passflow-db.DATABASE_URL}` | Neon store | `fly mpg attach` or `fly secrets import` | you replace `REQUIRED` | `${{Postgres.DATABASE_URL}}`, or you paste it | script variable |
| `PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS` | you, as `email:password`, kept secret | prompt | you replace `<REQUIRED>` | prompt | `fly secrets import` | you replace `REQUIRED` | required input | script variable |
| `PASSFLOW_PUBLIC_URL` | template, or you later | not set (`RENDER_EXTERNAL_URL`) | `${APP_URL}` | not set (`VERCEL_PROJECT_PRODUCTION_URL`) | not set (`FLY_APP_NAME`) | not set (`KOYEB_PUBLIC_DOMAIN`) | not set (`RAILWAY_PUBLIC_DOMAIN`) | `https://$DOMAIN` |
| `PORT` | template | `8765` | from `http_port` 8765 | `80` (Dockerfile) | `8765` | `8765` | `8765` | not set (8765) |
| `BUCKET_NAME`, `AWS_ENDPOINT_URL_S3`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | platform | – | – | – | `fly storage create` | – | `${{Bucket.*}}` | – |
| `AWS_REGION` | template | – | – | – | not set (`auto`) | – | `auto` | – |
| `CLIENT_IP_HEADER` | template | `CF-Connecting-IP` | `do-connecting-ip` | not set | `Fly-Client-IP` | not set | `X-Real-IP` | not set |

`DATABASE_URL` must be a `postgres://` or `postgresql://` URL with a host. If it is not set at all, Passflow runs demo settings in memory and keeps nothing. The templates never leave it empty.

When only `DATABASE_URL` is set, settings live in Postgres. When `BUCKET_NAME` and `AWS_ENDPOINT_URL_S3` are set too, settings live in the bucket.

Optional:

- `PASSFLOW_DATA_ENCRYPTION_KEY`: needed before you add an identity provider connection. Base64 of at least 32 bytes.
- `TRUSTED_PROXY_IPS`: the proxies whose forwarding headers Passflow trusts. It replaces the default private ranges, so list them too. Set it for an intranet install.

Database URL tips:

- A URL you paste (Vultr, Koyeb, Railway with your own Postgres, Fly.io with Neon or Supabase) must have `sslmode=require` or `sslmode=verify-full` in its query. Without it the connection may fall back to plain text.
- Supabase: use the session pooler URL (port 5432) and add `?sslmode=require`. On port 6543, add `&default_query_exec_mode=exec` too.
- Neon: paste the pooled URL as Neon gives it. It already has `sslmode=require`.

When the platform sets the URL for you:

- Render: the template uses the internal URL. Render's internal connections support TLS but do not require it.
- DigitalOcean: managed PostgreSQL requires TLS for all connections.
- Vercel: Neon requires TLS for all connections.
- Fly.io: Fly turns SSL on by default for all Managed Postgres connections.

## Where settings and keys live

The settings, password pepper, 2FA key and signing key are stored in the config store, next to your data. That is the same database, or the same bucket. Anyone with a copy of that database or bucket has them.

This is good enough for a one-click install. For production, keep the settings in a separate store such as AWS SSM.

## First start

Servers that start together take turns setting up Postgres. The Fly.io, Vultr and Railway templates set a restart policy. On the other platforms, if the server stays down, redeploy.

## Change the address

Set `PASSFLOW_PUBLIC_URL`. A host name alone is fine; https is assumed. The platform's own address is used only on the first start.

## Updates

The templates pin one Passflow release, `v0.100.1`. A redeploy runs the same version again. To update, change the tag to a newer release from the [tags on Docker Hub](https://hub.docker.com/r/passflow/passflow/tags), then redeploy:

- Render: the service's Settings, Image URL. Then Manual Deploy.
- DigitalOcean: the app's Settings, the `passflow` component, Source. Change the tag and save.
- Vercel: the `FROM` line of `Dockerfile` in your copy of the repo. Push the change.
- Fly.io: `[build] image` in `fly.toml`. Then `fly deploy`.
- Koyeb: the service's Settings, Docker image. Then Redeploy.
- Railway: the `Passflow` service's Settings, Source image.
- Vultr: see [its README](vultr/README.md#updates).

## Releasing

For maintainers: when the pinned version here moves, edit both Railway templates to the new image tag and deploy one from scratch. Keep the full version tag as the pin. A minor tag such as `0.100` moves with each patch, so a redeploy could run a different version.

## License

The templates in this repo are under the [MIT License](LICENSE). The Passflow server image they deploy is under the Passflow Commercial Source License (source-available). The Passflow name and logo are not covered by the MIT License.

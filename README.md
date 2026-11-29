# Passflow deploy templates

Deploy Passflow, a source-available auth server, on a platform you already use.

## Deploy

| Platform | Button | Database | Settings and keys stored in | Rough cost per month |
|---|---|---|---|---|
| Render | [![Deploy to Render](https://render.com/images/deploy-to-render-button.svg)](https://render.com/deploy?repo=https://github.com/usepassflow/deploy) | Render Postgres (basic-256mb) | Postgres | about $13 |
| DigitalOcean | [![Deploy to DO](https://www.deploytodo.com/do-btn-blue.svg)](https://cloud.digitalocean.com/apps/new?repo=https://github.com/usepassflow/deploy/tree/main) | your managed cluster `passflow-db` | Postgres | about $25 |
| Vercel | [![Deploy with Vercel](https://vercel.com/button)](https://vercel.com/new/clone?repository-url=https%3A%2F%2Fgithub.com%2Fusepassflow%2Fdeploy%2Ftree%2Fmain%2Fvercel&project-name=passflow&repository-name=passflow&env=PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS&envDescription=Your%20first%20admin%20sign-in%2C%20typed%20as%20email%3Apassword.%20Remove%20it%20after%20you%20add%20a%20passkey.&envLink=https%3A%2F%2Fgithub.com%2Fusepassflow%2Fdeploy%23sign-in-the-first-time&stores=%5B%7B%22type%22%3A%22integration%22%2C%22integrationSlug%22%3A%22neon%22%2C%22productSlug%22%3A%22neon%22%2C%22protocol%22%3A%22storage%22%7D%5D) | Neon (created for you) | Postgres | $0 on Hobby (personal use), $20 on Pro |
| Fly.io | [commands](fly/README.md) | Fly Managed Postgres, Neon or Supabase | Tigris bucket | about $8 |
| Koyeb | [![Deploy to Koyeb](https://www.koyeb.com/static/images/deploy/button.svg)](https://app.koyeb.com/deploy?type=docker&name=passflow&image=docker.io%2Fpassflow%2Fpassflow%3Alatest&ports=8765%3Bhttp%3B%2F&env%5BPORT%5D=8765&env%5BDATABASE_URL%5D=REQUIRED&env%5BPASSFLOW_EMERGENCY_LOGIN_CREDENTIALS%5D=REQUIRED) | Neon or Supabase (you paste the URL) | Postgres | $0 to $6 |
| Railway | [spec](railway/README.md) | Railway Postgres | Railway bucket | from $5 |
| Railway | [spec](railway/README.md) | Neon or Supabase (you paste the URL) | Railway bucket | from $5 |
| Vultr | [script](vultr/README.md) | Vultr Managed Database, Neon or Supabase | Postgres | about $20 |

Costs are rough, from each platform's pricing page in November 2026. Check before you deploy.

Every template runs the same image, `docker.io/passflow/passflow:latest`. It listens on port 8765 and answers health checks at `/ping`.

## Before you click

**DigitalOcean.** Create a managed PostgreSQL cluster named `passflow-db` first. Use the control panel, or run:

```sh
doctl databases create passflow-db --engine pg --version 17 --size db-s-1vcpu-1gb --region <region> --num-nodes 1
```

Wait until the cluster is online. Deploy the app in the same region. On the review page, click Attach Database and pick `passflow-db`. Then replace `<REQUIRED>` with your first admin sign-in.

**Koyeb.** Replace both `REQUIRED` values on the review page before you deploy. For the sign-in, a Koyeb Secret (`{{ secret.NAME }}`) keeps it out of the plain variable list. After the deploy, set the service health check to HTTP `/ping` on port 8765 in the service settings.

**Vercel.** The Neon step creates the database for you.

The placeholders `REQUIRED` and `<REQUIRED>` are not usable values. If you leave one in place, the server stops at start and says why. It never starts with a default sign-in, and it never starts with an empty database setting.

## Sign in the first time

1. When you deploy, type `PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS` as `email:password`, for example `you@example.com:<password>`. Use a long password with no comma.
2. Open `https://<your-address>/adminpanel` and sign in with that email and password.
3. Add a passkey to your account.
4. Delete `PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS` in the platform's settings and redeploy:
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
| `AWS_REGION` | platform | – | – | – | not set (`auto`) | – | `${{Bucket.REGION}}` | – |

`DATABASE_URL` must be a `postgres://` or `postgresql://` URL with a host. If it is not set at all, Passflow runs demo settings in memory and keeps nothing. The templates never leave it empty.

When only `DATABASE_URL` is set, settings live in Postgres. When `BUCKET_NAME` and `AWS_ENDPOINT_URL_S3` are set too, settings live in the bucket.

Optional:

- `PASSFLOW_DATA_ENCRYPTION_KEY`: needed before you add an identity provider connection. Base64 of at least 32 bytes.
- `TRUSTED_PROXY_IPS`: only for intranet installs.

Database URL tips:

- Supabase: use the session pooler URL (port 5432) with `?sslmode=require`. On port 6543, add `&default_query_exec_mode=exec`.
- Neon: paste the pooled URL as Neon gives it.

## Where settings and keys live

The settings, password pepper, 2FA key and signing key are stored in the config store, next to your data. That is the same database, or the same bucket. Anyone with a copy of that database or bucket has them.

This is good enough for a one-click install. For production, keep the settings in a separate store such as AWS SSM.

## First start

On a first start with two or more servers, one may exit once while the database is set up. The platform restarts it. Every template here restarts a failed server.

## Change the address

Set `PASSFLOW_PUBLIC_URL`. A host name alone is fine; https is assumed. The platform's own address is used only on the first start.

## Updates

The templates use the `latest` image. Redeploy to update:

- Render: Manual Deploy.
- DigitalOcean: Deploy.
- Vercel: Redeploy without build cache.
- Fly.io: `fly deploy`.
- Koyeb: Redeploy.
- Railway: Redeploy.
- Vultr: see [its README](vultr/README.md).

## License

The templates in this repo are under the [MIT License](LICENSE). The Passflow server image they deploy is under the Passflow Commercial Source License (source-available).

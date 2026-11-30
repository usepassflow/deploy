# Passflow on Railway

Railway templates live in the Railway dashboard, not in this repo. This page is the spec they were built from in the template composer. It also holds the text they were published with.

There are two published templates:

- [**Passflow**](https://railway.com/deploy/passflow): Railway Postgres and a Railway Bucket.
- [**Passflow with your own Postgres**](https://railway.com/deploy/passflow-with-your-own-postgres): Neon or Supabase, and a Railway Bucket.

Both were deployed from scratch on v0.100.1 on 2026-11-30 (UTC). Passflow was healthy with no restarts, sign-in worked and the right address was recorded. On the second, a forged header was not recorded and data survived a redeploy.

Name the services exactly as below. The variable references depend on these names.

## Template A: Passflow

| Service | Kind | Name |
|---|---|---|
| app | Docker image `passflow/passflow:v0.100.1` (the composer refuses the `docker.io/` prefix) | `Passflow` |
| database | Railway PostgreSQL | `Postgres` |
| settings store | Storage Bucket | `Bucket` |

### `Passflow` variables

| Variable | Value | Description |
|---|---|---|
| `DATABASE_URL` | `${{Postgres.DATABASE_URL}}` | Postgres connection URL. Passflow keeps users and sessions there. |
| `BUCKET_NAME` | `${{Bucket.BUCKET}}` | Name of the bucket that holds Passflow's settings and keys. |
| `AWS_ENDPOINT_URL_S3` | `${{Bucket.ENDPOINT}}` | S3 endpoint of the bucket. |
| `AWS_REGION` | `auto` | Region name for the bucket's S3 endpoint. Railway buckets use auto. |
| `AWS_ACCESS_KEY_ID` | `${{Bucket.ACCESS_KEY_ID}}` | Access key ID for the bucket. |
| `AWS_SECRET_ACCESS_KEY` | `${{Bucket.SECRET_ACCESS_KEY}}` | Secret access key for the bucket. |
| `PORT` | `8765` | Port Passflow listens on. Keep it the same as the public domain's target port. |
| `CLIENT_IP_HEADER` | `X-Real-IP` | Header Railway writes the user's address into. Passflow records that address. |
| `PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS` | Empty, required, no default. Do not use `${{secret()}}`: the user must type it. | Your first admin sign-in, typed as email:password. No comma in the password. Remove it after you add a passkey. |

Type `auto` for `AWS_REGION`. Do not use the bucket's `REGION` reference: it gave `iad`, which Passflow refuses, and the server did not start.

Without `CLIENT_IP_HEADER`, Passflow records the address of Railway's edge. It is not tested with Railway's "Enable CDN Caching" on. Leave that off, or check the recorded address after you turn it on.

Do not set `PASSFLOW_PUBLIC_URL`. Passflow reads `RAILWAY_PUBLIC_DOMAIN` on its first start.

Railway buckets use [virtual-hosted URLs](https://docs.railway.com/storage-buckets). That is Passflow's default, so no path-style setting is needed.

### `Passflow` settings

- Networking: generate a public domain with target port `8765`.
- Deploy:
  - Healthcheck Path: `/ping`
  - Restart Policy: On Failure, Max Retries `10`
  - Replicas: `1`

### `Postgres` settings

- Networking: no TCP proxy. If the composer adds one, delete it under Public Networking. The "After you deploy" text tells users to check this too.

## Template B: Passflow with your own Postgres

Build it like Template A, without the `Postgres` service. Use the same image, variables, descriptions and settings. Change one variable:

| Variable | Value | Description |
|---|---|---|
| `DATABASE_URL` | Empty, required. | Your Neon pooled URL, or your Supabase session pooler URL (port 5432). It must have ?sslmode=require (or verify-full). |

## Publishing

The publish form takes a description of 25 to 75 characters, a category, an icon URL, a description for every variable (the tables above) and an overview. Railway strips text in angle brackets, so the overview must not hold any.

Before it publishes, the dialog asks you to confirm that the template is your own work, that you have deployed and tested it, and that you will maintain it and support the people who deploy it.

- Category, both templates: Authentication.
- Icon, both templates and the `Passflow` service: the Passflow logo, square, with a transparent background. The composer takes a URL: `https://raw.githubusercontent.com/usepassflow/deploy/main/assets/passflow.png`

### Template A

Description:

> Self-hosted auth server with passkeys, OIDC and an admin panel

Overview:

```markdown
# Deploy and Host Passflow with Railway

Passflow is a source-available auth server with an admin panel. It is an OIDC and OAuth2 provider with passkeys, magic links, social login, 2FA and multi-tenancy. This template runs its Docker image with a Postgres database and a bucket.

## About Hosting Passflow

The template has three parts: Passflow, Postgres and a bucket. Passflow keeps users and sessions in Postgres, and its settings and keys in the bucket. Anyone with a copy of the bucket has those keys. For production, keep settings and keys in a separate store such as AWS SSM. When you deploy, you type the first admin sign-in as email:password. Open `/adminpanel` on the public domain, sign in and add a passkey. Then delete `PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS` and redeploy. The image is pinned to one release, so you choose when to update.

## Common Use Cases

- Sign-in for your own web and mobile apps over OIDC or OAuth2
- Passkeys, magic links, social login and 2FA from one server
- B2B apps where each customer is a tenant with its own users and roles

## Dependencies for Passflow Hosting

- Railway PostgreSQL
- Railway Storage Bucket

### Deployment Dependencies

- [Passflow documentation](https://docs.usepassflow.com)
- [Passflow image on Docker Hub](https://hub.docker.com/r/passflow/passflow)
- [Deploy templates and first sign-in guide](https://github.com/usepassflow/deploy)

### Why Deploy Passflow on Railway?

The template fills in the database and bucket variables, so you type one value: your first admin sign-in. The database and the bucket are in your own Railway project.

### After you deploy

Set up backups before you store real users. Open Postgres and look for Backups and High Availability. They may need a Pro workspace.

Check that the database has no public access. Open Postgres, then Settings, then Networking, and delete any TCP proxy under Public Networking. With the Railway CLI, run `railway tcp-proxy list --service Postgres`, then `railway tcp-proxy delete TCP_PROXY_ID`.

Leave Railway's "Enable CDN Caching" off for the `Passflow` service. If you turn it on, sign in and check that Passflow still records your own address.
```

### Template B

Description:

> Self-hosted auth server for your own Neon or Supabase Postgres

Overview:

```markdown
# Deploy and Host Passflow with Railway

Passflow is a source-available auth server with an admin panel. It is an OIDC and OAuth2 provider with passkeys, magic links, social login, 2FA and multi-tenancy. This template runs its Docker image with a Postgres database you already have at Neon or Supabase.

## About Hosting Passflow

You paste a Neon or Supabase URL as `DATABASE_URL`. It must have `sslmode=require` or `verify-full`. Passflow keeps users and sessions in Postgres, and its settings and keys in the bucket. Anyone with a copy of the bucket has those keys. For production, keep settings and keys in a separate store such as AWS SSM. When you deploy, you type the first admin sign-in as email:password. Open `/adminpanel` on the public domain, sign in and add a passkey. Then delete `PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS` and redeploy. The image is pinned to one release, so you choose when to update.

## Common Use Cases

- Sign-in for your own web and mobile apps over OIDC or OAuth2
- Passkeys, magic links, social login and 2FA from one server
- B2B apps where each customer is a tenant with its own users and roles

## Dependencies for Passflow Hosting

- A Postgres database at Neon or Supabase
- Railway Storage Bucket

### Deployment Dependencies

- [Passflow documentation](https://docs.usepassflow.com)
- [Passflow image on Docker Hub](https://hub.docker.com/r/passflow/passflow)
- [Deploy templates and first sign-in guide](https://github.com/usepassflow/deploy)
- [Neon](https://neon.com) or [Supabase](https://supabase.com)

### Why Deploy Passflow on Railway?

The template fills in the bucket variables, so you type two values: your database URL and your first admin sign-in. Users stay in your own Postgres.

### After you deploy

Set up backups in Neon or Supabase before you store real users.

Leave Railway's "Enable CDN Caching" off for the `Passflow` service. If you turn it on, sign in and check that Passflow still records your own address.
```

## Updates

The image is pinned to a Passflow release. To update your own deploy, open the `Passflow` service, then Settings, then Source. Change the image tag to a newer release from the [tags on Docker Hub](https://hub.docker.com/r/passflow/passflow/tags) and deploy.

To move a published template to a newer release, edit the template in the composer and change its image tag there. Do it for both templates.

## Buttons

The main README has one button for each template:

```markdown
[![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/deploy/passflow?utm_medium=integration&utm_source=template&utm_campaign=generic)
[![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/deploy/passflow-with-your-own-postgres?utm_medium=integration&utm_source=template&utm_campaign=generic)
```

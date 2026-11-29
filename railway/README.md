# Passflow on Railway

Railway templates live in the Railway dashboard, not in this repo. This page is the spec for building them in the template composer. It also holds the text for each template's overview.

There are two templates:

- **Passflow**: Railway Postgres and a Railway Bucket.
- **Passflow with your own Postgres**: Neon or Supabase, and a Railway Bucket.

Name the services exactly as below. The variable references depend on these names.

## Template A: Passflow

| Service | Kind | Name |
|---|---|---|
| app | Docker image `docker.io/passflow/passflow:v0.80.0` | `Passflow` |
| database | Railway PostgreSQL | `Postgres` |
| settings store | Storage Bucket | `Bucket` |

### `Passflow` variables

| Variable | Value |
|---|---|
| `DATABASE_URL` | `${{Postgres.DATABASE_URL}}` |
| `BUCKET_NAME` | `${{Bucket.BUCKET}}` |
| `AWS_ENDPOINT_URL_S3` | `${{Bucket.ENDPOINT}}` |
| `AWS_REGION` | `${{Bucket.REGION}}` |
| `AWS_ACCESS_KEY_ID` | `${{Bucket.ACCESS_KEY_ID}}` |
| `AWS_SECRET_ACCESS_KEY` | `${{Bucket.SECRET_ACCESS_KEY}}` |
| `PORT` | `8765` |
| `PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS` | Empty, required, no default. Do not use `${{secret()}}`: the user must type it. |

Description for `PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS`:

> Your first admin sign-in, typed as email:password. No comma in the password. Remove it after you add a passkey.

Do not set `PASSFLOW_PUBLIC_URL`. Passflow reads `RAILWAY_PUBLIC_DOMAIN` on its first start.

Railway buckets use virtual-hosted URLs. That is Passflow's default, so no path-style setting is needed.

### `Passflow` settings

- Networking: generate a public domain with target port `8765`.
- Deploy:
  - Healthcheck Path: `/ping`
  - Healthcheck Timeout: `300`
  - Restart Policy: On Failure, Max Retries `10`
  - Replicas: `1`

### `Postgres` settings

- Networking: no TCP proxy. If the composer adds one, delete it under Public Networking. The "After you deploy" text tells users to check this too.

## Template B: Passflow with your own Postgres

Build it like Template A, without the `Postgres` service. Change one variable:

| Variable | Value |
|---|---|
| `DATABASE_URL` | Empty, required. |

Description for `DATABASE_URL`:

> Your Neon pooled URL, or your Supabase session pooler URL (port 5432). It must have ?sslmode=require (or verify-full).

## Overview text: After you deploy

End each template's overview with this section:

> ### After you deploy
>
> Out of the box the database is one node with no backups. On a Pro workspace, open Postgres and turn on Backups (point-in-time recovery) and High Availability.
>
> Passflow reaches Postgres over the private network. Remove the database's public access: open Postgres, then Settings, then Networking, and delete the TCP proxy under Public Networking. With the Railway CLI, run `railway tcp-proxy list --service Postgres`, then `railway tcp-proxy delete <id>`.

For Template B, leave out the TCP proxy paragraph. The backups are set in Neon or Supabase instead.

## Updates

The image is pinned to a Passflow release. To update, open the `Passflow` service, then Settings, then Source. Change the image tag to a newer release from the [tags on Docker Hub](https://hub.docker.com/r/passflow/passflow/tags) and deploy.

## Buttons

Once both templates are published, the main README gets one button for each:

```markdown
[![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/new/template/<code>?utm_medium=integration&utm_source=button&utm_campaign=passflow)
```

`<code>` is the template's code from the Railway dashboard.

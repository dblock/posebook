# Operating Posebook

Posebook is a self-hosted Rails application for managing recurring programs, participant invitations, and bookings at venues.

## Stack and Local Development

Posebook uses Rails 8.1, Ruby 4.0.10 (within Ruby 4.0), and MongoDB 8.0. MongoDB must run as a replica set for booking, invitation, and account transactions. See [Contributing](../CONTRIBUTING.md) for prerequisites, local replica-set setup, and validation commands.

Clone the repository, install its dependencies, and start the development server:

```sh
git clone https://github.com/dblock/posebook.git
cd posebook
bin/setup --skip-server
bin/dev
```

`bin/setup` creates declared MongoDB indexes; it does not run historical migrations or slug backfills. Normal venue and program saves generate slugs. Set `MONGODB_URI` if the development database is not `mongodb://127.0.0.1:27017/posebook_development`. Set `MONGODB_TEST_URI` to a separate test database named `posebook_test` or beginning with `posebook_test_`. Rails does not load `.env` files automatically; `.env.example` contains local examples.

## Configuration

| Variable                                      | Purpose                                                                                                     |
| ---                                           | ---                                                                                                         |
| `MONGODB_URI`                                 | MongoDB connection; required in production.                                                                 |
| `MONGODB_TEST_URI`                            | Isolated test connection.                                                                                   |
| `APP_HOST`                                    | Allowed application hostname and email-link host; defaults to `localhost`. Set it for external deployments. |
| `SECRET_KEY_BASE`                             | Required production session and encryption secret.                                                          |
| `PORT`                                        | HTTP port behind the HTTPS-terminating proxy; defaults to `3000`.                                           |
| `SMTP_ADDRESS`, `MAIL_FROM`                   | Enable queued production account and invitation emails.                                                     |
| `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD` | Optional SMTP connection settings; STARTTLS is enabled automatically.                                       |

Without SMTP configuration, account recovery reports that email is unavailable. SMS delivery is not implemented.

Account recovery, email verification, participant/coordinator invitations, and invitations to book again are delivered by the shared worker's `mailers` queue, not during web requests. Configure both web and worker components with the same SMTP settings, `MAIL_FROM`, `APP_HOST`, and `SECRET_KEY_BASE`; a worker restricted to `calendar` will leave email pending. See [Background Jobs](background-jobs.md) for retries, encrypted token storage, and recovery.

Run the [shared background worker](background-jobs.md) with `bundle exec rake jobs:work` to process durable MongoDB-backed Active Jobs. It handles every queue by default; `JOB_QUEUES` can restrict dedicated workers to comma-separated queue names. Optional Google Calendar synchronization requires a Google OAuth web client and a private calendar per program; it uses this shared worker rather than a separate calendar worker. See [Google Calendar Setup](google-calendar.md) for configuration, consent, deployment, and verification.

## Production Operations

Production is continuously updated: each production update replaces the currently running application. There are no per-release versions, release tags, or registry publications. DigitalOcean App Platform hosts the linked instance; this repository's package workflow builds and smoke-tests a temporary image rather than publishing or deploying it.

Configure the Dockerfile, terminate TLS at the host's proxy, and store `MONGODB_URI`, `SECRET_KEY_BASE`, and any SMTP password as encrypted settings. The MongoDB user needs permission to create and remove indexes. The production image uses jemalloc with two arenas to limit memory fragmentation on small instances; Rails enables YJIT in production by default. Before listening, the web process renders the main public pages once, anonymously and read-only, so the first visit after a deployment is not slow; it waits at most 20 seconds, adjustable with `WARMUP_SECONDS`, and `WARMUP=false` skips it. The production image listens on port `3000`; `/up` checks application liveness, not database readiness. `public/robots.txt` lets search engines and link previews read public pages, keeps them out of account, sign-in, invitation, and application pages, and turns away bulk AI and marketing crawlers by name; crawlers that ignore the file still need blocking at the proxy.

At startup, the production entry point creates declared indexes and then starts the HTTP server. It no longer converts collections, fields, roles, or Instagram data, and does not backfill slugs. Follow [Upgrading](../UPGRADING.md): the sole instance must finish the conversion from PR #52 before deploying this version. Normal profile edits still accept Instagram handles or profile URLs. Preserve MongoDB replica-set connection options from the provider and do not set `directConnection=true`, which disables transaction support.

After a blank deployment, register the first account promptly; public registration closes once the first account exists. After each production update, verify the live site and relevant user flows. Coordinate database migrations with application compatibility; rolling back application code does not roll back data changes.

Optional New Relic reporting uses `NEW_RELIC_LICENSE_KEY`; `NEW_RELIC_APP_NAME` can override the default `Posebook`, and `NEW_RELIC_AGENT_ENABLED=false` disables production reporting. Monitoring is disabled in development and tests. Production reports include exception messages and request attributes such as URL, method, and status, and forward application logs linked to their transactions; request parameters, MongoDB queries, and browser monitoring are excluded. Exception messages can contain details such as an email address rejected by the mail provider, and forwarded logs use the same parameter filtering as local logs.

For project design and invariants, see [Design](../DESIGN.md); for code changes and tests, see [Contributing](../CONTRIBUTING.md).

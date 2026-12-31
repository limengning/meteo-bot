# imeteo Relay

The relay that connects the imeteo mobile app to a desktop host. Phones and
desktops never talk to each other directly: each opens an outbound WebSocket
to a relay cell, the relay pairs the two sessions, and it splices frames
between them. A director assigns hosts to cells and coordinates migrations;
cells carry the user connections.

This directory is an independent pnpm workspace inside the imeteo monorepo. Run
its commands from `cloud/`, not the repository root. The exception is linting and
formatting: the root `oxlint` and `oxfmt` cover this directory. Oversized files listed in the
root `.oxfmtrc.json` are exempt for now: braces and formatting would push them past their size
cap, so split one, then take it off the list. The source is covered by
the repository's root [MIT license](../LICENSE).

The [2026-10-21 security review](docs/relay-security-2026-10-21.md) records
dependency/container scans, remaining upstream advisories, CI coverage, and
the validation required before rolling out the updated images and host pins.

## Packages

- `packages/relay-contract`: the wire contract shared by the relay, the
  desktop app, and the mobile app (frame shapes, close codes, admission budgets,
  splice state machine).
- `apps/relay`: the relay server. The same image runs as a director or a cell
  depending on `ORCA_RELAY_ROLE`.
- `apps/relay-fence-broker`: a private, IAM-only service that owns the durable
  mutation lease, the Terraform checkout, and the narrow Compute mutation used
  when a registered target is superseded. The workflow that calls it holds read
  and invoke rights only, never those mutation permissions.
- `apps/push` and `packages/push-contract`: the mobile push gateway that holds
  provider credentials and sends to phones through APNs, FCM and Huawei Push Kit,
  and its wire contract. Deploy a project-owned gateway for imeteo.
- `packages/connector-contract`: the wire contract between imeteo and the
  connector service, which receives Slack, Linear and GitHub events for signed-in
  imeteo users. The hosted service is run by imeteo and is not in this repository; imeteo
  talks to it only through this contract.
- `apps/botcloud`: the self-hosted cloud behind bot.6980.site — the public
  portal (气象数字员工 landing page), the unified account system (web console
  plus OAuth/PKCE for the desktop app), artifact sharing, and the open-platform
  proxy in front of Nacos (Skill/MCP Registry). Python/FastAPI + SQLite,
  deployed on the same host as its nginx. See `apps/botcloud/README.md`.

## Mobile push gateway

`apps/push` is a separate Cloud Run service from the relay. Phones never hold an
imeteo credential for it: the desktop host authenticates with the same X25519
key it uses for the relay, answering an encrypted challenge to mint a 24 hour
session, then registers each paired phone's native push token and asks the
gateway to push. The gateway queues each event as its own notification,
enforces per-host quotas and request limits, and retires a
registration when the push provider reports the token invalid or unregistered.
Provider push is the only ordinary mobile OS-banner path. The notification
socket is retained only for live dismissal and reconnect tray reconciliation;
it never creates or recovers banners. Desktop notification categories remain
authoritative.
Each delivery is persisted as one notification event. Before deploying an
incompatible queue format, stop all older push gateway revisions and clear only
unpublished push delivery fixtures; no queue preservation or migration is required.
FCM notification messages are inherently collapsible while offline and have a
small concurrent collapse-key budget, so every pending alert is not guaranteed.

Storage follows the relay pattern: PostgreSQL in production, SQLite for tests
and local development. Configure it with `ORCA_PUSH_PUBLIC_URL`, `ORCA_PUSH_FCM_PROJECT_ID`,
`ORCA_PUSH_DATABASE_URL`, the three APNs variables (`ORCA_PUSH_APNS_KEY`,
`ORCA_PUSH_APNS_KEY_ID`, `ORCA_PUSH_APPLE_TEAM_ID`, all three or none), and
optionally `ORCA_PUSH_APNS_TOPIC`. The FCM credential comes from
the runtime service account, so no key material is configured for Android.
For HarmonyOS, set both `ORCA_PUSH_HARMONY_CLIENT_ID` and
`ORCA_PUSH_HARMONY_SERVICE_ACCOUNT` (the AppGallery Connect service account JSON
for `site.imeteo.mobile`). Keep the JSON in the gateway's secrets, not in the HAP.
The gateway rejects HarmonyOS registrations until both are configured. Point
the imeteo desktop host to the gateway with `ORCA_PUSH_GATEWAY_URL`.

Logging is aggregate counters only. Tokens, notification titles, notification
bodies, and full host fingerprints never reach a log line.

## Deployment configuration

The relay runtime and wire contracts are public. Production and staging Terraform,
backend configuration, operator tools, runbooks, broker image assembly, and deployment
workflows live in the private `stablyai/orca-cloud` repository. That repository pins
an immutable public source revision and combines it with its deployment configuration.

`Cloud Verify` here builds and tests public runtime code, audits dependencies, scans
relay and push images, and checks for secrets without cloud credentials. Private CI
also validates Terraform, scans the SQL proxy and broker, and runs deployment contracts.

## Local development

```sh
cd cloud
pnpm install
pnpm build
pnpm test
```

`pnpm test` runs the SQLite-backed suites. Tests that need PostgreSQL run only
when `ORCA_RELAY_TEST_POSTGRES_URL` points at a disposable PostgreSQL 16 or 17
database, for example:

```sh
docker run --rm -d --name orca-relay-pg -e POSTGRES_HOST_AUTH_METHOD=trust \
  -e POSTGRES_DB=orca_relay_test -p 55440:5432 postgres:16-alpine
ORCA_RELAY_TEST_POSTGRES_URL=postgres://postgres@127.0.0.1:55440/orca_relay_test \
  pnpm --filter @orca-cloud/relay test
docker rm -f orca-relay-pg
```

Configuration is validated in `apps/relay/src/config.ts`. The default
`combined` relay role requires these environment variables before it can start:

- `ORCA_RELAY_PUBLIC_URL` and `ORCA_RELAY_CELL_URL`: relay origins. Loopback
  origins can use HTTP for local development.
- `ORCA_RELAY_AUTH_ISSUER` and `ORCA_RELAY_JWKS_URL`: the test issuer and its
  JWKS endpoint. Serve a disposable JWKS locally for offline readiness checks.
- `ORCA_RELAY_ADMIN_AUDIENCE` and `ORCA_RELAY_DEPLOY_SERVICE_ACCOUNT`: the
  audience and service account identity expected by admin authentication.
- `ORCA_RELAY_ASSIGNMENT_SIGNING_KEY`: a disposable signing key of at least
  32 characters for local development.

A director role also requires at least one cell in `ORCA_RELAY_CELLS_JSON`.
The database defaults to SQLite when no PostgreSQL URL is supplied.

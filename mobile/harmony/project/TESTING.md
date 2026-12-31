# HarmonyOS testing

## imeteo build

The port uses Orca `985824f7575` and its subsequent HarmonyOS working-tree updates. See
[imeteo Mobile](../../README.md#harmonyos) for build and signing commands.

- DevEco assembled an unsigned `site.imeteo.mobile` HAP. The bundled shell matches the one used for the smoke check.
- Headless Chromium (366 × 810, mock ArkWeb bridge) covered old pairing migration, switching computers, restoring the last connection, and removing one pairing without affecting the other. It also checked the website sign-in URL, account discovery, relay-only dialing, and account data cleanup without removing QR pairings.
- The public sign-in client and Android, iOS, and HarmonyOS update manifests returned HTTP 200. No update was published on the default channel.

Before publishing, install a build signed for imeteo and verify the system browser return to
`imeteo://auth`, live sessions on two computers signed in to the same account, native file
handoff and draft recovery, delivery to an accepted shared agent, and a real Huawei Push Kit
notification tap through the imeteo push gateway. The mock bridge does not validate these
on-device paths. Relay dialing and status reads retain the imeteo transport sequence, including
presenting Phone Pass before other RPC calls on account connections.

## Upstream Orca emulator baseline

Validated the signed entry HAP built from `63409233a09` on the Mate 90 Pro
emulator with a clean install. The app installed, launched, and connected to a
disposable Orca desktop runtime over E2EE v2.

| Area                                   | Result                                                  |
| -------------------------------------- | ------------------------------------------------------- |
| Install and launch                     | Pass                                                    |
| Scan screen open and cancel            | Pass                                                    |
| Paste-code screen navigation and input | Pass                                                    |
| Invalid pairing code                   | Pass; shows the invalid-code alert                      |
| Real desktop pairing                   | Pass                                                    |
| Workspace render                       | Pass                                                    |
| Return to the saved host               | Pass                                                    |
| Background and resume                  | Pass                                                    |
| Saved pairing persistence              | Pass                                                    |
| Reconnect                              | Pass                                                    |
| Force stop and restart                 | Pass; pairing persisted and reconnected                 |
| Crash monitoring                       | Pass; no app crash, fatal, or exception entries         |
| Memory                                 | Pass; main PSS about 179 MB and render PSS about 202 MB |
| Rotation                               | Inconclusive; emulator display stayed portrait          |

The rotation input was accepted by the emulator tooling, but the display
resolution remained `1280x2832`, so the app was not exercised in landscape.
Signing artifacts, generated rawfile resources, and the HAP remain local.

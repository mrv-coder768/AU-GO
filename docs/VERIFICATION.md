# Independent release and backend verification

## What is verified

The initial release is a hackathon Android pilot, not a Play Store production release.
GitHub Actions run [52707260793](https://github.com/mrv-coder768/AU-GO/actions/runs/52707260793) recorded 25 student tests and 19 driver tests passing at commit `c30b0c4`. The subsequent [CI run 52715198059](https://github.com/mrv-coder768/AU-GO/actions/runs/52715198059) verified 54 tests (35 student and 19 driver) at `a658b31`. [CI run 52716372028](https://github.com/mrv-coder768/AU-GO/actions/runs/52716372028) at `a0d01a4` passed 37 student tests and 19 driver tests (56 total), including two label checks. The 15 field results are developer-reported. Bus 18 is the pilot; other buses have not been individually field-validated.

## APK signatures

[APK verification run 52714652221](https://github.com/mrv-coder768/AU-GO/actions/runs/52714652221) downloaded both exact v1.0.0 assets, checked their SHA-256 hashes and verified their Android v2 signatures with `apksigner`. Both use Android Debug certificates; v1/JAR signatures are absent. This confirms the packages are signed, not production-signed.

Download the exact two APKs from [v1.0.0](https://github.com/mrv-coder768/AU-GO/releases/tag/v1.0.0). Verify with the Android SDK Build Tools (not JAR-only signature verification):

```sh
apksigner verify --verbose --print-certs AU-GO-Student.apk
apksigner verify --verbose --print-certs AU-GO-Driver.apk
```

The two committed Gradle release configurations use the debug signing configuration. A valid debug signature is not equivalent to an unsigned APK. Debug keys and placeholder application IDs are unsuitable for a production distribution. Do not replace the existing APKs or change package IDs without verifying installation, update compatibility and the Firebase configuration. Never commit keystores, signing passwords or service-account credentials.

## Reproduce the live pilot

1. Install both released APKs on two Android devices. Require an authorized Bus 18 driver account supplied separately by the team.
2. Select Bus 18 and a pickup stop in the student app. Start a trip in the driver app with location permissions granted.
3. Verify fresh position, timestamp, ETA and stop progress on the student device; record anonymized timing and screenshots.
4. Interrupt connectivity and restore it; verify stale GPS is not displayed as fresh, and recovery works.
5. Background the driver app and verify a new GPS update is received; test Android battery optimization behavior.
6. Verify notification permission, registration and notification delivery in foreground, background and terminated states separately. Foreground logs are not proof of visible notifications.
7. End the trip and verify the student UI no longer claims live tracking.
8. Verify denied permission, invalid login, duplicate active trip, and the scheduled tracking cutoff. Report observed results; do not mark unexecuted steps as passed.

## Backend access-control evidence

The repository does not yet contain the authoritative Supabase migrations or deployed Edge Function source. RLS cannot be established by client code alone. Run the read-only catalog audit in [security-audit.sql](../supabase/security-audit.sql) in the owner's Supabase SQL editor. Review the results for private identifiers before sharing. It does not retrieve actual student tokens, GPS locations, credentials or driver records, and it makes no database changes.

Export the authoritative schema, policies, function definitions and sanitized deployment configuration separately when available. Never publish production keys, credentials, tokens or live student/driver data. Exercise access with anon and a designated test driver account in a staging environment, including denied cross-driver writes; role grants alone do not prove row-level isolation.

### Previously reported database checks

The project owner supplied these SQL results during development. They have no independently verified execution timestamp and may differ from the current deployment.

| Check | Reported observation |
|---|---|
| RLS flags | Enabled on all 14 listed public application tables |
| Anonymous role | Five bus rows visible. No driver or student-device read privilege, GPS upload or trip creation |
| Active trips | Partial unique index on bus_id for active trips. Duplicate query returned no rows |
| Driver trip edits | Column update privileges limited to status and ended_at |

For a fresh check, run [pilot-summary.sql](../supabase/pilot-summary.sql) as the project owner. Record the UTC time, staging or production environment and aggregate output. A missing object or missing role should be investigated. Privilege checks describe grants, not the records that RLS permits. Test row isolation separately in staging. Do not paste account details, policy literals, driver locations or device tokens into public evidence.

## GPS progress limitations

Proximity is a heuristic and does not prove a bus has boarded passengers or followed the planned road. Sequential stop order and heading validation require route-specific field data. The next build includes checks to reject non-finite GPS numbers and prevent crossing inference from stale or implausibly fast segments. The initially published APKs are unchanged until a new release is built and validated.

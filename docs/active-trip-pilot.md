# Bus 18 pilot • pre-release

This branch changes both clients. Keep the current APKs available until field checks pass.

## Build both apps

Create .env.augo.json in the repository root (ignored by Git). Fill in the HTTPS project URL and **publishable** client key from the intended staging project. Never use a privileged key. Build-time values are recoverable from mobile clients. Enforce permissions in Supabase.

```json
{
  "SUPABASE_URL": "",
  "SUPABASE_PUBLISHABLE_KEY": ""
}
```

From each Flutter app directory run

```sh
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run --dart-define-from-file=../.env.augo.json
```

Use matching Firebase configuration for staging. Missing configuration displays a setup error. The demo is hidden unless you pass `--dart-define=AU_GO_DEMO=true`. Notification registration is optional and does not delay map access. Selecting the alert option registers the device with the existing service. Unchecking it does not remove an existing server registration. Verify expiry, unsubscribe, token rotation and notification scheduling before enabling campus alerts.

## Windows signed pilot builds

Use a trusted Windows PC with Flutter, JDK 17, Android SDK build tools and the matching Firebase Android configuration. Review the source before building. From the extracted project root run `.\Build-Campus.ps1` in PowerShell. Provide only the HTTPS project URL and client publishable key. Never enter a service role key. The script keeps client settings in the local user profile under .augo-signing/client.json. Use an isolated staging project for tests.

The builder requires an existing college keystore and alias. It never generates a new signing key. Enter passwords locally at the hidden prompts, never on a command line. The script sets temporary process variables AUGO_STORE, AUGO_ALIAS, AUGO_PASSWORD and AUGO_KEY_PASSWORD for Gradle during the build. Run only reviewed builds on this machine. Release builds fail without signing configuration. GitHub compile checks use test settings and ephemeral signing, and do not distribute APKs.

Both signed apps and SHA256SUMS.txt go to a new AU-GO-Pilot folder on the Desktop with the build number appended. Use dedicated test phones. A new signing certificate cannot update an older differently signed install. Preserve app data and avoid uninstalling an active driver app. Keep the same signing identity for every pilot update. Confirm Firebase restrictions include the approved signing fingerprints. No store release or institutional authorization is implied.

## Backend requirements before rollout

- Check that the assigned driver can read their active trips and write only that trip's GPS. Enforce active status, assignment and monotonic timestamps on the server. Client checks alone cannot cancel an in-flight write.
- The student now reads the active trip ID and its bus_locations row. Verify RLS in staging with a student session. Allow unauthenticated student access to fresh active bus positions. Public API access also permits queries outside the app. Deny historical and off-trip reads. Confirm the existing live row for older clients still works.
- The live job and function both use 10 AM IST Monday through Saturday. They currently cannot distinguish a manual trip from a scheduled one. Check the staging procedure below.
- Validate request volume. Each GPS upload now checks trip ownership and each live student poll requests a trip and its embedded GPS row in one call. Measure before expanding beyond Bus 18.

## Two-device test record

Record build SHA, time in IST, result and redacted observations. No GPS traces, credentials or device tokens in public logs.

| Scenario | Expected | Status |
| --- | --- | --- |
| Dashboard before start | No uploads, student sees no active trip | Pending |
| Start morning and evening | Student sees first fresh fix for this trip only | Pending |
| Driver screen locked for 15 min | GPS continues, visible service notification | Pending |
| Network loss for 70 seconds | Marker expires, restores on fresh fix | Pending |
| End trip remotely | Uploads stop on recheck, student clears on next successful poll | Pending |
| Finish offline | Local GPS stops, reconnect and retry Finish to confirm server completion | Pending |
| Start second trip | No previous stop ticks, marker or ETA | Pending |
| Cross 10 AM IST | Only intended scheduled trips close | Pending |

After an offline finish, force-close and reopen the dashboard. A remaining server trip must offer Resume or Finish with sharing paused. Choose Finish to reconcile it. The driver uses the device fix timestamp. Check both phones use automatic network time. Verify recovery after 40 seconds without fresh fixes. Check GPS continues after a screen lock on each supported phone.

## Staging only • manual trips across the cutoff

1. In an isolated staging database with equivalent policies and synthetic data, inspect and apply [the SQL proposal](../supabase/pilot/manual_trips.sql). It is outside automatic migrations. Keep the current function definition for rollback.
2. Run [timing scenarios](../supabase/pilot/cutoff_cases.sql). These check the predicate only. Separately run the scheduled function against synthetic trips and confirm that it closes only eligible rows.
3. For the driver only, add `--dart-define=AU_GO_MANUAL_TRIPS=true` to the run or build command after the database change. Without the flag clients use the existing schema and morning cutoff. Existing trips keep their original behavior. Start a new trip to test the flag.
4. Test both versions of the student app with active, finished and stale trips. The new student client needs the trip-specific write, even when the legacy live write succeeds. Check both tables. The current access model still permits anonymous reads. Confirm transport approval for these public locations before broad deployment.
5. Manual trips require explicit Finish. Establish a transport staff procedure for abandoned trips and test it before enabling this flag. Disabling the flag affects new trips only. Reconcile existing manual trips before reverting database changes.

## Stale GPS privacy check

Review the independent [anonymous read restrictions](../supabase/pilot/fresh_reads.sql) in staging. These hide stale positions from the API even when the original tracking flag is still true. They also hide pre-trip legacy positions. Test the anonymous role with a new fix, a 60-second-old fix, a future timestamp beyond five seconds and a mismatched trip. Only the new matching fix should appear. These positions are public. Do not enable personal off-duty tracking.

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

Use matching Firebase configuration for staging. Missing configuration displays a setup error. For a pilot APK pass the same define file to flutter build apk --release and verify signing separately.

## Backend requirements before rollout

- Check that the assigned driver can read their active trips and write only that trip's GPS. Enforce active status, assignment and monotonic timestamps on the server. Client checks alone cannot cancel an in-flight write.
- The student now reads the active trip ID and its bus_locations row. Verify RLS in staging with a student session. Restrict visibility to authorized riders, fresh active locations and necessary columns. Deny historical and off-trip reads. Confirm the existing live row for older clients still works.
- The live job and function both use 10 AM IST Monday through Saturday. They currently cannot distinguish a manual trip from a scheduled one. Check the staging procedure below.
- Validate request volume. Each GPS upload now checks trip ownership and each live student poll can make two reads. Measure before expanding beyond Bus 18.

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

After an offline finish, force-close and reopen the dashboard. A remaining server trip must offer Resume or Finish with sharing paused. Choose Finish to reconcile it. GPS timestamps currently reflect receipt by the driver task, not hardware fix time.

## Staging only • manual trips across the cutoff

1. In an isolated staging database with equivalent policies and synthetic data, inspect and apply [the SQL proposal](../supabase/pilot/manual_trips.sql). It is outside automatic migrations. Keep the current function definition for rollback.
2. Run [timing scenarios](../supabase/pilot/cutoff_cases.sql). These check the predicate only. Separately run the scheduled function against synthetic trips and confirm that it closes only eligible rows.
3. For the driver only, add `--dart-define=AU_GO_MANUAL_TRIPS=true` to the run or build command after the database change. Without the flag clients use the existing schema and morning cutoff. Existing trips keep their original behavior. Start a new trip to test the flag.
4. Test both versions of the student app with active, finished and stale trips. The new student client needs the trip-specific write, even when the legacy live write succeeds. Check both tables. The current access model still permits anonymous reads. Restrict access to authorized riders before broad deployment.
5. Manual trips require explicit Finish. Establish a transport staff procedure for abandoned trips and test it before enabling this flag. Disabling the flag affects new trips only. Reconcile existing manual trips before reverting database changes.

## Stale GPS privacy check

Review the independent [anonymous read restrictions](../supabase/pilot/fresh_reads.sql) in staging. These hide stale positions from the API even when the original tracking flag is still true. They also hide pre-trip legacy positions. Test the anonymous role with a new fix, a 60-second-old fix, a future timestamp beyond five seconds and a mismatched trip. Only the new matching fix should appear. An authenticated rider access model is still required for private campus use.

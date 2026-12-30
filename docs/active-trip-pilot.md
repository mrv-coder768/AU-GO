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
- Review the morning cron and its function together. The previous schedule runs at 10 AM IST while its function uses 09:20 and resets all live rows. Scope cleanup to expired scheduled trips and their own locations before allowing manual trips across the cutoff.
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

Check process death during offline finish separately. Pending end state is in memory. A still-active server trip can be restored after a restart. Keep rollout blocked until reconciled. GPS timestamps currently reflect receipt by the driver task, not hardware fix time.

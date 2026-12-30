# AU GO — Testing and Validation

## 1. Testing Summary

Automated baseline at `a658b31` from [CI run 52715198059](https://github.com/mrv-coder768/AU-GO/actions/runs/52715198059). Later source changes are tracked in [GitHub Actions](https://github.com/mrv-coder768/AU-GO/actions). Manual checks are reported separately.

| Testing category | Count |
|---|---:|
| Student application automated tests | 35 |
| Driver application automated tests | 19 |
| Manual and field tests (developer-reported) | 15 |
| Automated tests passed | 54 |
| Deferred tests | 1 |

## 2. Automated Testing

GitHub Actions automatically performs dependency installation, static code analysis and Flutter testing for both applications.

[View GitHub Actions Results](https://github.com/mrv-coder768/AU-GO/actions)

## 3. Test Coverage Areas

- ETA calculation
- GPS distance calculation
- GPS coordinate validation
- Tracking time boundaries
- Driver login validation
- Application startup
- Invalid input handling

## 4. Manual and Field Validation

- Driver authentication
- Driver dashboard
- Bus and pickup selection
- Persistent student preferences
- Interactive tracking demonstration
- Driver session persistence
- Network disconnection and recovery
- Invalid password rejection
- Invalid bus number rejection
- Driver logout
- Notification permissions
- Real-world GPS tracking
- Background GPS tracking
- ETA behaviour
- Notification delivery

## 5. Reproduce Automated Tests

Student application:

```bash
cd busmate_app
flutter pub get
flutter analyze --no-fatal-infos
flutter test
```

Driver application (from repository root):

```bash
cd busmate_driver
flutter pub get
flutter analyze --no-fatal-infos
flutter test
```

Recommended Flutter version: 3.44.1.

## 6. Independent Application Evaluation

Download the Android applications from:

https://github.com/mrv-coder768/AU-GO/releases/latest

Open the student application and select TRY DEMO to evaluate simulated bus movement, ETA updates and stop progress without requiring an active bus journey. Demo distance is straight-line distance at a simulated 30 km/h. The published v1.0.0 APK may still display live GPS and road labels in demo mode.

Authorized driver credentials are required for live driver functionality.

## 7. Testing Scope and Limitations

- Bus 18 is the current field-testing pilot.
- Other configured buses have not been individually field-tested.
- Demo GPS coordinates are simulated.
- Scheduled tracking restriction validation remains deferred.
- Large-scale concurrent user testing remains pending.
- Manual and field results are developer-reported and subject to independent verification.

## 8. Continuous Integration

Both applications are independently checked through GitHub Actions on repository updates.

AU GO prioritizes reliability, reproducibility, maintainability and transparent evaluation.

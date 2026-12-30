# AU GO

![Flutter](https://img.shields.io/badge/Flutter-Mobile-blue)
![Supabase](https://img.shields.io/badge/Supabase-Backend-green)
![Platform](https://img.shields.io/badge/Platform-Android-brightgreen)
![Tests](https://img.shields.io/badge/Tests-44%20Passed-success)

## Smart University Bus Tracking System

AU GO is a campus transportation solution developed for
Anurag University to improve the daily student commute
through GPS tracking, estimated arrival times and notifications.

## Applications

### AU GO Student
- Live bus location tracking
- Estimated arrival times
- Pickup stop selection
- Crossed stop indicators
- Saved bus preferences
- Push notification integration
- Interactive simulated demo mode

### AU GO Driver
- Secure driver authentication
- Background GPS tracking
- Trip management
- Automatic location updates
- GPS accuracy validation
- Live tracking status

## Download

Android APKs will be available on the
[GitHub Releases page](https://github.com/mrv-coder768/AU-GO/releases).

## Technology Stack

| Component | Technology |
|---|---|
| Frontend | Flutter and Dart |
| Backend | Supabase |
| Database | PostgreSQL |
| Authentication | Supabase Auth |
| Notifications | Firebase Cloud Messaging |
| Maps | OpenStreetMap |
| Routing | OSRM |
| Location | Device GPS |

## System Architecture

Driver App --> Supabase --> Student App

The driver application uploads GPS coordinates to Supabase.
The student application retrieves bus locations and calculates
estimated arrival times.

## Repository Structure

- busmate_app/ - Student Flutter application
- busmate_driver/ - Driver Flutter application

## Testing

- Student application: 25 automated tests passed
- Driver application: 19 automated tests passed
- Total: 44 automated tests passed
- Android release builds generated successfully
- Simulated tracking demo verified

Real-world GPS tracking and notification delivery require
further end-to-end validation.
### Hybrid Testing Scope

- Pilot testing is limited to Bus No. 18.
- 44 automated tests passed across both applications.
- Buses 11, 44, 56 and 63 have not been individually validated.
- Real-world GPS tracking and notification validation for Bus 18 are pending.
- Wider deployment will proceed after successful pilot testing.

## Getting Started

Clone the repository:

```bash
git clone https://github.com/mrv-coder768/AU-GO.git
cd AU-GO
```

Run the student application:

```bash
cd busmate_app
flutter pub get
flutter run
```

Run the driver application from the repository root:

```bash
cd busmate_driver
flutter pub get
flutter run
```

A configured backend and authorized driver account are required
for live tracking.

## Security

- Supabase Row Level Security
- Authenticated driver access
- Restricted database write permissions
- GPS input validation

## Project Vision

Making university transportation smarter, more predictable
and more accessible for students.

Built for Anurag University.

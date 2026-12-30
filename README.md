# AU GO — Smart University Bus Tracking System
[![AU GO Automated Tests](https://github.com/mrv-coder768/AU-GO/actions/workflows/flutter-tests.yml/badge.svg)](https://github.com/mrv-coder768/AU-GO/actions/workflows/flutter-tests.yml)

**Track Smart. Travel Better.**

AU GO is a smart campus transportation solution developed for Anurag University to improve the daily commuting experience of students through real-time bus tracking, estimated arrival times, intelligent notifications and digital trip management.

**Version:** v1.0.0  
**Platform:** Android  
**Pilot Testing:** Bus No. 18  
**Release Status:** Published

---

## Problem Statement

University students often face difficulties while waiting for their college buses due to uncertain arrival times, traffic delays and limited communication between drivers and students.

Traditional transportation systems lack real-time visibility, resulting in unnecessary waiting, missed buses and inconvenience for daily commuters.

## Proposed Solution

AU GO connects students and bus drivers through a centralized cloud-based transportation platform.

The driver application transmits GPS location data to the backend, while the student application displays bus movement, estimated arrival times and pickup stop information.

The system is designed to reduce waiting time, improve transportation visibility and provide a more reliable commuting experience.

---

## Download Applications

| Application | Version | Size | Download |
|---|---|---|---|
| AU GO Student | v1.0.0 | 52.6 MB | [Download APK](https://github.com/mrv-coder768/AU-GO/releases/download/v1.0.0/AU-GO-Student.apk) |
| AU GO Driver | v1.0.0 | 53.8 MB | [Download APK](https://github.com/mrv-coder768/AU-GO/releases/download/v1.0.0/AU-GO-Driver.apk) |

[View Official GitHub Release](https://github.com/mrv-coder768/AU-GO/releases/tag/v1.0.0)

---

## Student Application Features

- Real-time GPS bus tracking.
- Interactive map with bus location.
- Estimated bus arrival times.
- Pickup stop selection.
- Bus stop progress and crossed-stop indicators.
- Persistent bus and pickup preferences.
- Firebase push notification integration.
- Pickup arrival alerts.
- Internet disconnection and recovery handling.
- Interactive simulated tracking demo.
- Student-friendly mobile interface.

## Driver Application Features

- Authenticated driver login.
- Assigned bus and route identification.
- Real-time GPS location transmission.
- Background GPS tracking.
- Trip start and completion management.
- Automatic GPS location updates.
- GPS accuracy validation.
- Persistent authentication sessions.
- Invalid credential rejection.
- Network error handling.
- Secure logout.

---

## System Architecture

```text
             AU GO DRIVER APP
                     |
              GPS Location Data
                     |
                     v
          SUPABASE CLOUD BACKEND
          PostgreSQL Database
          Authentication and RLS
                     |
                     v
             AU GO STUDENT APP
                     |
          +----------+----------+
          |          |          |
       Live Map     ETA    Notifications
          |          |          |
    OpenStreetMap   OSRM    Firebase FCM
```

The driver application collects GPS coordinates and uploads location information to Supabase. The student application retrieves bus location information and displays it on an interactive map.

OSRM supports road routing and distance estimation, while Firebase Cloud Messaging provides notification functionality.

---

## Technology Stack

| Component | Technology |
|---|---|
| Frontend | Flutter |
| Programming Language | Dart |
| Backend | Supabase |
| Database | PostgreSQL |
| Authentication | Supabase Auth |
| Database Security | Row Level Security |
| Notifications | Firebase Cloud Messaging |
| Maps | OpenStreetMap |
| Routing | OSRM |
| Location Services | GPS |
| Version Control | Git and GitHub |
| Testing | Flutter Test and Manual Testing |

---

## Innovation and Key Highlights

- Dedicated applications for students and drivers.
- Real-time transportation visibility.
- GPS-based estimated arrival times.
- Personalized pickup point tracking.
- Background location transmission.
- Intelligent bus stop progress detection.
- Simulated tracking mode for independent evaluation.
- Cloud-based architecture designed for future expansion.
- Open-source mapping and routing technologies.

---

## Hybrid Testing Results

AU GO has undergone automated testing, manual functional testing and developer-reported field testing.

### Automated Testing

[CI run 52715198059](https://github.com/mrv-coder768/AU-GO/actions/runs/52715198059) at `a658b31` verified the following baseline. The [Actions tab](https://github.com/mrv-coder768/AU-GO/actions) shows subsequent runs. These tests cover source code. The published v1.0.0 APKs predate the GPS and demo-label changes.

| Application | Tests Passed |
|---|---|
| Student Application | 35/35 |
| Driver Application | 19/19 |
| Total | 54/54 |

### Manual Functional and Field Testing (developer-reported)

| Test ID | Test Scenario | Result |
|---|---|---|
| HT-01 | Driver authentication | PASS |
| HT-02 | Driver dashboard verification | PASS |
| HT-03 | Student bus and route selection | PASS |
| HT-04 | Saved bus and pickup preferences | PASS |
| HT-05 | Tracking time restriction | DEFERRED |
| HT-06 | Simulated GPS tracking demo | PASS |
| HT-07 | Driver session persistence | PASS |
| HT-08 | Internet disconnection and recovery | PASS |
| HT-09 | Invalid driver credentials | PASS |
| HT-10 | Invalid bus number validation | PASS |
| HT-11 | Driver logout security | PASS |
| HT-12 | Student notification permissions | PASS |
| HT-13 | Real-world GPS tracking | PASS |
| HT-14 | Background GPS tracking | PASS |
| HT-15 | Real-world ETA accuracy | PASS |
| HT-16 | Notification delivery | PASS |

### Overall Testing Summary

| Category | Result |
|---|---|
| Automated Tests Passed at `a658b31` | 54 |
| Manual and Field Tests Passed | 15 |
| Reported Failed Tests | 0 |
| Deferred Tests | 1 |
| Android Release Builds | Successful |

The above results represent developer testing and reported field observations. Independent hybrid testing and official scoring by hackathon evaluators are pending.

---

## Hybrid Testing Scope

The current pilot testing scope is strictly limited to **Bus No. 18**.

Although the system contains configurations for buses 11, 18, 44, 56 and 63, the remaining buses have not been separately field-validated.

For independent verification, see [TESTING.md](TESTING.md) and [release verification and backend audit instructions](docs/VERIFICATION.md).

## Application Screenshots

<p align="center">
  <img src="WhatsApp%20Image%202026-12-30%20at%2012.33.00%20PM%20(1).jpeg" width="220">
  <img src="WhatsApp%20Image%202026-12-30%20at%2012.33.01%20PM%20(2).jpeg" width="220">
</p>

## Interactive Tracking Demo

The v1.0.0 screenshots below show simulated movement. Demo ETA uses straight-line distance and a fixed 30 km/h speed even where the older APK says “by road”. Live tracking uses OSRM road distance.

<p align="center">
  <img src="WhatsApp%20Image%202026-12-30%20at%2012.33.03%20PM%20(1).jpeg" width="220">
  <img src="WhatsApp%20Image%202026-12-30%20at%2012.33.03%20PM.jpeg" width="220">
</p>

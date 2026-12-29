# Tuya Wi-Fi Fish Feeder (Local) — SmartThings Edge Driver

> **Disclaimer:** Unofficial community-developed project. Not affiliated with, endorsed by, or supported by Tuya or Samsung SmartThings. Provided "as is" under the MIT License.

Local LAN SmartThings Edge driver for Tuya `ygwsq` / `cwwsq` Wi-Fi aquarium & turtle feeders (protocol `3.3` over TCP port `6668`) — no cloud polling or intermediary bridge required.

## Features
- **100% Local LAN Control:** Communicates directly from your SmartThings Hub to the feeder over your local network.
- **Feed & Portion Control (`1–20` Rotations):** Trigger immediate feeding or set the number of sequential auger rotations (`8s` spacing per activation) from the device card or SmartThings Routines.
- **Persistent Refill Tracking (`Rotations Since Refill`):** Automatically counts every auger rotation across hub reboots so you know when the hopper is running low.
- **Instant `Reset Counter` Push Button (App + Routines):** Dedicated `Reset Counter` momentary push button zeroes `Rotations Since Refill` back to `0 rotations` instantaneously from the device card or via SmartThings Routines (**Reset Counter → Push**).
- **Collision-Free Multi-Rotation Polling:** Pauses background status polling during multi-rotation feed sequences so single-socket Tuya `3.3` devices stay online throughout multi-serving feeds.

## Setup
1. Enroll your SmartThings Hub via the **[SmartThings Channel Invite Link](https://bestow-regional.api.smartthings.com/invite/WnlLK5ZN3B2K)** and install **Tuya Fish Feeder (Local)**.
2. In the SmartThings app, tap **+ > Add device > Scan for nearby devices** to create the **Tuya Fish Feeder** device.
3. Open **Tuya Fish Feeder > ⋮ > Settings** and enter your feeder's:
   - **IP Address** (reserve a static DHCP lease in your router)
   - **Device ID** (from the Tuya IoT Platform)
   - **Local Key** (16-character Tuya local key)
   - **Feed amount (activations)** (`1–20`, default `1`)
   - **Polling interval (seconds)** (`30–600`, default `60`)

## Sample SmartThings Routine Ideas

- **Scheduled Daily Feeding:** *If* time is **8:00 AM** (and **6:00 PM**) → *Then* `Tuya Fish Feeder → Pet feeder → Turn on` (dispenses your configured `Feeder portion`).
- **Low Hopper / Refill Alert:** *If* `Tuya Fish Feeder → Rotations Since Refill` is **Equal to or above `30`** → *Then* send a push notification *"Time to refill the fish/turtle feeder!"*
- **Reset Counter After Refill:** *Then* `Tuya Fish Feeder → Reset Counter → Push` (via a manual Routine, smart button, or voice assistant) to reset `Rotations Since Refill` back to `0 rotations`.
- **Vacation Double-Check Confirmation:** *If* `Tuya Fish Feeder → Pet feeder → Feeding` while Location Mode is **Away** → *Then* send a silent confirmation notification so you know scheduled feedings are running while away.

## License
This project is licensed under the **MIT License** — see the [LICENSE](LICENSE) file for details. Provided "as is", without warranty of any kind.

# Tuya Fish Feeder (Local) — SmartThings Edge driver

A SmartThings Edge driver for Tuya Wi-Fi pet feeders, talking to the device
**over the local network** with the Tuya 3.3 protocol. The Tuya cloud is used
once, to read the device's local key, and never again at runtime.

Written for the Tuya Fish Tank Feeder (Universal Version), product category ygwsq. Confirm the data points on any other feeder model before trusting the mapping.

## What it gives you

| Capability | What it does |
|---|---|
| `feederOperatingState` | Shows `idle` / `feeding`, and a **Feed** button |
| feederPortion | Number of feed activations sent by the next Feed action |
| `refresh` | Read the device now |

These are **standard SmartThings capabilities**, not custom ones. That matters
more than it looks: a driver built on custom capabilities also needs a
published presentation for each one, and a profile rename every time one
changes, or the app silently draws nothing. None of that applies here, and
the Aqara pet feeder speaks the same two capabilities, so two different
feeders read the same way in the app.

SmartThings labels the standard operating-state capability as Pet feeder even though this device is a fish feeder. The SmartThings device label is Tuya Fish Feeder; the standard capability wording cannot be renamed by the driver.

The driver has been adapted for the live ygwsq feeder rather than the older cwwsq pet-feeder schema.

### Which amount a Feed action uses

The portion control stores 1 to 40 feed activations. A Feed action sends DP 1 true once per activation, with an eight-second pause between activations so the auger can complete each cycle. A second Feed action is ignored while the sequence is already running.

**The Feed button does not ask for confirmation.** It starts dispensing immediately with the currently selected activation count.

## What it does not give you

**There is no food-level reading.** The device does not report whether the
hopper is empty, so no "out of food" alert can be built from it. This is a
limit of the hardware, not of the driver.

**There is no jam or fault reporting** in the device's documented data points
either. If the auger sticks, nothing in the standard set says so.

Both of these were checked against the device's own data point list, not
assumed from the product category.


## Data points

The live ygwsq fish tank feeder exposes two data points in the local snapshot:

| DP | Type | Used for |
|---|---|---|
| 1 | Boolean | Manual feed trigger and current feeding state |
| 6 | Integer | Reported by the feeder, but not used as a portion or countdown |

The standard SmartThings feederPortion value is stored by the driver. It is the number of separate DP 1 activations that one Feed action sends, not a value read from the feeder.

## SmartThings scheduling

Use a SmartThings routine to run the feeder at a chosen time or condition. Set the feed amount first, then run the Feed action. The driver performs the selected number of activations; no countdown capability is required.

Avoid creating a duplicate schedule in the Tuya app at the same time, because the Tuya schedule and SmartThings routine are independent.

## Install the SmartThings Edge driver

Enroll your Hub in the [Wajo357 SmartThings Edge Drivers channel](https://bestow-regional.api.smartthings.com/invite/o3jVLzv53R2V). After accepting the invitation, install **Tuya Fish Feeder (Local)** on the Hub, then choose **Add device, Scan nearby** in SmartThings.

The channel also contains other Wajo357 Edge drivers; use the driver named **Tuya Fish Feeder (Local)**.

## Setting it up

### 1. Get the local key

The local key is Tuya's equivalent of a device password. It is not visible
anywhere in the Tuya Smart app; it has to be read once through Tuya's
developer platform.

1. Create a free account at [iot.tuya.com](https://iot.tuya.com).
2. **Cloud → Create Cloud Project.** Set *Development Method* to **Smart
   Home**, and pick the **data center that matches your app account's region**
   — if it does not match, your devices never appear. The free tier allows one
   data center, but it can be changed later.
3. Authorize the project when asked (IoT Core is the service that matters).
4. **Devices → Link App Account → Add App Account**, then scan the QR code
   from the Tuya Smart app (*Me → scan icon*).
5. On your computer:

   ```
   pip install tinytuya
   python -m tinytuya wizard
   ```

   Answer with the project's Access ID and Access Secret, any device id, and
   your region. Say yes to downloading the name mappings and to polling local
   devices.

The wizard writes `devices.json`, which contains the **local key in plain
text**. Keep it out of any repository — this one's `.gitignore` lists it, but
the safer habit is to keep those files in a different folder entirely.

**The key changes if you reset or re-pair the device in the Tuya app.** If the
driver suddenly cannot reach a device that is plainly on the network, that is
the first thing to check.

### 2. Reserve the IP address

The driver is given a fixed address, so reserve it in your router's DHCP. If
you use UniFi, read the address it pre-fills **before** you save: it suggested
the wrong subnet entirely for this device.

### 3. Add the device

Install the driver, then in the SmartThings app choose **Add device → Scan
nearby**. One device is created. Open its settings and fill in:

- **IP Address** — the reserved address
- **Device ID** — from the Tuya platform, or from `devices.json`
- **Local Key** — from `devices.json`

The Device ID is case-sensitive and must be copied exactly. A mistyped ID can leave the device showing Online because the IP is reachable, while feed commands still target the wrong Tuya device.

It appears offline until all three are filled in; that is deliberate, rather
than reporting a device it cannot reach as present.

## Check your own data points

If your feeder is a different model, confirm the numbers before trusting this
driver's mapping. After running the wizard:

```python
import tinytuya, json
d = json.load(open("devices.json"))[0]
dev = tinytuya.Device(d["id"], d["ip"], d["key"])
dev.set_version(3.3)
print(dev.status())
print(d.get("mapping"))
```

The mapping is Tuya's own name for each number. If yours differs from the table
above, the constants at the top of src/init.lua are the only place that needs
changing.

## Protocol notes

Tuya 3.3 is the straightforward version: AES-128-ECB with the local key used
directly, a CRC-32 over each frame, and no session negotiation. Control writes
include gwId, devId, and uid; omitting gwId can make a Tuya 3.3 feeder
acknowledge poorly or ignore the feed command. Versions 3.4 and 3.5 negotiate
a session key first; **this driver does not implement that** and says so plainly
rather than failing in a confusing way.

Each request opens a TCP connection to port 6668, sends one frame, reads the answer and closes. The device drops idle connections anyway, so holding one open buys nothing.

## Licence

The driver code here is mine to license; see LICENSE.

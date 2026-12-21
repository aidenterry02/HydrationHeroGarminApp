# Hydration Hero

A Garmin Connect IQ watch app that points you to the nearest water source or liquor store.

## Features

- Press START (or tap the screen) to switch between water sources and liquor stores
- Finds real nearby drinking water and liquor stores from OpenStreetMap via the Geoapify Places API (needs the watch paired with the Garmin Connect app on your phone)
- Distance to the nearest location, in km or miles depending on your watch settings
- Compass arrow that points at the target relative to the way the watch is facing
- Continuous GPS tracking

## Supported devices

Fenix 7, 7S, 7X and their Pro variants (see `manifest.xml`).

## Building

1. Install the Garmin Connect IQ SDK (via the SDK Manager) and the Monkey C VS Code extension.
2. Get a free Geoapify API key at https://myprojects.geoapify.com, copy `source/ApiKey.mc.example` to `source/ApiKey.mc` and paste the key in. `ApiKey.mc` is git-ignored.
3. Create a developer key once, and keep it out of git:
   ```
   openssl genrsa -out developer_key.pem 4096
   openssl pkcs8 -topk8 -inform PEM -outform DER -in developer_key.pem -out developer_key.der -nocrypt
   ```
4. Build and run in the simulator:
   ```
   monkeyc -f monkey.jungle -d fenix7 -y developer_key.der -o bin/HydrationHero.prg
   connectiq
   monkeydo bin/HydrationHero.prg fenix7
   ```
   In the simulator use Simulation > Set Position to give it a GPS fix.

## Project structure

```
├── manifest.xml           # App id, devices, permissions
├── monkey.jungle          # Build configuration
├── resources/
│   ├── drawables/         # Launcher icon
│   └── strings/           # UI strings
└── source/
    ├── MainApp.mc         # App entry, GPS and compass listeners
    ├── MainView.mc        # Drawing
    ├── MainDelegate.mc    # Button / tap handling
    ├── PlaceSearch.mc     # Online lookup of nearby places
    ├── Utils.mc           # Distance and bearing math
    └── Locations.mc       # Location data
```

## Saved locations

Places are looked up online (Geoapify), within 8 km first and then 40 km. You can also add your own spots as `[latitude, longitude]` pairs in `source/Locations.mc`; saved spots within 40 km are included when picking the nearest.

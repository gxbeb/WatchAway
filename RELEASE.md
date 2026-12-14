# WatchAway v1.0.1

The picker now opens on **Likely watches**. Switch to **All devices** for custom names. Suggestions use Bluetooth names and signal strength. You choose the watch.

- Choose a nearby watch and preview the signal before enabling automatic locking.
- Set a Bluetooth cutoff and a delay from 5 to 90 seconds. Returning cancels the countdown.
- Use a native Lock Screen event with a fallback when Automation access is unavailable.
- Monitor from a notch-aware menu bar panel with optional launch at login.

Download **Source code (zip)**, extract it, and run `bash build.sh` from the extracted folder on a Mac with Xcode or its Command Line Tools. Extract `build/WatchAway.zip` outside cloud-synced folders and move the app to Applications. This release does not include a notarized binary.

Bluetooth range is approximate. The countdown begins after detection. Test in preview first and keep macOS idle locking enabled.

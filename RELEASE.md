# WatchAway v1.0.1

The picker now opens on **Likely watches**. Switch to **All devices** for custom names. Suggestions use Bluetooth names and signal strength. You choose the watch.

- Choose a nearby watch and preview the signal before enabling automatic locking.
- Set a Bluetooth cutoff and a delay from 5 to 90 seconds. Returning cancels the countdown.
- Use a native Lock Screen event with a fallback when Automation access is unavailable.
- Monitor from a notch-aware menu bar panel with optional launch at login.

Download **Source code (zip)**, extract it, and run `bash build.sh` from the extracted folder on a Mac with Xcode or its Command Line Tools. Extract `build/WatchAway.zip` outside cloud-synced folders and move the app to Applications. This release does not include a notarized binary.

Bluetooth range is approximate. The countdown begins after detection. Test in preview first and keep macOS idle locking enabled.

## Inspiration

WatchAway was inspired by [*Why Police Can't Unlock Your MacBook* by TheFreshFanatic](https://www.youtube.com/watch?v=7JmtGWjMj28&t=85s). The section about an open, signed-in laptop raised a simple question. What if your Mac could lock itself when you walked away wearing your Apple Watch?

WatchAway requests a screen lock. Your session stays open, so keep your usual security settings enabled.

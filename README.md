# WatchAway

A lightweight and offline macOS menu bar app that locks your Mac when you walk away wearing your Apple Watch. Choose your watch, preview its Bluetooth signal, and tune the distance and delay to your desk. No watch app, account, or server is required.

## Build and install

The first release is distributed as source. Tested on an Apple silicon Mac with macOS 27.2.1 and Swift 6.4.2. Other configurations are unverified. Install Xcode or the Xcode Command Line Tools, then open Terminal in the extracted project folder and run

```sh
bash build.sh
open build
```

Extract WatchAway.zip in a local folder outside iCloud Drive, then move WatchAway.app to Applications and launch it. The build script signs the app locally. It does not use a Developer ID certificate or Apple notarization. When updating, quit your old copy first. macOS may ask you to authorize the new build again.

## Set up your watch

1. Allow Bluetooth access and hold your watch near your Mac. Click the watch icon if the setup panel closes.
2. Start with **Likely watches**. Apple Watch names appear first, then other watch names. Stronger readings rank higher in each group. Use **All devices** if your watch has a custom name. The last four characters identify the local Bluetooth UUID. Other devices can have similar names. If the watch is missing, wake it and click **Rescan**.
3. Start in preview. The app arms after three readings at least 5 dB above the cutoff. Walk away and return to check the simulated lock result. Raise the cutoff toward zero to trigger closer, or lower it if you get false alarms.
4. Choose **Authorize** to permit the Lock Screen Apple event to loginwindow. If unavailable, WatchAway falls back to the immediate lock function, which can turn off the display after a few seconds.
5. Choose a delay and turn on **Auto-lock**. A filled shield means the app is armed. Verify a real lock when convenient. **Open at login** is optional. To switch devices, turn Auto-lock off and choose **Change watch**.

## What the timer measures

The countdown starts when the watch signal falls below the cutoff or a scan times out. A signal at or above the cutoff cancels it. A five-second delay measures five seconds from detection. In steady use the app waits around 2.5 seconds between scans and allows four seconds for a missing watch, so a complete disappearance can take about 11.5 seconds or longer to lock.

Core Bluetooth scans stop when the chosen watch responds. If a unique system Bluetooth name matches at setup, the app also saves its address for slower fallback readings. Those readings can be cached. After arming, a missing signal, failed read or disabled Bluetooth can trigger a lock. An unchanged fallback value expires after 150 seconds. The app suspends monitoring during session lock and sleep.

## Privacy and limitations

- Nearby names are shown during discovery. The chosen device name, UUID, optional address and settings stay in local preferences. No analytics or network service is included.
- Bluetooth signal strength varies with walls, orientation and interference. The watch can be detected while off your wrist. A nearby watch left on your desk can leave the Mac unlocked.
- WatchAway requests a screen lock. It does not unlock, sign out, shut down, inhibit sleep or change power settings. Keep normal macOS idle locking enabled.
- The lock event and private fallback can change with macOS updates. Verify behavior after upgrading. To uninstall, disable Open at login, quit the app and remove it from Applications.

## Development

Run `bash test.sh` while the Mac is unlocked to test signal handling, recovery and the countdown with simulated readings. The tests do not issue a lock. The app bundle version and privacy descriptions are in Info.plist. See [release notes](RELEASE.md).

## Inspiration

WatchAway was inspired by [*Why Police Can't Unlock Your MacBook* by TheFreshFanatic](https://www.youtube.com/watch?v=7JmtGWjMj28&t=85s). The section about an open, signed-in laptop raised a simple question. What if your Mac could lock itself when you walked away wearing your Apple Watch?

WatchAway requests a screen lock. Your session stays open, so keep your usual security settings enabled.

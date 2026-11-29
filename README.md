# DroidBat

Menu-bar app that shows an Android phone's battery on the Mac and alerts when it needs attention. Built for a phone with a dead screen: the Mac is the only place to see the battery.

Menu bar: `📱 87%` (`⚡` when charging, `?` when the last check failed, `…` while starting, `–` when the phone has never answered).

## Alerts

| Alert | Fires at | Re-arms when |
|---|---|---|
| Low | ≤ 20 % on battery | ≥ 25 % |
| Critical | ≤ 10 % on battery | ≥ 15 % |
| Full | 100 % while charging | unplugged or < 95 % |
| Hot | ≥ 45 °C | ≤ 42 °C |
| Unreachable | no answer for 15 min | phone answers (posts "reachable again") |

Thresholds are constants in `Sources/DroidBatCore/AlertPolicy.swift`.

## How it reads the phone

One `adb shell` call per check reads `/sys/class/power_supply/battery/{capacity,status,temp}` (falls back to `dumpsys battery`). Checks run every 5 min, every 1 min near a threshold, every 2 min while unreachable, and 10 s after the Mac wakes. Nothing runs between checks; `make resources` measures idle CPU, memory footprint, and the CPU cost of one check.

Connection: USB if plugged in, else Wi-Fi adb at the IP in `~/.config/droidbat/ip` (port 5555 unless the file says `ip:port`). Overrides: `DROIDBAT_IP`, `DROIDBAT_ADB`.

```sh
mkdir -p ~/.config/droidbat && echo 192.168.1.50 > ~/.config/droidbat/ip
```

Wi-Fi adb setup: with the phone on USB, run `adb tcpip 5555`. It lasts until the phone reboots.

## Use

```sh
make install     # build, copy to ~/Applications, launch
make run         # build and launch from build/
make test        # unit tests
make resources   # 60 s CPU/memory budget check
.build/debug/DroidBat --print   # one reading in the terminal
```

Menu: Refresh Now, Send Test Alert, Launch at Login, Quit.

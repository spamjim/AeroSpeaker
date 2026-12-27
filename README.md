# Dayton Audio AERO speaker tools

Do you have an AERO speaker from DaytonAudio but cannot use it because the companion mobile app no longer works? This project solves most of your problems. 

Use the Wi-Fi side of a Dayton Audio AERO speaker without the outdated Hi-Fly app: play internet radio from a web page, and program the six preset buttons on the remote.

These tools talk directly to the speaker over your home network. They were written for and tested on one AERO (LinkPlay A28 module, firmware 3.6.4009). Other LinkPlay-based speakers may respond to the same commands, but that is untested.

| File | What it does | Runs on |
|---|---|---|
| `aero-remote.html` | Station buttons, stop, volume, mute, sleep timer, wake-up alarm, and what each station is playing | Any phone or PC browser |
| `aero-restore.js` | Refills the preset buttons with one tap | Android, in the [HTTP Shortcuts](https://http-shortcuts.rmy.ch/) app |
| `aero-preset.ps1` | Lists, changes, restores and plays presets | Windows PowerShell |
| `aero-stations.json` | Station list used by `aero-preset.ps1` | |

## 1. Connect the speaker to Wi-Fi

No app is needed. The speaker only supports 2.4 GHz Wi-Fi.

1. Press **Source** until the light is dark blue (Wi-Fi mode).
2. Hold **Source** for 3 to 5 seconds to reset the Wi-Fi settings.
3. On a phone or PC, join the speaker's own Wi-Fi network.
4. Open `http://10.10.10.254` in a browser, choose your home network and enter its password.
5. Reconnect your phone or PC to your home network.

## 2. Set the speaker's address

Find the speaker's IP address in your router's device list, and reserve it there so it doesn't change. The files use `192.168.1.38`; replace it with yours:

- `aero-remote.html` and `aero-restore.js`: the `SPEAKER` line near the top of the code
- `aero-preset.ps1`: the default value of `$Speaker`, or add `-Speaker <address>` to each command

## 3. Use the tools

### Web page

Save `aero-remote.html` to your device and open it in a browser. Edit the `STATIONS` list to change the stations.

- If the browser asks to access devices on your local network, allow it.
- The page can't read the speaker's replies, so the volume slider, sleep timer and wake-up alarm show what was last set from that device, and "On now" shows what each station is airing rather than what the speaker is doing.
- The wake-up alarm plays a station every day, on weekdays or on weekends. Leave the speaker on, and check the volume, because the alarm plays at the last level used. Set it again after a daylight saving change. Don't rely on it as your only alarm: it needs the internet and a working station.
- Ad blockers can hide some of the "On now" titles. **Title report** at the bottom of the page shows why a title is missing.

### PowerShell

Run these from the folder that holds the files:

```powershell
powershell -ExecutionPolicy Bypass -File .\aero-preset.ps1 list
powershell -ExecutionPolicy Bypass -File .\aero-preset.ps1 restore
powershell -ExecutionPolicy Bypass -File .\aero-preset.ps1 set -Slot 5 -Name "Station name" -Url "http://stream.address/here"
powershell -ExecutionPolicy Bypass -File .\aero-preset.ps1 play -Slot 1
```

### Android

In HTTP Shortcuts, create a **Scripting Shortcut**, paste in the contents of `aero-restore.js`, and add it to your home screen.

Each tool keeps its own station list, so make any change in all the ones you use.

## Limitations

- **Only one preset survives a power-off.** The speaker permanently keeps the stream address of just one preset; these tools make that the first station in the list. The others stop working when the speaker is turned off, including with the remote, until you run a restore.
- **Streams must use `http://`.** The tested speaker can't play `https://` streams, or `http://` addresses that redirect to `https://`.
- **No sound modes or timed power-off.** The tested speaker accepts the LinkPlay equalizer and `setShutdown` commands, but they have no effect. The sleep timer on the web page stops playback instead, and leaves the speaker on.
- **Station addresses change.** If a button stops working after a restore, look for a new stream address.

## How it works

- Playback, volume and mute use the speaker's HTTP commands, such as `http://<speaker>/httpapi.asp?command=setPlayerCmd:play:<url>`.
- The sleep timer sets a one-time "stop playback" alarm in the speaker's third alarm slot (`setAlarmClock:2:1:2:HHMMSS`, in UTC), replacing any alarm already there.
- The wake-up alarm uses the first slot in the same way: `setAlarmClock:0:2:1:HHMMSS:<url>` for every day, or `setAlarmClock:0:4:1:HHMMSS:<days>:<url>` for chosen days, where `<days>` is a two-digit hex number (Sunday is 01, Monday 02, Tuesday 04, and so on, in UTC).
- Presets use its UPnP `PlayQueue` service on port 49152. A playlist made with `CreateQueue` keeps its stream address through a power-off, but only one can exist. `AppendQueue` adds the others, and `SetKeyMapping` assigns playlists to buttons.
- Browsers can't send the `SOAPACTION` header the preset service requires, so the web page can play stations but can't restore presets.

This is an unofficial project, not affiliated with Dayton Audio, LinkPlay or the radio stations.

## License

[MIT](LICENSE)

## Reference Documents

- [AERO User Manual](https://www.parts-express.com/pedocs/manuals/300-6504--dayton-audio-aero-wi-fi-bluetooth-speaker-manual.pdf)
- [Hi-Fly Audio App Guide](https://www.parts-express.com/pedocs/manuals/dayton-audio-hi-fly-audio-app-guide.pdf)



# The watch remote

Status: it builds, and pairing, messages and aiming are tested in code. It has not run
on a real watch or over real Bluetooth yet.

## Put it on your watch

A free Apple account is enough. The app then stops opening after 7 days, and needs step 4 again.

1. On the Mac, choose Use Apple Watch as Remote in Air Pointer's menu, and allow Bluetooth.
2. Open `Watch/AirPointerWatch.xcodeproj` in Xcode. Under Signing & Capabilities, choose your team.
   If the bundle identifier is taken, change its first part to something of your own.
3. Connect your iPhone to the Mac, and open Window, Devices and Simulators in Xcode. Keep the
   watch unlocked and near, and trust the Mac on it if it asks. Then turn on Settings, Privacy
   & Security, Developer Mode on the watch, which only appears now. The watch restarts.
4. Choose your watch at the top of the Xcode window and press Run.
5. The watch shows a number. If the Mac shows the same one, click Allow. This is only needed once.

## Use it

| | Turning your wrist | Sliding a finger |
|---|---|---|
| Start | Tap once | Touch the watch |
| Point | Turn your forearm, like a stick pointing at the screen | Slide |
| Click | Tap, or double tap thumb and finger | Tap, or double tap thumb and finger |
| Drag | Keep a finger down and turn | Rest a finger until it buzzes, then slide |
| Scroll | Turn the crown | Turn the crown |

Turning your wrist never takes the pointer by itself. Touching the trackpad or keyboard
takes it back, until you tap the watch again. If it points the wrong way, switch on Reverse
Direction in the app's settings.

watchOS puts the app to sleep soon after your last touch. In the watch's Settings, under
Display & Brightness, set Wake Duration to 70 seconds, and under General, Return to Clock,
set it to After 1 hour.

## Battery

Nobody seems to have published what this costs, so the app measures it: use it for more
than five minutes and look in its settings. Sliding a finger should cost less, because the
motion sensors stay off. Nothing runs while the app is not on the screen.

## How it is kept safe

Anything in Bluetooth range could otherwise click on your Mac. The two make a key together
(Curve25519) and show a six-digit code from it. The watch promises its key before it sees
the Mac's, so somebody in between cannot search for keys that give the same code. Every
message is then signed and counted, so none can be forged or played again. Messages are
signed but not hidden: someone nearby with the right equipment could see how the pointer
moves.

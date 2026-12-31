# The watch remote

Status: it builds, and pairing, messages and aiming are tested in code. It has not run
on a real watch or over real Bluetooth yet.

## Put it on your watch

It is an app for the watch alone. Nothing appears on the iPhone, which only passes it on.
A free Apple account is enough. The app then stops opening after 7 days, and needs step 6 again.

1. Connect the iPhone to the Mac with a cable, unlock it, and tap Trust if it asks. The cable
   matters for the first time only. Keep the watch on your wrist, unlocked, with Bluetooth and
   Wi-Fi on for both.
2. In Xcode, open Window, Devices and Simulators, and choose the iPhone. The watch should be
   listed with it. If the watch asks whether to trust the Mac, allow it.
3. On the watch: Settings, Privacy & Security, Developer Mode. It only appears after step 2.
   Turn it on, let the watch restart, then confirm.
4. On the Mac, choose Use Apple Watch as Remote in Air Pointer's menu, and allow Bluetooth.
5. Open `Watch/AirPointerWatch.xcodeproj` in Xcode. Under Signing & Capabilities, choose your
   team. If the bundle identifier is taken, change its first part to something of your own.
6. Choose your watch at the top of the Xcode window and press Run. The first time takes a few
   minutes. If the watch says the developer is not trusted, allow it on the iPhone under
   Settings, General, VPN & Device Management.
7. The watch shows a number. If the Mac shows the same one, click Allow. This is only needed once.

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

# Pocket Arena

An AR-style first-person shooter for **Android (APK)** and **PC (Windows / Linux)**, built with Godot 4.4.
Inspired by your video: live camera background, gyro aiming, FIRE / AIM / RELOAD buttons, segmented ammo bar,
health bar, damage numbers, red damage vignette, "LOW AMMO" / "SCAN THE FLOOR FOR AMMO" hints,
free-for-all match, podium, DEFEAT/VICTORY screen with XP bar and "Run it back".

## Get the APK with GitHub (no installs on your side)

1. Create a new repository on github.com (private is fine).
2. Upload everything in this folder (drag and drop in the browser, or `git push`). The `.github` folder must go too.
3. Open the repo's **Actions** tab, then **Build Pocket Arena**. It starts by itself on push, or press **Run workflow**.
4. After about 5-10 minutes, open the finished run. Under **Artifacts**:
   - `PocketArena-android-apk` contains `PocketArena.apk` (copy to the phone and install; allow "unknown sources")
   - `PocketArena-windows` contains the `.exe` (PC)
   - `PocketArena-linux` contains the Linux build
5. If a job fails, open it, copy the red error lines and send them to me and I'll fix them.

## Run on PC while developing

Install Godot 4.4 (godot.org), open this folder as a project and press F5.
Controls: WASD move, mouse look, left click fire, right click aim, R reload, Esc pause.
Add `-- --touch` to the run arguments to test the touch layout on PC.

## Phone controls

- Move the phone to aim (gyro). You can also drag on the right side of the screen to look.
- Left thumb on the left half of the screen: floating joystick.
- FIRE (bottom right), AIM (bottom left, hold to zoom), RELOAD (above fire).
- Main menu toggles: LIVE CAMERA (AR) vs VIRTUAL ARENA, and GYRO on/off.

## Models included

Your three models are already in the project and wired up:

| File | Model |
|---|---|
| `assets/weapons/pistol.glb` | Pistol by Quaternius |
| `assets/weapons/smg.glb` | Submachine Gun by Quaternius |
| `assets/hands/hands.glb` | FPS Rig by J-Toastie (arms + animations) |

The game hides the Glock that comes inside the FPS rig, attaches the Quaternius gun to the right hand's
`Root` bone, and plays the rig's Idle, Shoot (pistol) and Reload animations.
Keep the credits (Quaternius, J-Toastie) if you publish the game.

**Swapping or adding models:** replace the files with the same names. Guns should point down +X like the
Quaternius ones (the code turns them to face forward) with the grip near the model's origin.

**If a gun floats away from the hands:** edit these at the top of `scripts/game.gd`:
`RIG_GUN_POS` (grip position in the rig's units), `GUN_SCALE`, `RIG_SCALE`, and per-weapon
`hip_offset`, `ads_offset`, `muzzle`. Optional enemy model: `assets/props/bot.glb`.

## Performance choices

Compatibility (OpenGL) renderer, no MSAA, no dynamic lights, hitscan bullets (no physics projectiles),
pooled tracers and impacts, one-draw-call HUD, shadows off on phones, arm64 release build. Frame rate is uncapped
so 90 and 120 Hz phones run at their full refresh rate.

## Tuning

- `scripts/match.gd`: `KILL_LIMIT`, `TIME_LIMIT`, `BOT_COUNT`, arena size.
- `scripts/game.gd`: weapon damage, magazine size, fire rate, recoil, spread.
- `scripts/bot.gd` / `skill` in match.gd: bot difficulty.

## Known limits (please read)

- Enemies are **bots** in 3D placed over the camera view. Detecting real people in the camera feed, or online
  multiplayer like in your video, needs a server and extra work and is not included.
- This project was written without being able to launch Godot in my environment, so the first GitHub build is the first real test.
  The most likely small fixes are listed below; send me any error text and I'll patch it.
- Gyro feels inverted? Flip `GYRO_YAW_SIGN` / `GYRO_PITCH_SIGN` at the top of `scripts/player.gd`.
- Camera image sideways or blank? Switch to VIRTUAL ARENA in the menu and tell me the phone model; the camera
  rotation code is in `scripts/camera_bg.gd`.
- Android signing: `android/pocketarena.keystore` is a hobby key so updates install over old versions.
  Make your own key before publishing to Google Play.

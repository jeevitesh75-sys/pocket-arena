POCKET ARENA - REAL PLAYER MODE (two phones, live camera)
==========================================================

WHAT THIS IS
  Two real people, two phones, same room/street. Each phone shows its live camera
  with your gun on top. The other person IS the enemy. You aim at them with the
  phone, shoot, and damage numbers pop up on them, like in your video.
  First to 5 eliminations or 120 s. "RUN IT BACK" keeps the same opponent.

IMPORTANT: THIS ZIP IS SOURCE, NOT AN APK
  I had no Godot / Android SDK / network in my workspace, so I could not build
  an APK. The code was written against Godot 4.4.1 (the version inside your APK)
  and cross-checked by hand, but it has NOT been compiled or run on a phone.
  If Godot prints any error when you build, send me the exact text and I will fix it.

CONTENTS
  new_scripts/net_session.gd    phone-to-phone link (ENet over Wi-Fi/hotspot, auto-discovery)
  new_scripts/remote_player.gd  hit box that stands in for the real opponent
  new_scripts/mp_overlay.gd     Solo/Host/Join screen, MARK + distance buttons, enemy name tag
  changed_scripts/match.gd      FULL replacement (includes your earlier gyro + compile fixes)
  changed_scripts/results.gd    FULL replacement (CONTINUE now closes the phone link)
  player.gd is NOT changed - keep the gyro-fix version you already have.

BUILD STEPS (in your Godot 4.4.1 project)
  1. Copy the 3 files in new_scripts/ into res://scripts/
  2. Replace res://scripts/match.gd and res://scripts/results.gd with the ones in changed_scripts/
     (if your repo copies have comments you want to keep, merge instead - the recovered
      files have none).
  3. Project > Export > Android preset > Permissions: tick  INTERNET  and  ACCESS_NETWORK_STATE
     (your current APK has NO Internet permission - without it the phones cannot connect).
     CAMERA stays ticked.
  4. Export APK. Signed with a different key than before -> uninstall the old build on both phones first.
  5. Install on BOTH phones.

HOW TO PLAY
  1. Both phones on the same Wi-Fi, or one phone's hotspot with the other joined to it.
  2. Start a match. A screen appears:  SOLO (BOTS) / HOST / JOIN.
     Phone A taps HOST (shows its IP).  Phone B taps JOIN - A appears in the list, tap it
     (or type A's IP and CONNECT).
  3. 3-2-1-GO. Stand 3-10 m apart, facing each other.
  4. AIM AT THE OTHER PERSON and tap MARK ENEMY. This tells your phone where they are.
     The button on its left sets the distance (2/3/5/8/12 M) - tap to cycle, pick what is closest.
     A name tag + health bar appears on them. If they walk, or the view drifts, aim at them
     again and tap RE-MARK. An arrow at the screen edge shows which way they are.
  5. Shoot. Aim at the chest = body shot, a bit above = headshot (2x). A hit on you flashes
     your screen; at 0 HP you are tagged out and respawn after 2.5 s.
  Ammo refills automatically every 8 s in this mode (no walking to floor pickups).

HOW IT WORKS / LIMITS (be aware)
  - The phones cannot measure each other's position, so the enemy is a marked
    direction + distance in your own view, not automatic body tracking. Marking again is
    the "tracking". Both players should re-mark when anyone moves a lot.
  - Gyro heading slowly drifts (no compass), so re-mark every so often.
  - Your health is decided on your own phone; the shooter's phone sends "I hit you for N".
  - Walking is real-life only in this mode (joystick movement is off).
  - On a 0-0 timeout both phones show VICTORY (same tie rule as solo).
  - Hotspots/Wi-Fi with "client isolation" (many guest/public networks) block this.
    If JOIN finds nothing, type the host's IP; if that fails too, use a phone hotspot.

TUNING
  remote_player.gd  BASE_Y        raises/lowers the headshot line (higher = harder headshots)
  remote_player.gd  hit radius     clampf(0.35 + dist*0.03, 0.4, 0.8)  (bigger = more forgiving)
  match.gd          MP_CAM_Y       virtual eye height (1.5 m)
  match.gd          MP_AMMO_EVERY  seconds between auto ammo refills
  match.gd          KILL_LIMIT / TIME_LIMIT
  mp_overlay.gd     DISTS          the distance presets

NEXT STEP IF YOU WANT TRUE "NO MARKING" TRACKING
  Add on-device person detection (ML Kit / MediaPipe Android plugin) so the phone finds the
  person in the camera frame by itself. That needs a native Android plugin build, which
  I cannot do without the Android SDK. It can be layered on top of this: the plugin would
  just call remote.mark() automatically every frame.

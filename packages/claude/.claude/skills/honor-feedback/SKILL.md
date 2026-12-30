---
name: honor-feedback
description: >-
  Prepare a bug report for Honor's feedback form (Settings / System & updates / User experience improvement / Feedback on device issues on the user's Honor phone, MagicOS): gather evidence over adb, pick the issue types, faulty apps, frequency and logging choice, and write the description of at most 500 characters. Use when the user wants to report a phone, MagicOS or preinstalled-app problem to Honor.
argument-hint: "[the problem, or where it is written down]"
---

Arguments: $ARGUMENTS

The user fills in and submits the form; never tap through it for them.

## Gather

1. The problem: what goes wrong, in which app, and how to trigger it. Take it
   from the arguments and the conversation; ask only for what is missing.
2. Evidence over adb (USB debugging is usually on):
   - Build: `adb shell getprop ro.build.display.id`.
   - Version of each app involved:
     `adb shell dumpsys package <pkg> | rg -m1 versionName`.
   - The state that shows the fault (`dumpsys <service>`, `settings`,
     overlays), with the exact field names and values.
   - A screenshot of the symptom when it is visible
     (`adb exec-out screencap -p`), cropped to the relevant area, in the
     scratchpad. Ask the user to put the symptom on screen when it is not.
3. Read the form on screen with
   `adb exec-out uiautomator dump /dev/tty` (activity
   `com.hihonor.detectrepair/.selfservice.FeedbackTabActivity`). For a long
   list, ask the user to scroll or read it out instead of scripting swipes:
   sub-items carry no resource-id, so scraping is slow and unreliable.

## Fill in

- **Type** (up to three): the single closest subtype below. Add a second one
  only when it is a separate symptom; extra types blur the routing.
- **Faulty app** (several allowed): the app where the symptom shows, plus the
  system package that actually draws or runs the faulty part (for example
  Android System for framework code inside an app's window). Leave out
  packages that are not involved, even if their names sound close
  (System UI does not draw an IME's own window).
- **Frequency of occurrence**: the "every time" option when the steps
  reproduce it; otherwise what the user saw.
- **Enable logging**: only when a log could show the fault (crashes, hangs,
  connectivity). Leave it off for display faults; a screenshot shows those.
  The form handles logs itself: it collects the last 20 minutes of logs,
  then prompts the user to record a reproduction. During that recording,
  help only if the user asks: once they say it is running, trigger the
  symptom over adb. After the prompted recording is attached, the form
  accepts extra screenshots and recordings, but not logs, so the adb
  evidence goes into the description.
- **Description**: at most 500 characters, plain text. It says what goes
  wrong, how to trigger it, the evidence that points to the system (exact
  dumpsys values), what stock Android does instead, and the build, app
  versions and navigation mode. No personal details. Save it to
  `~/Desktop/honor-<subject>-feedback.txt`, check the length with `wc -c`,
  and print it in a `text` block.
- **Attachments**: added after the prompted recording; the cropped
  screenshot (pushed to the phone with `adb push` if it was made on the
  computer) and any other recordings that show the fault.

## After submitting

Ending a feedback session can leave logcat silenced. Always run
`adb shell getprop persist.log.tag`, and remind the user to do so too
if they submit later. `M` or empty is fine; for `S` or `E`, restore
logging with `adb shell 'setprop persist.log.tag ""'`. A "Logs enabled" notification
that is still showing means a capture is still running; the user ends it
with that notification's Exit button.

## Issue types

Form as of MagicOS 11.0.0.135 (category: subtypes).

- System & performance: Automatic power off/restart; System lag
- App usage issues: App freeze/crash/no response; App lag/slow loading;
  Message delay/no notification; Audio/video lag/blur; Abnormal display;
  Overheating and power consumption during app use; Other functional
  anomalies; Google app issues; Note loss
- Charging and battery: Short battery life; Severe device overheating;
  Abnormal charging
- Network & connectivity: No signal/weak signal; Unable to make calls/call
  issues.; Mobile network call quality; No network access; Wi-Fi issues;
  Bluetooth connection issues; GPS issue; NFC issue; SMS issue
- Camera: Unable to take photos; Camera lag; Poor photo quality
- Audio devices: No sound/Noise/Poor sound quality
- Other components: Face/fingerprint recognition issues; Motor vibration
  issues; Other device anomalies
- Honor Connect: Vehicle connectivity issue; Cross-device collaboration
  issue; USB connection error

Other fields: the description of the problem and how to reproduce it
(required), Contact info (required, pre-filled), Email.

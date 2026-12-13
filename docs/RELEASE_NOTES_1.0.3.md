# SpacedOut 1.0.3

## Start with one small action

- Every reminder has an optional **First step (shown when due)** field in Edit. A reminder with a first step offers **Start 2 min** as its primary due action; without one, **Complete** stays primary.
- The full-screen alert shows the private reason beneath the reminder title. It remains local to this Mac and is never included in notification banners or Apple Reminders/Calendar sync.
- Starting begins a quiet two-minute countdown. The full-screen alert softens and stays with the countdown, then advances to the next due reminder. The widget shows **In progress soon** during the countdown and **In progress** afterward.
- A second due alert waits while a quiet countdown is active. **Later** returns the reminder to an upcoming due time and increments its snooze count; **Already done** is always an explicit completion action.
- Snooze patterns appear quietly as **Snoozed N×** in the widget and due alert. After two snoozes, the row offers **Adjust plan**.
- The widget groups due reminders under **Still open** with a neutral visual treatment.
- Existing state files remain readable. Countdown progress is recovered from the saved start time, so relaunch does not restart the two minutes or mark work complete.

## Privacy and sync

First-step text, private reasons, and quiet-start state remain local. Apple sync continues to use only the reminder information needed for its title and schedule. Private reasons appear only in the in-app full-screen alert, never in system notification banners.

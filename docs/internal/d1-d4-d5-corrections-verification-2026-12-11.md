# Verification note - contents of commit 968738c (D1/D4/D5 corrections)

Date: 2026-12-11. Base: branch `feat/notification-kit-oem-coverage-2026-12-10`
at `9f1edfad03405691d5a6f8af87ba2010a790e78e`, tree clean at STEP 0;
package 253 passed / coverage 854/854 = 100% / example 77 passed
(measured fresh at STEP 0 this session). Report-only verification; no
code or test changed.

Method: the full `git show 968738c38d95f46e4562737c2fd1902e5283254d`
patch was read this session (1 file, `docs/internal/oem-notification-coverage-report-2026-12-10.md`,
+102/−48 - docs-only premise already proven in the OEM report), and
each of the 6 items was then located at current source with the line
numbers below (all read this session). Verdicts:

## Item 1 - D4-DETECT follow-up defect with decision owner: PRESENT

968738c replaced the old "load-bearing platform limitation" paragraph
with the named follow-up defect "**Follow-up defect D4-DETECT (open -
copy unified, detection gap open; D4 is NOT complete)**", including
"**Decision owner requested** (senior/kit-owner decision: accept
request-path-only detection, change kit permission-status semantics,
or track an upstream `permission_handler` change)" and "fixing
D4-DETECT … is explicitly NOT fixed in this round. **D4 device
verification is blocked on D4-DETECT**". Current location:
`docs/internal/oem-notification-coverage-report-2026-12-10.md:825-845`.

## Item 2 - D4 device row note: PRESENT

968738c changed the D4 device-table row to "NEEDS DEVICE - BLOCKED on
D4-DETECT" and added the note: "even with a connected device, the
inbox *status* path may not reach USER_FIXED (permission_handler_android
14.2.1 status checks can never resolve permanently-denied), so the
device check cannot confirm the D4 fix until the detection gap is
resolved." The device-verification section was later rewritten by the
device-verification commit (`6b2b11a`) and its corrections (`168b01a`),
so the current row/note wording evolved (row now: "BLOCKED on
D4-DETECT (detection gap; device available) - D4 is not
device-verified", `oem-notification-coverage-report-2026-12-10.md:954`;
note at `:1008-1014`: device was connected, block is the detection
gap, D4 is not device-verified). The item's substance - connected
device still cannot confirm D4 via the status path - is present in
both the 968738c patch and the current text.

## Item 3 - D1 steps 1–2 fallback justification: PRESENT

968738c added the paragraph beginning "Why the App Info fallback is
deliberately not used for steps 1–2:" (routing through
`openReliabilitySettings` would open the battery-optimization list or
this app's own App Info page; neither is Phone Master nor contains
its in-app autostart toggle; explicit reason + manual instruction is
the honest behavior). Current location:
`oem-notification-coverage-report-2026-12-10.md:886-899`. Per the
phase brief it is cited, not re-derived - and it is also reproduced
as a block quote in the device-verification section at `:972`ff for
reviewer evaluation. Present.

## Item 4 - merely-denied assertion: PRESENT

968738c's report text confirms the existing test "explicitly asserts
the plain denied copy in `NotificationPermissionStatus.denied` - not
merely that the two paths match", citing `demo_app_test.dart:518-520`
and assertion lines 530-536 / 542-548 (report `:852`ff). Verified at
source this session: `example/test/demo_app_test.dart:515-551` -
`home card and inbox show the same denied copy` sets
`FakeLocalNotificationService(permission: NotificationPermissionStatus.denied)`
(:518-520) and asserts the exact text 'Notifications are off.
Reminders will not arrive until they are turned on.' on the home
card (:530-536) and again on the inbox (:542-548). Present and
accurate.

## Item 5 - 4 new example tests enumerated by name: PRESENT

968738c enumerates them in three places (D4 test paragraph, D1 test
paragraph, Gates paragraph "enumerated: D4 …"). Names verified at
source this session:

- `home card and inbox show the same permanently denied copy` -
  `example/test/demo_app_test.dart:478`.
- `home card and inbox show the same denied copy` -
  `example/test/demo_app_test.dart:515`.
- `transsion steps declare destinations and no-target reasons` -
  `example/test/brand_reliability_checklist_page_test.dart:145`.
- `transsion walkthrough steps are tappable with expected targets` -
  `example/test/brand_reliability_checklist_page_test.dart:175`.

Report enumeration at `oem-notification-coverage-report-2026-12-10.md:1068`ff
(and D4/D1 test paragraphs). Present; names match the test files
exactly.

## Item 6 - D5 wiring pointer (file + line): PRESENT

968738c changed the vague wording to an exact pointer: "line 23 opens
the box (`final capabilityBox = await Hive.openBox<String>('device_capabilities');`)
and line 52 passes `capabilityBox: capabilityBox` to
`DefaultDeviceCapabilityService`". Verified at source this session:
`example/lib/main.dart:23` and `:52`. Present and accurate.

## Conclusion

All 6 items are present in commit `968738c` and remain present at
current source (branch HEAD `9f1edfa…`); none is missing or
misstated. The contents of `968738c` are therefore reviewed as of
this note - closing the "contents unreviewed" caveat recorded in the
device-verification corrections (`168b01a`) and the D4-DETECT brief.

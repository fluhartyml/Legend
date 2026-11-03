# Legend: checking the feedback checklist against the code, 2026-11-02

I checked this by reading the code only: nothing was built, run or edited. I read the repo at HEAD `888c1f7` (the #34–48 commit) plus the uncommitted BuildStamp/pbxproj bump, and checked each row of `FEEDBACK-CHECKLIST.md` (#1–#48) against `Legend/` and both `.ckdb` files.

**Counts:** PASS 21 · PASS-WITH-NOTE 22 · FAIL 2 · N/A 3

## FAILs (fix before the next build)

1. **#6, Your Stats "Logons" does not go up after Log off and back on.** `Session.logoff()` (`Logon/Session.swift:449-469`) never resets `loggedOnThisLaunch`. So after you sign in again in the same launch, `checkLogon()` returns early (`Session.swift:342`). `finishLogon()` never runs, and the logon count, Last Callers `lastLogon` and the "logged on" Sysop Log line all stay as they were. This only works after a fresh launch.
   **Fix:** add `loggedOnThisLaunch = false` in `logoff()`.
2. **#36, shake to undo / ⌘Z can restore a blank or empty draft instead of the last saved value.** The baseline `lastSaved` is captured once, in the modifier's `onAppear` (`House/Autosave.swift:24`). It is never refreshed when the value changes without being dirty (`Autosave.swift:27`). Several editors load their data after that capture:
   - Menu Editor puts `.autosave` before its loading `.onAppear` (`Menus/MenuEditor.swift:102-110`).
   - Settings loads its fields in `.task` (`Tabs/CallerSettings.swift:129-136`).
   - User Editor does the same as the Menu Editor (`Menus/UserEditor.swift:267-273`), and so does the Profile name (`Tabs/UserPage.swift:97-100`).

   So the first undo goes back to the empty starting draft. In the Menu Editor that is `MenuConfig()` plus `AccessTable.starter`. That empty draft then autosaves: it resets that menu's rows and groups, and `saveSystemInfo` overwrites every Security Levels rule. In the User Editor it saves level 0, no flags and no title. In Settings and the Profile name it blanks the fields without saving. The Logon Sequence editor is safe, because its `.onAppear` comes before `.autosave` (`LogonSequenceEditor.swift:98-99`).
   This depends on SwiftUI calling the inner `onAppear` first. That is the usual order but I couldn't run it to confirm. Settings is affected either way, because it loads in `.task`.
   **Fix:** in `Autosave.swift:27`, change the guard to `guard dirty else { lastSaved = value; return }`, so the baseline follows what was loaded or saved.

## Preconditions that apply to many rows

- **Schema:** every record type, field and queryable index the code writes or queries is in `CloudKit-Schema.ckdb` / `Linchpin-Schema.ckdb`, so no schema mismatch is a FAIL. The checklist header says `Complaint` still needs import + deploy. `SysopLogLine`, `Event`, `EventRSVP` and Caller `zipVerified` (#34–48) also have to be deployed to Production before TestFlight can save them.
- **Logon steps:** One-Liners, Last Callers and Welcome Message start **off** on an existing board (`LogonSequence.swift:101,116`). The tester has to turn them on first.
- **Other devices refresh only on a fresh launch or a pull-to-refresh on Home:** level, flags and takedowns load in `refreshAccess` (`Session.swift:408-440`). Other callers' pictures are cached once per launch (`CallerPictures.swift:22-24`).
- **"11 Pro" level:** a caller who has applied is now level 11 automatically (`Access.swift:228-233`). That opens Messages, Doors, Files, Teleconference and Post Events. Community notes need 16, moderation needs 55, Incognito needs 61 or flag I.

## Row by row

| # | Verdict | Evidence (file:line) | Note / precondition |
|---|---|---|---|
| 1 | PASS | `Tabs/ZipCodeScreen.swift:141-170` (waits for the permission answer, then `requestLocation`) · button `:52` (iOS only) | Reached from Profile → ZIP Code (`ProfileTab.swift:66`). |
| 2 | PASS | `ZipCodeScreen.swift:95-108` saves with `fromLocation: true`, shows "ZIP code saved.", dismisses after 1.2 s · `Session.swift:316-324` | Typed ZIPs still use Save (`:72-79`). |
| 3 | PASS-WITH-NOTE | `ZipCodeScreen.swift:41` `.textContentType(.postalCode)` | Needs his address on his own contact card (Me card). Risk: the field also uses `.numberPad` (`:39`), and the iPhone number pad may not show the QuickType AutoFill bar. If no suggestion appears, drop `.numberPad` here. |
| 4 | PASS-WITH-NOTE | `Tabs/UserPage.swift:37-40` header + buttons · `CallerPictures.swift:40-65, 139-165` · stored as `BoardImage` `avatar-/banner-<key>` (`Board.swift:1339-1352`) | Choose/Change appear as PhotosPicker rows (iPhone/Mac, not Apple TV). Remove is a "Remove…" menu. The 11 Pro caches pictures per launch, so if it had opened your page earlier in this launch, fresh-launch it first. |
| 5 | PASS-WITH-NOTE | `CallerPictures.swift:108-135` Media Library sheet · `:179` Photos upload also goes to My Media · `MenuSystem.swift:126` | The path is **Home → Files Menu → My Media** (level 11), not "Menus → Media". The Clip Art pick needs the Sysop to have added Clip Art. Media titles use `lineLimit(1)` (`House/Media.swift:135`), so long titles get cut off. |
| 6 | **FAIL** | `Tabs/YourStats.swift:27` reads `Session.logonCount` (`Session.swift:347-356`) | Log off and back on in the same launch does not count. See FAIL 1 above. It works after swiping Legend closed and reopening. |
| 7 | PASS-WITH-NOTE | `Tabs/CallerSettings.swift:39-124` · Expert mode `House/MenuFrame.swift:136,150` · Incognito rule `House/Access.swift:122` · push `Board.swift:375-395`, `Legend-iOS.entitlements` (aps-environment) · About `CallerSettings.swift:184-204` | The follower alert shows only when the phone is in the background (no foreground notification delegate). After giving the 11 Pro flag I, it must refresh or relaunch before the toggle appears. `publicEmail` and `incognito` are in the schema. |
| 8 | PASS-WITH-NOTE | `Menus/LastCallers.swift:25-169` · Presence `Board.swift:402-452` · heartbeat and background handling `Logon/LogonGate.swift:48-58` · Users Menu rows `MenuSystem.swift:133-134` | A call is stamped only when the logon sequence finishes. A brand-new caller's first call (after the application) is not stamped: `finishLogon` runs before `stage = .onBoard` (`Session.swift:309-312`) and `touchPresence` needs `.onBoard`. The FAIL 1 gap also applies. Incognito rule: `Session.swift:170-173`. |
| 9 | PASS | `LastCallers.swift:77-94, 140-142, 158-168` · `Board.swift:432-438` | 60-character limit at `:80`. |
| 10 | PASS | `Board.swift:412-415` (on now: last 5 min, recently: last hour) · `LastCallers.swift:95-112` | |
| 11 | N/A | `ProfileTab.swift:76-77` Logoff row shows `HC` | Answered (no code change). Would pass. |
| 12 | PASS-WITH-NOTE | `Tabs/CommsTab.swift:22-120` Teleconference (4 s poll) · `:123-209` directory · `Board.swift:345-365` · rule `Access.swift:117` (11) · Settings `CallerSettings.swift:60-79` | The 11 Pro must be level 11 or above (it now is). Within ~4 s, plus some CloudKit query-index lag. |
| 13 | PASS | `CommsTab.swift:164-196` FaceTime / Audio / Message, plus Email or Call (iOS) | Buttons don't show on your own row, so test from the 11 Pro as written. |
| 14 | PASS | `Tabs/FeedTab.swift:16,24-39` · `UserPage.swift:365-374` | Remembered with `@AppStorage`. |
| 15 | PASS-WITH-NOTE | `Tabs/CommunityNotes.swift:32-177` · `Board.swift:183-331` · `UserPage.swift:283-293` | Give the 11 Pro level 16 (Write Community Notes) to rate. Approve counts for officers (`Board.swift:240-245`). |
| 16 | PASS | `CommunityNotes.swift:99-102` writer shown in orange to moderators · fine print `:73-75` | |
| 17 | PASS | `Logon/UserAgreement.swift:79-111` (I Agree after scrolling to the end) · gate `LogonGate.swift:26` · About link `CallerSettings.swift:199` | |
| 18 | PASS | `UserPage.swift:294-300` Request a note · `FeedTab.swift:31-37` Notes Requested (writeNotes) · `CommunityNotes.swift:180-228` · `Board.swift:253-277` | |
| 19 | PASS | `House/AppFont.swift:17` · `CommunityNotes.swift:75` `.fixedSize(vertical)` | |
| 20 | PASS | `UserAgreement.swift:51-52` comes before "Your privacy" `:53` | |
| 21 | PASS | `UserAgreement.swift:49-50` · Shuttle `ShuttleLogon.swift:66,76` · Banned screen `ContactSysop.swift:114-142` | |
| 22 | PASS | `Tabs/ProfileTab.swift:18,83-92` (`.page(me)` vs `.personal`) | |
| 23 | PASS-WITH-NOTE | Groups `MenuSystem.swift:144-160` · reveal UI `:261-310` | The test step is out of date: since #24, groups **start open**. Tap Collapse all first, then check "only Sysop Mail + three headings". |
| 24 | PASS | Groups in `MenuSystem.swift:89-141` · Collapse/Expand all `:266-273` · stored per device `:296-310` | Users Menu also has a **Moderation** group (Complaints, Callers' Media) for moderators and the Sysop. |
| 25 | PASS | `Menus/MenuEditor.swift:63-74, 132-141, 196-221` | Saving is automatic now (no Save button). Undo caveat: see FAIL 2. |
| 26 | PASS | `MenuEditor.swift:68-83, 113-129` · `MenuSystem.swift:67-83, 216-226` · ⇧⌘V `:80-82` | |
| 27 | PASS-WITH-NOTE | `House/Media.swift:118-121` · `Menus/CallersMedia.swift:23-143` · `Board.swift:1114-1147, 1330-1336` | The 11 Pro hides the picture only after a fresh launch (takedowns load at logon and pictures are cached). Same for Restore. `Takedown` is in the schema. |
| 28 | PASS-WITH-NOTE | Editor picker `Menus/LogonSequenceEditor.swift:115-133` · runtime `Logon/LogonSequence.swift:254-274` · `Session.swift:359-366` | The picked survey runs only if the 11 Pro hasn't taken it and it's inside its open/expire dates. The announcement picker labels are cut to 40 characters (`LogonSequenceEditor.swift:123`). |
| 29 | PASS-WITH-NOTE | `LogonSequence.swift:257-262` · `Session.swift:369-391` | Needs both surveys set up, and the 11 Pro must finish each one to the end. |
| 30 | PASS | `Menus/SecurityLevels.swift:140-162` (label above the box, wraps) · `LogonSequenceEditor.swift:150` · `LogonSequence.swift:66` | |
| 31 | PASS-WITH-NOTE | `LogonSequence.swift:289-291, 311-393` · `House/Linchpin.swift:96-121` | The One-Liners step is off until turned on. The `OneLiner` linchpin schema is listed as deployed. The query has no sort and stops at 100 results (`Linchpin.swift:99`), so once there are over 100 lines a week the newest could be missed. |
| 32 | PASS-WITH-NOTE | Report `LogonSequence.swift:332-339, 368-378` · `CallersMedia.swift:148-200` · `MenuSystem.swift:139` (Moderate Content) · flags only for the Sysop `ProfileTab.swift:33`, `YourStats.swift:47` | **`Complaint` must be imported and deployed** (checklist header). The 11 Pro must relaunch after you set flag O and the `not O` rule. |
| 33 | N/A | — | A Sysop setup step. Rule `L` on a step works through `session.passes` (`LogonSequence.swift:252`). |
| 34 | PASS | `LogonSequence.swift:37,66,201` · `LogonSequenceEditor.swift:76` | |
| 35 | PASS-WITH-NOTE | `LogonSequenceEditor.swift:82-101` autosave + status · `Autosave.swift:14-74` | For the 11 Pro part, the **Welcome Message step must be on** (it's off by default). |
| 36 | **FAIL** | `House/Autosave.swift:24-27` · `MenuEditor.swift:102-110` · `CallerSettings.swift:129-136` · `UserEditor.swift:267-273` · `UserPage.swift:97-100` | See FAIL 2 above. Separately, Settings and the Profile name hide the status line once the save is done (`CallerSettings.swift:42`, `UserPage.swift:74`), so "All changes saved." never stays on screen there. |
| 37 | PASS-WITH-NOTE | `Menus/ReportsScreen.swift:16-107` · `Board.swift:1164-1187` · logon/block lines `Session.swift:50,355` | Since #38, the post line reads `%UN posted: "…"`, not "posted to their feed". **`SysopLogLine` must be deployed.** The query has no server sort and fetches only the first batch (`Board.swift:1178-1179`), so once the log is large, "newest first" can miss the newest lines. A sort descriptor on `posted` (it's SORTABLE) would fix that. |
| 38 | PASS-WITH-NOTE | Movements `MenuFrame.swift:15-17,79` · `Session.swift:259,311` · watch live `ReportsScreen.swift:61-70` · agreement version 2 `UserAgreement.swift:22,53-54` | Only screens built on MenuFrame log a movement (the Teleconference and the notes sheet don't). Same deploy need as #37. |
| 39 | PASS | `Menus/SysopMailScreen.swift:34-220` (boxes, unread dot, reader, Reply via mailto, swipes, Previous/Next) | Reply shows only when the letter has a reply address. The 2-line preview (`:120`) is a preview by design; the reader shows the whole letter. |
| 40 | PASS-WITH-NOTE | Header `UserEditor.swift:171-175` · avatars `:51`, `UserList.swift:57`, `LastCallers.swift:40,129`, `CommsTab.swift:156` · autosave `UserEditor.swift:194,267-273` | Autosave works, and the status line stays visible. Undo can blank the caller's access (FAIL 2). |
| 41 | PASS-WITH-NOTE | `Access.swift:214-234` · `Session.swift:435-437` · notice `MainMenu.swift:18-24` · status `ProfileTab.swift:38` · `zipVerified` `Board.swift:118-121` | **Caller `zipVerified` must be deployed**, or the ZIP save fails in Production. The 11 Pro shows 16 "Member" only after relaunching or pulling to refresh on Home once you've validated it. |
| 42 | PASS-WITH-NOTE | `LogonSequence.swift:207-222, 283-288` · Users Menu row `MenuSystem.swift:133` | The step is off until turned on. Only calls stamped by a finished logon count (see #8 and FAIL 1). |
| 43 | PASS-WITH-NOTE | `Menus/Events.swift:21-417` · row `MenuSystem.swift:136` · Post Events (11) `Access.swift:135` · `Board.swift:1221-1270` | **`Event` and `EventRSVP` must be deployed.** "Who's coming · 2" on your phone loads only when the event is reopened. Add to Calendar is iPhone only. |
| 44 | PASS | `Menus/SuggestionBox.swift:23-24` | |
| 45 | N/A | — | Planned for Nov 3. |
| 46 | PASS-WITH-NOTE | `Survey/SurveyModel.swift:116-126` · read-time filter `Board.swift:143` | The Sysop still has to clear the "not too" answer (TOO is a valid flag). |
| 47 | PASS | `ProfileTab.swift:62-75` (Your Stats, Settings, About are real links) | |
| 48 | PASS-WITH-NOTE | `FeedTab.swift:22,51-117` · `ProfileTab.swift:25,92` | The post may not show straight away because of CloudKit index lag. A pull-to-refresh on the Feed tab reloads only follows (`FeedTab.swift:44`), so leave and come back if it's missing. |

# Rep Crew → Legend ecosystem — migration checklist

> Started 2026-11-02 at his word: "keep them in a separate check list so when we bring smittys app into the legend app
> echosystem we can verify we dont have to add them again after moving over."
> Built from Rep Crew's git log (`~/Developer.complex/Rep Crew`, 220 commits, 2026-10-22 → 2026-11-02, build 220).
> **In Legend?** ✅ Legend has its own version · ➖ not in Legend · ⚠️ verify. After the move, test each row in the moved app → `✅ verified`.
> Add a row whenever Rep Crew gets a new feature, until the move is done.
> **His word, 2026-11-02:** "most of the changes we are doing to the legend app should eliminate the smitty app issues before
> we bring smitty on board." So a Rep Crew issue that Legend's design already prevents is marked **🛡 covered by Legend**
> and isn't fixed in Rep Crew separately.

## 1. Challenges (the core)
| # | Feature | First commit | In Legend? | After move |
|---|---|---|---|---|
| 1 | Solo daily challenges: create, log reps, what's left | 7d3ca92 | ✅ in Legend (ChallengeModels.swift, ChallengesScreen.swift; amber 211) | [ ] |
| 2 | Rep buttons +5, +10, Other, +daily goal; undo on the to-go line | b9e6411 | ✅ in Legend (ChallengesScreen.swift: +5/+10/Other/+goal, Undo on the to-go line; amber 212) | [ ] |
| 3 | Delete in ··· menu; Send to Crew shares today's results | b0b7645 | ✅ in Legend (ChallengesScreen.swift, amber 213): Legend's way — Delete is its own button (no ··· menu), Send to Crew is Share Today's Results | [ ] |
| 4 | Public/private challenges; everyone sees every board | 0bf1bc5, b1ae23c | ✅ in Legend (SharedChallenges.swift, SharedBoard.swift; amber 214) | [ ] |
| 5 | Ask to Join → leader Approve/Decline, notifications both ways | 798dbd3 | ✅ in Legend (AskToJoin.swift: Approve/Decline, notifications both ways; amber 215) | [ ] |
| 6 | Share Challenge with progress + join link | bb2e19f, ccb713c | ✅ already covered (7.2): Rep Crew retired the repcrew:// link in 88735cc ("the words aren't blue"); its text is TestFlight link + Ask to Join, which Legend's Share Challenge already sends | [ ] |
| 7 | Challenges live in iCloud; lost ones rebuild from the crew's copy | 942e74e | ✅ in Legend (ChallengeRestore.swift; amber 217) | [ ] |
| 8 | Past challenges + Start Again | 58ad607 | ✅ in Legend (ChallengesScreen.swift: Past/Finished + Start Again; amber 218) | [ ] |
| 9 | Start Routine; dates + last activity on rows | 37490da | ✅ in Legend (Routine.swift; activity line on rows, ChallengeModels.swift; amber 219) | [ ] |
| 10 | Exercise units: reps, steps, minutes, miles, laps | 8c90177 | ✅ in Legend (ExerciseUnit.swift; amber 220) | [ ] |
| 11 | Edit Exercises on a running challenge (members follow) | e5dcea4 | ✅ brought over (#11, his "yes build both in legend" 11-27): leader-only Edit Exercises; Save writes the shared record, members follow on refresh (SharedChallenges.followLeaders) | [ ] |
| 12 | Library of every public challenge; coach can remove | e71c3bd | ✅ in Legend (ChallengeLibrary.swift, Remove from Library for coaches; amber 222) | [ ] |
| 13 | Challenges page: Active / Available / Finished | c39d8ca, 9ce17c9 | ✅ in Legend (ChallengesScreen.swift: Active / Available / Finished; amber 223) | [ ] |
| 14 | My Week: 7 swipe sheets; Every day / weekdays per challenge | bcd684a, b985648 | ✅ in Legend (MyWeek.swift, under Challenges; amber 224) | [ ] |
| 15 | Archive (was Close): leader, coach, or leader's level+; Archive for Everyone | 5f90a38, b409eb8 | ✅ in Legend (ArchiveChallenge.swift, Archive for Everyone; amber 225) | [ ] |
| 16 | "I didn't eat…" calorie race (skips unit, foods, daily total) | 423a539, b8d93d7, 3079566 | ✅ in Legend (FoodLog.swift, skips/calories units; amber 226) | [ ] |
| 17 | Water challenge: ounces, +8/+16, From Health | 631f1cd | ✅ in Legend (ExerciseUnit.swift ounces +8/+16, WaterFromHealth.swift; amber 227) | [ ] |
| 18 | Reps to go on leaderboard rows; reminders you set | df5bcd6 | ✅ in Legend (SharedBoard.swift "to go", RepReminders.swift; amber 228) | [ ] |

## 2. Leaderboards, rewards, widget
| # | Feature | First commit | In Legend? | After move |
|---|---|---|---|---|
| 19 | Leaderboard by today's reps, no place labels; Leaderboards screen | ece4d69, 8ecf12f | ✅ in Legend (ChallengeBoards.swift, Leaderboard → Challenge Boards; amber 229) | [ ] |
| 20 | Crew Boards: who started, when, when closed | 83a1c22 | ✅ in Legend (ArchiveChallenge.swift: Started by · started · closed; amber 230) | [ ] |
| 21 | Finished-challenge seals bronze/silver/gold + ×count | f3767b8, e08e8a5 | ✅ in Legend (ChallengeSeal.swift; amber 231) | [ ] |
| 22 | Points, awards, weekly leagues (`Rewards.swift`; 100 pts = Rep Level) | 705b0bc | ✅ in Legend (Rewards.swift, Leaderboard → High Scores; amber 232) | [ ] |
| 23 | Home Screen leaderboard widget; + buttons log reps | 76380a6, 1cf83bb | ✅ in Legend (Legend Widget/CrewBoardWidget.swift LogRepsIntent, WidgetSync.swift; A-233) | [ ] |
| 24 | Levels Beginner / Intermediate / Advanced | e706105 | ✅ in Legend (Rewards.swift FitnessLevel, Settings → Your Level; amber 234) | [ ] |

## 3. Health, Watch, body stats
| # | Feature | First commit | In Legend? | After move |
|---|---|---|---|---|
| 25 | Start Set timer saves workouts to Health (right workout type, skips if Watch recorded) | 2a27eb1, 6365d15 | ✅ in Legend (HealthSets.swift: workout type per exercise, skips sets another app recorded) | [ ] |
| 26 | Watch app: Start Set live workout, reps to iPhone; icon | 2aceda3, f89f02e | ✅ in Legend (Legend Watch/WatchSet.swift live workout, WatchBridge.swift; A-236) | [ ] |
| 27 | Reps/laps start at 0 after Finish Set (Watch + iPhone) | 4bb1184, 8c89991 | ✅ in Legend (Routine.swift, Legend Watch/WatchSet.swift; amber 237) | [ ] |
| 28 | Health matching: Off / Checks off / Minutes / Calories | b1f6cae | ✅ in Legend (HealthMatch.swift: Off / Checks off the day / Minutes / Calories; amber 238) | [ ] |
| 29 | Heart rate per set; Health shared with crew only by opt-in | 3584b7c | ✅ in Legend (DaySets.swift heart rate per set; HealthMatch.swift share-with-crew switch, off by default; amber 239) | [ ] |
| 30 | Body stats (weight, height, body fat, resting HR), private | 285c872 | ✅ in Legend (BodyStats.swift; amber 240) | [ ] |
| 31 | Log Weight to Health; one tap from Home; latest weight shown | e16e9d5, 54a1236, ce010c2 | ✅ in Legend (LogWeight.swift, Home row in MainMenu.swift; amber 174/241) | [ ] |
| 32 | Weight trend chart D/W/M/Y/All vs start, pink/blue | f998d32, d570425, 255765e, 402d8e1 | ✅ in Legend (BodyStats.swift: D/W/M/Y/All, pink above / blue below; amber 242) | [ ] |
| 33 | Daily stats seal: today's sets, time per day, activity chart | 6d15eab | ✅ in Legend (DailyStats.swift; amber 243) | [ ] |

## 4. People: sign-up, profiles, directory
| # | Feature | First commit | In Legend? | After move |
|---|---|---|---|---|
| 34 | Sign in with Apple before joining | fa98f0c | ✅ | [ ] |
| 35 | User Agreement / EULA (v4), agree before use | 1246c17 … 4f1c8fb | ✅ (Legend v1, Nov 2) | [ ] |
| 36 | New member application → coach notification, welcome letter | 6223593, dcbd940 | ✅ (Legend's New User Application) | [ ] |
| 37 | Application from Home: Not Now, opens filled in | 49ba180, 27de408 | ✅ in Legend (NewUserApplication.swift: opens filled in, Not Now; amber 247) | [ ] |
| 38 | Approve applicants (head coach, or coaches when allowed); Already verified | 12fae00, e668814 | ✅ (Legend Validation) | [ ] |
| 39 | Start Over at Next Launch (head coach long-press) | 97a8ad6 | ✅ in Legend (StartOver.swift, Sysop long-press; amber 249) | [ ] |
| 40 | Real user numbers, two digits (01, 02…) | 6af6dfc, d664ca0 | ✅ in Legend (UserNumbers.swift, %02d; amber 250) | [ ] |
| 41 | Profiles: photo, phone, email, FaceTime; Coaches-only sealed fields | 0154be9, 689c875 | ✅ brought over (7.2): phone "Coaches only" sealed to every coach + head coach; hidden email sealed to them too; re-seals when coaches change (LegendProfile.swift) | [ ] |
| 42 | Profile banner + timeline (posts, YouTube, finished challenges) | b152235 | ✅ (Legend banner + personal feed) | [ ] |
| 43 | Full-size photo view that screenshots black out | ec6b9db | ✅ in Legend (PictureViewer.swift, screenshots black; amber 253) | [ ] |
| 44 | Banner above photo in profile editor (build 219) | 50fbca2 | ✅ | [ ] |
| 45 | Crew Directory: cards, preferred contact button, Head Coach on top; lists everyone (build 220) | 8acf247 … 98ddd47 | ✅ brought over (#45, his "yes build both in legend" 11-27): one card per person, Head Coach on top, preferred-way button (PreferredContact.swift; choice in Settings → Phone). New LegendProfile field `preferred` needs his Deploy | [ ] |
| 46 | Verified seal (olive checkmark) at level 11+ | 9fd54ad | ✅ in Legend (VerifiedSeal.swift, olive checkmark; amber 256) | [ ] |
| 47 | Contacts: one-contact save and invite | 0154be9 | ✅ in Legend (ContactCards.swift: Save to Contacts, Invite One Person; amber 257) | [ ] |
| 48 | Head coach sets/overrides anyone's photo | e16e9d5 | ✅ in Legend (CallerPictures.swift SysopPictureButtons; amber 258) | [ ] |
| 49 | Crew Media: built-in pictures (incl. Male 2), event posters | 9ab9c09, d04cb6a | ✅ brought over 11-28 (Legend 270): Crew Media's 13 built-in pictures, Male 2 included, in every Media Library screen (CrewMedia.swift); event posters (Events.swift) | [ ] |

## 5. Access, coaches, moderation
| # | Feature | First commit | In Legend? | After move |
|---|---|---|---|---|
| 50 | Access levels 0–255, ranges, A–Z flags, titles | 0fd9121 | ✅ (Legend ACS, brought from Rep Crew) | [ ] |
| 51 | Command keys: flags required / blocked per command | 1e78a7c | ✅ (Legend AccessRule) | [ ] |
| 52 | Levels earned automatically (6, 11, 16, 55) | 1ce3a64 | ✅ brought over (7.2): 16 joined someone's challenge, 55 started one; Smitty's Rep Crew records count read-only (EarnedSteps.swift) | [ ] |
| 53 | Levels snap to ranges; long-press → Set Access Level | a684369, 8126717 | ✅ in Legend (SetAccessLevel.swift: snap to ranges, long-press Set Access Level; amber 263) | [ ] |
| 54 | Coaches granted/revoked by him; trust CloudKit creator | 2fe4ff4 | ✅ (Legend Co-Sysops) | [ ] |
| 55 | Coach Mode (god mode) at top of Settings | 3d64cd7, ee598d4 | ✅ (Legend Sysop Menu) | [ ] |
| 56 | Coach User List: private contact, application, access | 76c1b54, cef7fab | ✅ (Legend User Editor) | [ ] |
| 57 | Leader kick/ban; Disqualified on board | 61b8870, 4aee9ff | ✅ in Legend (ChallengeBans.swift, "Disqualified" in SharedBoard.swift; amber 267) | [ ] |
| 58 | Report a photo, Block a person | 61b8870 | ✅ (Legend report + block) | [ ] |
| 59 | Photo filter (Apple on-device check) | 2790b23 | ✅ in Legend (ContentFilter.swift, SensitiveContentAnalysis; A-269) | [ ] |
| 60 | Eight Home screens per range; 0–10 read only; View Home As | ef67416 | ✅ in Legend (ViewHomeAs.swift, amber 270); per-range Homes and 0–10 read only are Legend's own Security Levels | [ ] |

## 6. Messages, inbox, notifications
| # | Feature | First commit | In Legend? | After move |
|---|---|---|---|---|
| 61 | Crew messages, announcements, Reply / Reply All from notification | 88e220b, 63134f1 | ✅ in Legend (CrewMessages.swift: Message the Crew, Reply / Reply All from the notification; amber 271) | [ ] |
| 62 | Coach announcements; Announce to All Crews; Allow replies switch | 452ed90, d8b4b28 | ✅ brought over (7.2): Coach Mode → Announce to All Crews (one way, every challenge + Inbox, "Coach announcements" switch); Allow Replies was already in (amber 272) | [ ] |
| 63 | Must-read announcements, can expire | d0797d9, e413800 | ✅ in Legend (MustRead.swift, Legend's way: a Logon Sequence announcement with Must Read on, can expire; amber 273) | [ ] |
| 64 | Inbox: replies, announcements, invites, requests, applications; unread badge + dots | b06157c, 41fe5b8, 0956c57 | ✅ in Legend (Inbox.swift: replies, announcements, join requests/answers, applications, unread dots + count; amber 274) | [ ] |
| 65 | Direct messages to a member's Inbox | 130d486 | ✅ in Legend (Messages.swift + Inbox.swift: Legend's sealed Messages are the direct messages; amber 275) | [ ] |
| 66 | Message the Head Coach (message to sysop) | c5acd18 | ✅ (Legend Contact Sysop / Sysop Mail) | [ ] |
| 67 | Settings → Notifications: per-challenge, general, coach switches | 63134f1 | ✅ in Legend (NotificationChoices.swift: per challenge, general, Coach announcements; amber 277) | [ ] |
| 68 | Crew notifications subscribe once per crew; background sync pushes | a5537a2 | ✅ in Legend (CrewMessages.swift subscriptions at launch; remote-notification background mode in Legend-iOS-Info.plist; amber 278) | [ ] |
| 69 | Finished-today crew alert; invite check-off notification | 2a27eb1, 7abf0ab | ✅ finished-today alert (SharedChallenges.swift, CrewMessages.swift; amber 279) · ➖ invite check-off notification: Legend's invites go by Messages, so there's no list to notify from | [ ] |

## 7. Groups, community, events
| # | Feature | First commit | In Legend? | After move |
|---|---|---|---|---|
| 70 | Crew Name set by head coach | b7d9790 | ✅ (Legend System Info board name) | [ ] |
| 71 | Groups: home pages, swipe between, invites/requests, Find a Group | e97e449, ec6b9db | ✅ in Legend (Conferences.swift, ConferenceHome.swift: home pages, swipe, invites, Ask to Join, Find a Group; amber 281) | [ ] |
| 72 | The Smitty Bunch = parent, never a group (build 220) | 98ddd47 | ✅ in Legend (Conferences.swift / ConferenceHome.swift: no board card in the swipe row; amber 282) | [ ] |
| 73 | Lobby: shared feed filtered by fitness level | 662decc | ✅ in Legend (LevelFeed.swift, Your Level feed; amber 283) | [ ] |
| 74 | Events board; My Events / Edit Event | 8da6c9a, 9e42d48 | ✅ (Legend Events, Nov 2); posters brought over 11-28 (Legend 270) | [ ] |
| 75 | Get-Togethers: Apple Maps place, Going / Not Going | d264d91 | ✅ (Legend Events, Nov 2) | [ ] |
| 76 | Legend Affiliates: Rep Crew in the linchpin | 7687ef2 | 🙈 hidden for Rep Crew by design: Legend Affiliates live on the Network screen (NetworkScreen.swift), which Client.swift hides | [ ] |

## 8. App shell
| # | Feature | First commit | In Legend? | After move |
|---|---|---|---|---|
| 77 | Five bottom tabs (from Legend) | a6a9afc | ✅ | [ ] |
| 78 | Home layout: My Memberships, Head Coach, Coach, Crew Leader; Log Weight row | 9e42d48, f83e6d2, 98ddd47 | ✅ Legend 163 (amber 288): Crew Leader section, My Memberships heading; Head Coach/Coach links stay in the Sysop Menu | [ ] |
| 79 | Leaving the app: ask once, remember; Links Outside Rep Crew | 0a5fe32 | ✅ Legend 164 (amber 289): Links Outside Legend | [ ] |
| 80 | About: build number, Need help? link + email | 7d3ca92, 9e4fea5 | ✅ Legend 165 (amber 290): Email Support; support page waits for his yes | [ ] |
| 81 | Apple TV board (read-only): announcements, week, boards | c2a1b18, 03a6e7e | ✅ brought over (7.2): Apple TV → Board tab, Rep Crew's three stages (center press to go on, left/right between boards, Menu back) — `TVBoard.swift`; no TVCloud/TVShare needed (your challenges already sync to Apple TV) | [ ] |
| 82 | Accent olive green 61%; app icon light/dark; official words (Crew, Crewmate, My Memberships) | 702ebe1, 987ab26, 0ea19eb | ✅ amber 292: Legend keeps its own accent and icon (tie breaker); words below | [ ] |

### Official words (row 82, amber 292)
His Rep Crew words, 2026-10-26 ~18:1x (Rep Crew 0ea19eb), after Claude mixed up the group and the person:
- **Crew** = the group of people. Never one person.
- **Crew Member** = one person in a crew. **Crew Leader** = a member who leads a challenge. **Coach / Head Coach** = above the crew leaders.
- **My Crew** = a group you own (a leader's or coach's crew).
- **My Memberships** = what you belong to, plural ("crew member should say 'My Memberships' because it is plural you have more than one challenge").

In Legend ("legend bbs is the tie breaker", his word 2026-11-08), the board's own words come first: Users, Sysop, Co-Sysop, Conferences (= Rep Crew's Groups, his word 2026-11-08), the board itself (= The Smitty Bunch, never a group, amber 282). The crew words are used only on challenges, and only as above: checked 2026-11-09, every "crew" in Legend's text means the group (Crew Leader, Message Crew, Crew Messages, "Your message to the crew"). Home's menu rows carry **My Memberships** (Legend 163).

**Look:** Legend keeps its own accent (the system blue, with ButtonBlue's Increase Contrast blues) and its own app icon. Rep Crew keeps its olive green at 61% and his light/dark icon when everything goes back to it.

## 9. Decided but not built in Rep Crew yet (Nov 2)
| # | Rule | Source | After move |
|---|---|---|---|
| 83 | Verification ladder: **11** Sign in with Apple · **12** + verified email (inbox confirm) · **13** + verified location ZIP; coach Verified separate, can override | Nov 2 1800 thread L517–588 | ✅ already covered (7.2): Earned.level — ZIP from location → 13 (Access.swift `if zipVerified { return located }`); head coach's Validation is separate (VerifiedSeal) | [ ] |
| 84 | Bonus points: 10 location, 10 email, 50 all, 100 mailing list (is 50 on top or total? open) | L602–622 | ✅ in Legend (Rewards.swift: 10 location, 10 email, +50 for both). 100 for the mailing list waits: neither app has a mailing list | [ ] |
| 85 | New iCloud account on the phone → start fresh (run Start Over) | L281, L360 | 🛡 covered by Legend: profile is read from iCloud by account key (`Session.enterBoard`), Sign in with Apple at every fresh launch. Verify after move. [ ] |
| 86 | "Email given" must live in iCloud, not only on the phone | L491–499 | 🛡 covered by Legend: email kept in the private Account record in iCloud (`Board.saveAccount`). Verify after move. [ ] |

## 10. Builds 221–231 (added 2026-11-08)

> **Blueprint 7.1 re-diff, 2026-11-27 15:5x (read-only):** Rep Crew's newest commit is still `b8c927d` (build 231, 2026-11-08), row 95. No Rep Crew change since has no row. Nothing added.
| # | Feature | First commit | In Legend? | After move |
|---|---|---|---|---|
| 87 | Setup screen explains Notifications and Health before Apple asks, check mark once on (221) | 3df6ee9 | ✅ in Legend (PermissionSetup.swift "Before you start", check mark once on; amber 207) | [ ] |
| 88 | Shakedown robot + text scales live with text size, San Francisco kept (222–224) | a1047d5, 9073ac6, 54bed18 | ✅ in Legend (AppFont.swift San Francisco relativeTo:, scales live; LegendUITests runs Apple's audit incl. Dynamic Type) | [ ] |
| 89 | Deeper green on text buttons so they pass contrast (225) | bc9f8f2 | ✅ Legend's own version (ButtonBlue.swift: deeper blues on worded buttons; amber 203) | [ ] |
| 90 | Home greets you by your application name (226) | 0f5ecd0 | ✅ Legend's own version (MainMenu.swift "Hello, <handle>"; amber 002 — by handle, not application name) | [ ] |
| 91 | Settings: Access Notifications and Access Health on/off (227) | 1e63f97 | ✅ in Legend (CallerSettings.swift + PermissionSetup.swift: Access Notifications, Access Health; amber 298) | [ ] |
| 92 | "Body Metrics" instead of "Body Stats" (228) | d9b1a5d | ✅ in Legend (BodyStats.swift "Body Metrics"; amber 299) | [ ] |
| 93 | Inbox: a direct message opens in full (229) | 2041330 | ✅ in Legend (Inbox.swift, a letter opens in full; amber 300) | [ ] |
| 94 | Find a Group: + New Group for level 11 and up (230) | f3010e4 | ✅ Legend's own version (Conferences.swift Start a Group + MemberGroups.swift): open to a verified email (coaches approve), not level 11 | [ ] |
| 95 | New Group: swipe down keeps work, Cancel asks; live card preview with samples (231) | b8c927d | ✅ brought over (7.2): Group Setup already had it (amber 302, autosaves); Start a Group now hides Back once you type, Cancel asks, live sample card (MemberGroups.swift) | [ ] |


## 11. Rep Crew TestFlight feedback fixed in Legend (added 2026-11-18)
> His word 11-18: "legend gets the fix so it comes back to rep crew accountability fixed" · "make sure the feedback doesnt come back later".
> Each row is a Rep Crew complaint fixed only in Legend. After the move, test it in the moved app; if it shows again → `❌ again` and fix before shipping.

| # | Feedback (his words) | Fixed in Legend | Test after the move | After move |
|---|---|---|---|---|
| 96 | "If wastes screen real estate" — Rep Crew Home as one narrow column (Lobby · Challenges · My Week · Library, then Head Coach rows) on the iPhone Duo. Rep Crew ASC feedback, Nov 18 2026 7:22 AM. Verified from source: Rep Crew `ContentView.swift` ("N active") + `HomeTiers.swift`; Legend has no such screen. | Legend 219 `e761839`: at 700 pt wide or more, Home = menu in a side column, feeds (then the picked page) beside it (`HomeRoot`, RootTabs.swift). | Open Duo, iPad and a wide Mac window: Home shows two columns, no wasted band; tap a row → its page opens on the right. Duo closed / iPhone: one column as before. ⚠️ Not yet known whether the open Duo is 700 pt wide in portrait — check on his Duo. | [ ] |
| 97 | "Is it a leader board or clrew directory" — Rep Crew's Leaderboards tab opens with Crew Directory and Leagues and Rep Levels rows, then "Your challenges" / "Other challenges", so it reads as neither. Rep Crew ASC feedback, Nov 18 2026 7:27 AM, iPhone Duo. | 🛡 covered by Legend: Legend's Leaderboard tab is scores only (High Scores first, then Crew Boards, then how points are earned — `LeaderboardTab.swift`); the people list is Users Menu → User List, not on the Leaderboard (row 45). | After the move: the Leaderboard tab shows scores first and no Crew Directory row; the crew directory (row 45) lives with the people, not on the Leaderboard. | [ ] |
| 98 | "What is a loby exactly and what does our loby do" — Rep Crew's Lobby screen (Your level / Showing / Share to the Lobby, "Nothing shared at Beginner yet") didn't say what it is. Rep Crew ASC feedback, Nov 18 2026 7:29 AM, iPhone Duo. | 🛡 covered by Legend: the Lobby is no longer its own screen — it's the **Your Level** feed on Home, beside Public and Following (`LevelFeed.swift`, row 73), so it reads as a feed. | After the move: no "Lobby" screen; Home → Feeds → Your Level shows posts from your fitness level. | [ ] |
| 99 | "Why isnt prefers FaceTime clickable" — Rep Crew profile ("You", "Prefers FaceTime Video" under the name) shows the preference as a gray label; the contact buttons sit further down (`Profile.swift` ~616). Rep Crew ASC feedback, Nov 18 2026 7:32 AM, iPhone Duo. | ✅ Fixed in Legend (#45, 11-27): the preferred way is a button on the user page and the Crew List card (PreferredContact.swift). | After the move: on someone's profile, tap "Prefers …" → starts that contact (FaceTime Video, call, text…); on your own → opens your Preferred contact setting. | [ ] |
| 100 | PhotoBoard: a challenge's photo strip — camera or library, thumbnails, full size, save; leader removes and bans (blueprint 7.2 / Q7) | Rep Crew `PhotoBoard.swift` | ✅ brought over (7.2): `PhotoBoard.swift`, on each challenge you're in (iPhone, iPad, Mac). Legend-only `LegendCrewPhoto` / `LegendPhotoRemoval` — ⚠️ need Dev import + his Deploy before TestFlight can use them | After the move: Challenges → a challenge → Photos → Take Photo / Choose Photo; tap one → Save or Share, Remove, Report, Block, (leader) Remove and Ban. | [ ] |

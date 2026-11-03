# Legend security and bug audit, 2026-11-02

Read-only code review. Nothing was built, run, or changed, and no live CloudKit data was touched. Line numbers refer to the working tree as of tonight.

## Summary (5 lines)

1. Everything in the public database can be read by anyone with an iCloud account and the CloudKit console or Web Services. That includes Sysop Mail, Reports, Complaints, the whole Sysop Log (every page each caller opens and every word they post), "private" feed posts, who wrote each "anonymous" community note, block lists, survey answers, and incognito callers' online times.
2. Many authority records have names anyone can guess (`ban-<caller>-<officer>`, `notedecision-<note>-<mod>`, `takedown-<target>-<mod>`, `validation-<key>`, `access-<key>`, `hide-<me>-<them>`, `board-<sysop>`). An attacker can create these first. After that the real Sysop or moderator cannot save them, so the attacker can't be banned, can't have their note removed or their picture taken down, and can't be blocked.
3. Bans are checked only by the banned person's own app. Posts and chat lines have no takedown at all, so moderators can't remove them.
4. A caller writes their own flags, ZIP code and "ZIP verified" switch, so any rule built on survey flags or ZIP (incognito "I", see-incognito "W", the one-liner flag plan) can be passed or dodged by the caller.
5. The CloudKit-native fix for most of this is **Security Roles** in the CloudKit console: take CREATE/READ away from `_icloud`/`_world` on the officer and inbox types and give them to `Sysop`/`Moderator` roles. Use encryption or private-database zones where a role doesn't fit.

Threat model used: the attacker has an iCloud account and their own client (or the console's "Act As iCloud Account"). They can read every public record, create any record type with any fields under any record name that's still free, and change or delete only records they created.

---

## Critical

### C1. The Sysop's inbox, Reports, Complaints and the Sysop Log are world-readable. CONFIRMED
- **Where:** `House/Board.swift:706-728` (SysopMail), `:1053-1076` (Report), `:1286-1307` (Complaint), `:1164-1187` (SysopLogLine). What gets logged: `House/MenuFrame.swift:79` and `Logon/Session.swift:259,311` (every page opened), `Tabs/FeedTab.swift:109`, `Tabs/UserPage.swift:398`, `Tabs/CommsTab.swift:111`, `Tabs/CommunityNotes.swift:157`, `Logon/LogonSequence.swift:374,385`, `Menus/UserList.swift:148`.
- **Attack:** Open the CloudKit console for `iCloud.com.sandbox.playground`, Production, Public DB, and query `SysopMail` where `kind IN [sysopmail, suggestion]`. Then query `Report` where `kind == report`, `Complaint` where `kind == complaint`, and `SysopLogLine` where `kind == log`. These are the same queries the Sysop's screens run, and nothing stops anyone else from running them.
- **Impact:**
  - Private letters to the Sysop are readable, including ban appeals and the sender's reply-to email.
  - Every report and complaint is readable, along with who made it. The record's creator is visible, Complaint stores `by`, and the Sysop Log writes "%UN reported X" in plain text. A reported harasser can find out who reported them.
  - The Sysop Log is a live, public surveillance feed of every caller: each page they open with a timestamp, the text of their posts (private-feed posts too), chat lines, note text, and one-liners. The app and the User Agreement say these "go to the Sysop alone". That isn't true at the data level.
- **Fix:**
  1. Best, CloudKit-native: in CloudKit Console → Schema → Security Roles, create a `Sysop` role (and `Moderator` if needed) and assign the Sysop's user record to it. On `SysopMail`, `Report`, `Complaint` and `SysopLogLine`, keep `CREATE _icloud` and remove `READ _world`. Grant READ to the `Sysop` role (and `Moderator` for Complaint), plus `_creator` if senders should see their own. Deploy to Production. Test with a second account that the query now fails.
  2. If roles don't fit (for example, Sysops on other boards later), encrypt instead. The Sysop publishes a Curve25519 public key on the System record. Each client seals the text with CryptoKit (`HPKE` or KeyAgreement plus `ChaChaPoly`) before saving. Only the Sysop's device holds the private key, in the Keychain.
  3. Either way, stop putting page movements and post text into a shared table. If the Sysop Log keeps them, it needs fix 1 or fix 2 first.

### C2. Predictable record names let an attacker make themselves un-bannable and un-moderatable. CONFIRMED
CloudKit lets only a record's creator change it. If an attacker creates a record first under the exact name the Sysop or a moderator will later use, the officer's save fails with a permission error. Every one of these names can be worked out ahead of time, because officer keys are public: the System record's creator, the `coSysops` list, and every `author` field.

| Record name the officer needs | Code | What the attacker pre-creates | Result |
|---|---|---|---|
| `ban-<attacker>-<officer>` | `Board.swift:647-678` | one per officer, any type/fields | `ban()` can never succeed against the attacker. The creator check also ignores the attacker's own copy, so they are simply never banned. |
| `notedecision-<note>-<mod>` | `Board.swift:320-331` | The attacker picks their note's id (`note-<UUID>`) before saving it, then pre-creates a decision name for each officer or moderator | Moderators can't Remove that note |
| `takedown-<target>-<mod>` | `Board.swift:1134-1141` | Same idea for their own `avatar-<key>`, `banner-<key>`, `media-<UUID>`, `event-<UUID>`, `oneliner-<UUID>` | Their objectionable picture, event or one-liner can't be taken down |
| `validation-<key>` / `access-<key>` | `Board.swift:523-527, 636-643` | For a victim (or for themselves) | The Sysop can never validate the victim, or set their level, flags, title or **pardon** |
| `hide-<victim>-<attacker>` | `Board.swift:943-948` | Names the victim as blocker | When the victim blocks the attacker, `saveHide` fails (`Session.swift:55`), so the attacker keeps seeing the victim's feed |
| `rsvp-<event>-<victim>`, `follow-<victim>-<x>`, `rating-<note>-<victim>` | `Board.swift:1263, 890, 307` | | The victim can't RSVP, follow or rate (nuisance) |

- **Impact:** Moderation and blocking can be defeated by anyone willing to open the CloudKit console. This also puts App Review Guideline 1.2 at risk (user-generated content apps must be able to remove objectionable content and block abusive users).
- **Fix:**
  - Security Roles again. Give `Ban`, `Validation`, `Access`, `Takedown`, `NoteDecision`, `Survey` and the Sysop's `BoardImage` slots `CREATE` only for the `Sysop` / `Moderator` roles, not `_icloud`. Then a normal account can't create those types at all, under any name. Move avatars and banners to their own type, for example `CallerPicture`, so `BoardImage` can be locked down.
  - For records a caller owns (Hide, Follow, RSVP, Rating, Presence, pictures), stop fetching by a guessable name. Save under a random name, find the record by query (`blocker == me`), and keep the existing creator check.
  - Also show the permission error to the user instead of swallowing it, so an officer at least sees "couldn't save".

### C3. Who becomes Sysop: the first account to create `system` wins. CONFIRMED in code, live state not checked
- **Where:** `Board.swift:500-510`, called from every new application at `Session.swift:305`.
- **Attack:** If the Production public database has no `system` record, the first person to create one owns the board for good. That could be anyone applying through TestFlight or anyone using the console. The same thing happens if the record is ever deleted or the environment is reset. Nothing ties Sysop status to your Apple ID.
- **Impact:** Complete takeover. The System creator decides the Co-Sysops, the access table, validations and bans, and only they can change it.
- **Fix:** Check now in the console (Production → Public → `System` / `system`) that the creator is your user record. Then set `System` to CREATE only for the `Sysop` role, so a deleted or reset record can't be re-claimed by a stranger. Pin the expected Sysop key in the app as a sanity check.

---

## High

### H1. Bans are enforced only by the banned person's own app, and posts and chat can't be taken down. CONFIRMED
- **Where:** The ban check is `Session.swift:251-257`. That is the only place bans are read for the caller themselves. `Board.posts(...)` (`:832-873`) and `chatLines` (`:345-355`) never consult `takenDown`. Only media, events and one-liners do (`:775`, `:1227`, `LogonSequence.swift:326`).
- **Attack:** A banned user with any custom client, or the console, keeps posting, chatting, writing notes and one-liners. Every other caller's app still shows it, because nobody else's app filters content by bans. Even for an honest app user, a bad post or chat line can't be removed by anyone except its author.
- **Fix:**
  - Have every client hide content by banned authors. Load the ban list once at logon, next to `loadTakedowns`.
  - Apply `takenDown` to Posts, ChatLines and Notes.
  - Real enforcement needs Security Roles (a `Banned` role can't be expressed, but an allow-list `Member` role with CREATE on Post and ChatLine can), or a small server.

### H2. "Private feed" and "anonymous community notes" are private only on screen. CONFIRMED
- **Where:** Posts are public records (`Board.swift:846-852`), and privacy is only `Session.canSeeFeed` (`Session.swift:79-83`). Note authors: `Board.swift:292-299` stores `author`, and `CommunityNotes.swift:100` hides it from non-moderators only in the UI.
- **Attack:** Query `Post` where `author == <victim>` to read a friends-only feed. Query `Note` to see who wrote every "anonymous" note. Ratings (`NoteRating.rater`) are public too.
- **Fix:**
  - Private feeds: store them in the poster's private database, in a custom zone shared (CKShare) with friends as read-only participants. That is the CloudKit-native "friends only".
  - Notes: drop the `author` field and encrypt the author key to the Sysop/moderator key (as in C1). Creator still leaks through `creatorUserRecordID`. Truly anonymous notes need a server that writes them, so the creator is the server.
  - Change the EULA wording if this stays as-is.

### H3. Names shown on content aren't checked, so impersonation is easy. CONFIRMED
- **Where:**
  - Chat shows the `handle` stored on the line (`Board.swift:351`, `CommsTab.swift:54`). Posts, events, RSVPs and link branches do the same.
  - One-liners carry a free `handle` and `board` (`Linchpin.swift:104,117-118`).
  - SysopMail `fromHandle` / `replyTo` and Report `fromHandle` are free text.
  - `allCallers()` and `caller(from:)` (`Board.swift:126-153`) never check that `caller-<X>` was created by X.
- **Attack:**
  - Post chat lines, posts and network one-liners with handle "Sysop" or another caller's handle, plus any board name.
  - Create `caller-fake1`, `caller-fake2`… with `kind = caller`. These show up in the User List, Validation, Last Callers and the FaceTime Directory as real users.
  - Send Sysop Mail "from" someone else with your own reply-to.
- **Fix:**
  - Show the handle from the verified Caller record (look it up by `author`), not the copy saved on the content record.
  - In `allCallers`, keep a record only if `creator(of:) == key`.
  - For the network, also show the board as verified only when NetworkBoard is fixed (M5).

### H4. Callers write their own flags, ZIP code and "ZIP verified". CONFIRMED
- **Where:** `Board.swift:109,118-121,143,148`; `Session.swift:320,385,399,435-438`; `Access.swift:122,124,228-234`.
- **Attack:** Save your own `caller-<me>` with `flags = ["I","W","L",…]`, any `zip`, and `zipVerified = 1`. You then pass "level 61 or I" (Incognito) and "level 200 or W" (See Incognito), plus any conference or content rule built on survey flags or ZIP. You also reach level 13. In reverse, you can delete a restricting flag a survey gave you (for example "X = no mature content", or the planned one-liner flag, checklist #32/#33). Flags the Sysop sets on `Access` are safe: you can't remove them, and other clients trust only those for moderators (`Board.swift:240-243, 1125-1129`, which is good).
- **Impact:** Any rule built on survey flags or ZIP is only a suggestion. Level can't go above 16 this way (good). Since all content is world-readable anyway (C1/H2), ACS gates screens, not data.
- **Fix:**
  - Treat survey flags as preferences only. For anything that grants or restricts, have the Sysop's app copy the flag into the Sysop-owned `Access` record when reviewing the application, and use only Access flags in `can()`.
  - A "verified" ZIP needs proof the phone can't fake. Realistically, drop the level bump or accept it as honor-system.

### H5. Presence and incognito: incognito is cosmetic, and presence can be forged. CONFIRMED
- **Where:** `Board.swift:421-452` (no creator check in `presences`). Incognito is a UI filter only (`Session.swift:170-173`). New callers don't get a Presence record right away (L1).
- **Attack:**
  1. Read `presence-<key>` for any incognito caller to get online now, last seen, last logon and status.
  2. Subscribe to new `Caller` records. As soon as one appears, create `presence-<newKey>` with an offensive `status`. The victim's own saves now fail silently (`try?` in `Session.swift:278,285`), and Online Now shows the attacker's text next to the victim's name for good.
  3. The same squat works on `avatar-<key>` / `banner-<key>` for anyone who hasn't uploaded one. The forged picture isn't shown (creator check, `:1333`, good), but the victim can never set theirs.
- **Fix:**
  - Add `creator(of:) == key` to `presences`.
  - Use query-by-field with random names (C2) for Presence and pictures.
  - For incognito: if it must really hide, don't write `online`/`lastSeen` publicly while incognito. Write it encrypted to See-Incognito holders, or only to the private DB.

---

## Medium

### M1. Flooding and future dates, with no limit on any shared list. CONFIRMED
- **Where:**
  - ChatLine (`Board.swift:345-365`, limit 200, no sort order).
  - OneLiner, network-wide (`Linchpin.swift:95-121`, limit 100, no sort, `posted` set by the client).
  - SysopLogLine (`:1164-1187`).
  - Complaint, SysopMail, Report, NoteRequest, fake Callers.
- **Attack:**
  - Create 200 chat lines or 100 one-liners with `posted` set years ahead. They pass the "last 24h / 7 days" filter forever and fill the whole batch, so real lines never load. That holds on every Legend board for one-liners.
  - Text limits (`prefix(500)`, `prefix(80)`, 60-char status) exist only in the app. A custom client can save up to CloudKit's 1 MB per record.
  - Large asset uploads (`Media`, `BoardImage`) bypass `BoardImages.prepared` and eat the container's public storage quota, which is billed to you.
- **Fix:**
  - Sort queries by `creationDate` (set by the server, can't be faked) instead of `posted`, and filter on it.
  - Cap how many items per author are shown (for example, the last 5 one-liners per writer).
  - Clip long fields when reading, not only when writing.
  - Watch the container's usage in the console. Security Roles (a `Member` role for CREATE) is the real throttle.

### M2. Query cursors are ignored, so lists cut off silently. CONFIRMED (plain bug)
- **Where:** Every `board.records(matching:..., resultsLimit: CKQueryOperation.maximumResults)` throws away the returned cursor (`let (results, _)`): `Board.swift:128, 209, 255, 717, 834, 863, 896, 934, 995, 1065, 1118, 1179, 1223, 1253, 1299, 1312`, `Linchpin.swift:44`.
- **Impact:** Past one server batch (a few hundred), callers, posts, takedowns, bans to apply and Sysop Mail silently go missing. Combined with M1/H3, an attacker can push real records out. Takedowns dropping off is the worst case, because taken-down content quietly comes back.
- **Fix:** Loop with `records(continuingMatchFrom: cursor)` until the cursor is nil, at least for Takedown, Caller and SysopMail.

### M3. The Sysop Log's contents can be forged. CONFIRMED
- **Where:** `Board.swift:1164-1187`, `ReportsScreen.swift:50` (shows `line.line` only).
- **Attack:** The creator check only proves that the caller key wrote a line, but the screen never shows that key or its real handle. An attacker writes lines like `navyd1ver posted: "<slur>"` or `Sysop opened Security Levels`, framing other people in the record you use as evidence.
- **Fix:** Show the verified handle (from the Caller record for `caller`) next to each line, and treat the text as a claim. Better still, log only fixed event codes and build the sentence on the Sysop's side.

### M4. Community Notes can be pushed through with a few accounts. CONFIRMED
- **Where:** `Board.swift:197-202, 220-226`.
- **Attack:** Three extra iCloud accounts rate the attacker's note Helpful, and it shows. Raters aren't checked as callers, validated, or level 16 ("Write Community Notes" is UI-only).
- **Fix:** Count a rating only if the rater has a Caller record that is Sysop-validated (`Board.validated`) or passes `writeNotes` from Access. Raise the threshold as the board grows.

### M5. The Linchpin board directory can be forged and squatted. CONFIRMED
- **Where:** `Linchpin.swift:41-69`.
- **Attack:** `boards()` has no creator check, so anyone lists "LEGEND, Sysop: Michael". The real id `board-<sysop key>` uses the Sysop's key from the other container, and that key is public. An attacker pre-creates it, and the real Sysop's `list()` then fails forever.
- **Fix:** Give each board an id taken from the Sysop's key in the linchpin container. Keep a NetworkBoard only if its creator matches that id, and write that linchpin key onto the board's own System record so the two can vouch for each other. A Worker with a server-to-server key that signs listings is the stronger option.

### M6. Hide records show who blocked whom. CONFIRMED
- **Where:** `Board.swift:923-956`; `Session.swift:96`.
- **Impact:** The comment says "Nothing ever shows them they were blocked", but anyone, including the blocked person, can query `Hide` where `blocked == <me>`.
- **Fix:** Accept and reword it, or use H2's approach (only the blocker's own app hides; the two-way part needs a server or encryption).

### M7. Personal data on the public Caller record. CONFIRMED
- **Where:** `Board.swift:103-123, 136-153`.
- **Impact:**
  - `realName`, `zip` (may include the +4, which you yourself called "too precise") and all survey `answers` are readable by everyone. Survey answers can be sensitive, for example age or mature-content preferences.
  - `publicEmail` and `contactAddress` are opt-in, which is fine, but they can be scraped in bulk.
- **Fix:** Store only the 5-digit ZIP. Move answers to the private DB, or encrypt them to the Sysop key. Put real name behind the same choice as email.

---

## Low

- **L1. A new caller's first call isn't counted (bug). CONFIRMED.** `Session.apply` calls `finishLogon()` (`Session.swift:309`) before `stage = .onBoard` (`:312`), so `touchPresence`'s guard (`:275`) skips it. The new caller has no Presence record until the next launch: they're missing from Last Callers, and it opens the squat window in H5. Fix: set the stage before `finishLogon()`.
- **L2. URLs built from other people's text. CONFIRMED, small.** `CommsTab.swift:166-190` builds `facetime:`, `sms:`, `mailto:` and `tel:` URLs from another caller's `contactAddress`. A crafted value like `x@y.com?bcc=me@evil.com&body=…` or `+15551234&body=…` pre-fills the victim's Mail or Messages draft. The user still has to press Send, and FaceTime asks first. Link Tree (`LinkTree.swift:301`) opens any scheme a custom client saves (`shortcuts://`, `tel:`), because `LinkText.cleaned` runs only when typing. Fix: when reading, allow only digits, `+` or a plain email for addresses, and only `http`/`https` for links. Build the URL with `URLComponents`. Sysop Mail reply already uses `URLComponents`, which is good.
- **L3. AccessRule parser recursion.** `AccessRule.swift:103-151` is recursive. A rule like 10,000 `(` or `not not not …` could overflow the stack. Only the Sysop (table, menus, conferences) and each user for their own media can write rules, so only they could crash themselves. Fix: cap the rule at around 500 characters or 100 tokens.
- **L4. Same container as Rep Crew.** `iCloud.com.sandbox.playground` also holds Rep Crew's `CD_*` and `CrewMessage` types (schema). One console mistake or squat affects both apps. Keep that in mind when adding Security Roles.
- **L5. A moderator (level 55) can take down the Sysop's own System Media and Clip Art** (`Board.swift:773-775`, filtered by `takenDown`). This may be intended. Mentioned so it's a choice.

---

## Checked and OK

- **`creator(of:myKey:)`** (`Board.swift:543-546`) is correct, including the `__defaultOwner__` case. It is used properly on Validation, Access, Ban, Survey, BoardImage slots, System Media and Clip Art, Posts, Notes, Ratings, Decisions, NoteRequests, Follows, Hides, LinkBranch (trunk only by the Sysop), Events, RSVPs, Takedowns, Complaints, LogLines, one-liners, and avatars and banners. The trust problems above come from guessable names and missing checks, not from this helper.
- **Moderator trust:** Note decisions and takedowns count only for officers or callers whose Sysop-written Access passes the rule (`:238-245`, `:1125-1130`). Self-written flags don't get in. Good.
- **Officers:** Sysop = System creator. Co-Sysops are on the System record, which only the Sysop can write. Bans count only from current officers, and pardons work by date. Good apart from C2/C3.
- **Account and blocks** are in the private DB (`:79-91, 1024-1038`). Good.
- **Force unwraps:** `LastCallers.swift:35,44` use `lastLogon!` only after filtering `lastLogon != nil`, so they're safe. `OtherBoards.swift:24` unwraps a hard-coded URL, which is fine.
- **Decoding untrusted JSON** (answers, details, links, logon, menus, table) always uses `try?` with a fallback. No crash.
- **`%UN` in Sysop Log templates:** substitution is plain string replacement with no format specifiers, so it isn't an injection or crash risk. The only problem is forged content (M3).
- **Sysop Mail reply** builds `mailto:` with `URLComponents`, so `?` and `&` in `replyTo` are escaped.
- **`claimSysop`** uses `.ifServerRecordUnchanged` correctly. Two honest callers racing can't both win. The risk is only who gets there first (C3).

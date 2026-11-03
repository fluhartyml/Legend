# Legend — automated shakedown, Mac, build 64 + test door — 2026-11-02 21:20

Run: `Scripts/run-ui-tests.sh` (Mac signed in as the Sysop, **Production** database, looks only — nothing posted, saved or deleted). ~5 minutes; Mac must be awake and unlocked.

## Checklist rows — 61 PASS · 1 FAIL
- ❌ **#43 Events**: the board shows "Did not find record type: Event" → **deploy `Event` + `EventRSVP`** (in CloudKit-Schema.ckdb) to Production. Not a code bug. (Small fix worth doing: show a plain message instead of CloudKit's raw error.)
- Everything else Sysop-side passed: Home/Sysop/Users/Message groups + Collapse/Expand all, Sysop Mail mailboxes, Reports | Sysop Log (live lines, Watch live), Logon Sequence (Welcome Message, One-Liners, Last Callers, autosave line, rule labels), Security Levels rows, Menu Editor (↑↓, Indent, Copy, autosave), central Media Library, Last Callers, Online Now (status, On now / Recently), Complaints, Comms (Teleconference, FaceTime Directory), Feed (Everything/Following, New Post, note buttons), Profile (New Post, My Posts tabs, pictures), Your Stats, Settings (all 6 sections), About + User Agreement v2 sections.
- Not covered on the Mac (needs the 11 Pro as a new caller): levels 11/13, first-launch agreement, incognito as others see it, shake to undo, notifications, Add to Calendar.

## Accessibility audit (Apple's) — 324 notes over 23 screens; the ones that matter
1. **Contrast failed — 14 gray texts** (Comms, Complaints, Logon Sequence, Profile, Sysop Menu, User Editor, User List, Your Stats). Likely the gray `.secondary` text and the gray Renegade codes. 116 more "nearly passed". Fix: a slightly darker gray for secondary text.
2. **Text fields with no spoken name — 12** (Logon Sequence, Menu Editor, Security Levels, User Editor): the rule boxes, name/icon boxes and level boxes. Fix: `.accessibilityLabel` on each TextField (the label above is visual only).
3. **Pickers missing an action — 4** (e.g. "Since" in Sysop Log, Survey/Announcement pickers): mostly SwiftUI-on-Mac quirks; check on iPhone.
4. **Menu rows "unknown role" — 9** (rows that open menus with pictures): VoiceOver may not call them buttons. Fix: `.accessibilityAddTraits(.isButton)` on MenuRow links.
5. Ignore: "no description" on unnamed groups/lists/Touch Bar (69 + 22 + 23) — containers, not things a person taps.

## His font rules
- **18 pt is a minimum, not a maximum.** macOS has no Dynamic Type, so the "scales up with Text Size" check must run on iPhone. Today AppFont is fixed 18 pt and does NOT scale up — to fix (planned).
- **Fonts made bigger by this test: none.** The audit only reads; no font was changed.

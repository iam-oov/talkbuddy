---
version: 1
slug: "app-lib-ui-home-screen-dart"
primary_target: "app/lib/ui/home_screen.dart"
related_targets: []
---

# Surface: TalkBuddy Home

Mode: operate. Scope: the Home screen of the Android app (`app/lib/ui/home_screen.dart`), inside the established Material 3 dark teal world the call and recap screens share.

Audience and job: an A2 English learner opens the app to take today's voice class with the tutor. Before the class they need only what helps them start. The user named two blockers: too much information before the start button, and a Home that looks the same every day.

Constraints: English immersion; Cerebro button stays in the app bar; voice and model stay changeable; unit choice stays possible; pull-to-refresh, loading and offline states stay.

## Direction contract

THESIS: Home is the road from A2 to B1. Today's unit is an open stop on a vertical path the learner sees moving. It refuses the dashboard of equal cards stacked above a start button.

OWN-WORLD: Material 3 dark teal roles (surface #0e1513, primary #82d5c8, primaryContainer #005048, secondaryContainer #334b47, outlineVariant #3f4947), the Roboto type scale, round 40dp unit nodes on a 2dp rail. Today's node wears the tutor orb's two-ring glow, mastered nodes are filled and checked, upcoming nodes are dim.

STORY: The learner sees where they stand on the road, reads what today's stop teaches and one real drill from it, which rotates daily, and starts with one tap. Last time's recap sits on the node behind them. Weak patterns ride as a focus chip inside today's stop. Tapping any node opens it as today's stop.

FIRST VIEWPORT: The app bar has the "TalkBuddy" title and the Cerebro icon. Below it, the A2→B1 road bar, with "N of 12 mastered" and the streak in one line. Then the path column: the previous node (with its last-session line, if any) and today's open card. The card holds the unit title in headline type, a one-line summary, structure tags, the focus chip, the drill quote, a full-width "Start with Thalia" filled button, and a compact voice · model line. Next units follow dimmed. On open, the path scrolls so today's card is in view.

FORM: Unit path, position 7 of 7 on the ordered list (plan, conversation preview, question, card, launcher, timeline, path); seed:355a2e50b26dcb9f.

Signature interaction and motion: tapping a node turns it into the open stop. It expands with a single 300ms ease-out size change. Today's glow breathes on the orb's 2.2s cycle, and is still when the system turns animations off.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance

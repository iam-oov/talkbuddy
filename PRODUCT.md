# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

## Users

Adult Spanish speakers practicing spoken English from A2 to B1, starting with the owner. They sign in with Google (allow-listed emails) and take a short voice class on their own Android phone, usually once a day, hands-free.

## Product Purpose

TalkBuddy is an English tutor you talk to like a phone call. Each class runs a short lesson, three drills and a guided conversation on one curriculum unit, then saves a recap, updates weak patterns, the streak and the next task. Success is the learner taking the daily class consistently and moving from A2 to B1.

## Positioning

The tutor calls the shots like a real teacher on a call: it speaks first, listens full-duplex with barge-in, raises difficulty in real time (base to B1 stretch) and corrects silently on screen, 80% structure and 20% pronunciation, never out loud. Each learner can also ask Cerebro, by voice, to change their own copy of the app.

## Operating Context

- A 12-unit A2→B1 curriculum (`backend/src/curriculum.ts`); each unit has 1-2 grammar structures, 3 drill seeds and a B1 stretch guide.
- Class flow: Home → Live class (lesson, drills 1/3..3/3, conversation) → Recap → Home.
- The Cerebro core (`app/lib/core/`) is protected: it signs users in, rings incoming Cerebro calls, lists the user's change requests and offers new APK versions. Every user gets their own branch and builds.
- The user said what stops them from starting the daily class: too much information before the start button, and a Home that looks the same every day.

## Capabilities and Constraints

- Flutter, Android only. Release APKs are signed with a key that lives on the build server.
- Tutor screens are 100% English immersion. The Cerebro core screens are in Spanish.
- Voices: Deepgram Aura-2 (default Thalia), Azure Neural, phone voice. Tutor models: Claude Sonnet 5.5, DeepSeek V4 Pro.
- Home data: level, streak days, mastered/total units, recommended unit, active task, weak patterns, last session summary.

## Brand Commitments

- Name: TalkBuddy. The tutor's default voice is Thalia.
- English immersion inside the tutor experience.

## Evidence on Hand

- The real curriculum content (unit titles, structures, examples, drill seeds) in `backend/src/curriculum.ts`.
- No testimonials, metrics or learner counts exist; do not invent them.

## Product Principles

1. Talking is the product: every screen leads back to speaking with the tutor.
2. One next step, not a dashboard: before a class, show only what helps the learner start.
3. Every day should feel like a new day: the content of today's class, not the chrome, carries the change.
4. Correct without shame: mistakes become quiet, specific help.
5. The learner shapes their own app through Cerebro, without leaving it.

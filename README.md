# Habit Vault

**Build better habits. Keep them to yourself.**

**[Open Habit Vault →](https://manishsubba30.github.io/habit-vault/)**

Habit Vault is a free, private habit tracker. Create a vault with a name and passcode, then log in from any phone or browser. Everything is encrypted on your device before it syncs, so the server only ever holds scrambled data. No ads, no tracking.

## What it does

- **Month and week views**: tick off habits on a calendar grid, with daily progress, perfect days and a goal-vs-actual analysis.
- **Flexible goals**: every day, N days a week (e.g. gym 5 days a week) or N days a month. Rest days are free and only skips beyond them count as missed. Weeks run Monday to Sunday even across months.
- **Playbooks**: a motivational page for each habit (why it matters, what you gain, the cost of skipping, return on investment, quotes) that you can edit.
- **Trackers tab** for daily logging, kept separate from the motivational Playbook:
  - **Money**: *Quick add* lets you type `250 swiggy, 40 chai, 120 auto` and logs each one with a category (it learns from your corrections), plus income, a needs/wants/savings split and spending charts.
  - **Gym**: any exercise you like, measured the way it should be (weight and reps, reps only, time or distance), with personal records, progress charts, body weight and encrypted progress photos with a before/after view.
- **Friends (optional)**: levels, XP and badges for showing up; add friends with a code or a WhatsApp link, compete on a weekly leaderboard, start group challenges and send cheers. You pick which habits friends can see. Money, gym numbers and photos are never shared.
- **Share progress**: make an image of the habits you choose to send to a friend.
- **Log in anywhere**: your encrypted vault syncs, so the same name and passcode open it on any phone or browser.
- **Several people, one device**: each person logs in with their own name and passcode. Nobody's name is shown on the lock screen.
- **Works on phones**: open it in your phone's browser and choose "Add to Home Screen".

## Privacy and security

| | |
|---|---|
| Encryption | AES-256-GCM with a fresh random IV on every save; photos encrypted one by one |
| Key | PBKDF2-SHA256, 600,000 iterations, random 128-bit salt, from your passcode |
| Storage | Your browser (localStorage, photos in IndexedDB) plus an encrypted copy in a Supabase database for sync |
| Sync | Only ciphertext is uploaded. Access needs a token derived from your passcode on your device (PBKDF2, separate salt); the database stores only its SHA-256 hash. Your passcode and encryption key never leave your device |
| Network | Only the sync database. A Content-Security-Policy blocks every other network request |
| Login | Vaults are found by a SHA-256 hash of your name, so the lock screen lists nobody |
| Friends | Off by default. When you turn it on, a small score card (display name, level, XP, weekly score, streak, badges and the habits you pick) is stored readable so friends can see it. Turning it off deletes it |

Your passcode can't be recovered, by you or anyone else. Make an encrypted backup from Settings now and then; it's safe to keep in cloud storage.

## Run your own copy

It's a single file. Fork the repo and enable GitHub Pages.

To have your own sync server, create a free Supabase project, run `supabase-setup.sql` in its SQL Editor, and put your project URL and publishable key in the `CLOUD` line of `index.html` (and in the `connect-src` part of its Content-Security-Policy). Leave `CLOUD` empty and the app keeps everything on the device instead.

## Licence

MIT © 2026 Manish Subba. See [LICENSE](LICENSE).

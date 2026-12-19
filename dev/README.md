# Changing Habit Vault safely

`index.html` is the whole app and the only source file. GitHub Pages serves `main`, so whatever is merged to `main` is live about a minute later. People's vaults live in their browsers and in Supabase, so a careless change can lock them out or lose data. Follow these rules.

## Never change (it would lock everyone out)

- The storage keys (`habitvault.vault.v1…`, `habitvault.sync.v1…`), the name hash in `userId()`, the sync-token salt in `authToken()`, the encryption `AAD` strings, and the PBKDF2 settings.
- The signatures of the `hv_*` functions in `supabase-setup.sql`. Add new functions instead, and keep the old ones.
- After adding functions to `supabase-setup.sql`, run the whole file again in the Supabase SQL Editor *before* merging the app change. It is safe to rerun.

## Data changes

- Add fields; don't rename or remove them. Old vaults must still open, so give new fields a default where they're read.
- `normalize()` keeps fields it doesn't know, so an older copy of the app open on another device won't delete a newer feature's data when it saves.
- If a release adds data that older versions shouldn't edit, raise `APP_VERSION`. Older copies then show "A newer version is available. Reload".

## Workflow

1. Work on a branch, never directly on `main`.
2. Run the tests below.
3. Open a pull request, then merge it. Pages redeploys on its own.
4. For the Claude page copy (sync off): `python3 dev/variant.py /tmp/claude-page.html`.

## Tests

They run the real app in several browser "devices" against a local copy of the database.

```bash
# 1. Database (PostgreSQL 14+), set up like Supabase
sudo -u postgres psql -c "create database hvtest"
sudo -u postgres psql -c "alter user postgres password 'pw'"
sudo -u postgres psql -d hvtest -f dev/tests/db-pre.sql
sudo -u postgres psql -d hvtest -f supabase-setup.sql
sudo -u postgres psql -d hvtest -f dev/tests/db-rules.sql   # checks the access rules by hand
sudo -u postgres psql -d hvtest -f dev/tests/db-social.sql  # same for the Friends functions

# 2. Local stand-in for the Supabase API on port 54321
cd dev/tests && npm install && npx playwright install chromium
node shim.js &

# 3. Two copies of the app: one syncing to the stand-in, one device-only
cd ../.. && mkdir -p dev/tests/site
python3 dev/variant.py dev/tests/site/a.html http://127.0.0.1:54321 sb_publishable_TESTKEY
python3 dev/variant.py dev/tests/site/local.html
python3 -m http.server 8088 --bind 127.0.0.1 --directory dev/tests/site &

# 4. Run
cd dev/tests && node e2e.js && node compat.js && node quickadd.js && node social.js
```

`e2e.js` covers creating a vault, logging in on another device, photo sync, edits from two devices, simultaneous edits, a taken name, a wrong passcode, a passcode change reaching every device, moving an older device-only vault online, a server outage and recovery, and erasing the online copy. `quickadd.js` checks the quick-add parser and the Trackers tab. `social.js` checks custom gym exercises and the Friends tab with three people: friend codes, the leaderboard, cheers, a group challenge joined by link, what the server can see, a new code, and turning Friends off. `compat.js` checks that data written by a newer version survives an older version saving. Both should end with `errors []`.

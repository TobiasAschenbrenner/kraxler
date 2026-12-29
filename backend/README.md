# Backend API

[Architecture and deployment](../docs/architecture.md) · [Database](../docs/database.md) · [Security](../docs/security.md) · [Tests](../docs/quality-and-testing.md) · [Performance](../docs/performance/README.md)

The Kraxler API is built with Node.js, Express, and TypeScript.

## Requirements

- Node.js 24 and npm 11 match CI
- MongoDB for local development. Tests start their own MongoDB process.

## Local development

```sh
npm ci
cp -n .env.example .env
```

Set `MONGODB_URI` in `.env` to your development database. Run `npm run seed` for sample data, then `npm run dev`. The service listens on port `3000` by default. See [setup](../README.md#run-locally) for Firebase and Cloudinary.

## Available commands

- `npm run dev` — start the API and reload after source changes
- `npm run typecheck` — check the application and test types without emitting JavaScript
- `npm run build` — compile the TypeScript application
- `npm test` — run the automated tests once
- `npm run test:watch` — rerun tests while files change
- `npm run lint` — check the source and tests for code-quality issues

## Service status

- `GET /health` confirms that the API process is running.
- `GET /ready` confirms that the API can serve requests and reach MongoDB.

## Profile photos

The `Kraxler-Profile-Photos: protected` header on `GET /ready` confirms that this deployment has Cloudinary settings and can process a sample JPEG locally. This smoke test does not contact Cloudinary or verify the credentials.

Only authenticated users can change their own photo, through `PUT /api/v1/me/profile`. The iPhone sends a 256 × 256 JPEG up to 48 KiB. After the size and format checks, Sharp decodes the thumbnail with a 65,536 pixel limit and re-encodes it without source metadata. The server allows six photo attempts per account per minute per process. Changes to a name, photo removal, and deletion are independent of this limit. Install optional npm dependencies for Sharp on the target platform.

New photos use random IDs under `kraxler/<environment>/avatars/protected/` with Cloudinary's authenticated delivery type. MongoDB stores the ID. The signed-in owner's profile response supplies a [one-hour download link](https://cloudinary.com/documentation/control_access_to_media#providing_time_limited_access_to_private_media_assets). Treat the entire link as a temporary credential. Anyone who obtains it can use it until it expires. Never log response bodies or download URLs. These downloads bypass the CDN cache and Cloudinary counts twice the bandwidth. Store only the protected thumbnail for offline use. Never persist the signed link.

Existing public links remain valid until the old photo is replaced or removed. Roll out the new reader and removal logic together with the uploader. Older server versions cannot remove protected IDs. Test with a disposable profile before release, including a fresh sign-in, replacement, removal and account deletion. Do not change the delivery type or permissions of the separate topo library.

## Profile preferences

Authenticated clients read the profile at `GET /api/v1/me/profile`. The response includes `supportsPreferences: true` and, when saved, `data.preferences`. The existing profile update only edits the name and photo.

Use `PUT /api/v1/me/profile/preferences` to replace the signed-in user's styles and grade bounds. An empty array leaves every discipline available. Omitted bounds mean Any. The app sends `onboarding` only when completing or skipping setup. Subsequent preference changes preserve that decision.

```json
{
  "styles": [
    { "discipline": "sport", "scale": "french", "minimum": "6a", "maximum": "7b" },
    { "discipline": "bouldering", "scale": "vScale" }
  ],
  "onboarding": "completed"
}
```

## Account deletion

The profile response advertises `supportsAccountDeletion: true`. All deletion requests require a Firebase bearer token, a revocation check and exactly `{"confirm":true}`. The server uses the UID from that verified token. It never accepts a target UID from the client.

The server keeps the original private data in place until Firebase confirms removal. Preparation records a temporary UID and provider in MongoDB. It never copies private content or stores credentials. While a request is unresolved, private reads and writes require an active session or return 409 during cleanup. An in-flight save also returns 409. A new registration with the same email receives its own UID.

- Email and Google use `POST /api/v1/me/account/prepare`, then `DELETE /api/v1/me/account`. Both calls require an active session. Preparation checks the Firebase deletion permission and returns 412 if it cannot confirm access. The second call requires the same UID and provider with a preparation less than two minutes old. Only this call can ask Firebase Admin to delete a user. An error after a confirmed Firebase deletion can return HTTP 202 with `identityDeleted: true` and `cleanupPending: true`.
- Apple uses `POST /api/v1/me/account/prepare-apple` after reauthentication within five minutes. The iPhone revokes the Apple authorization and removes the Firebase identity. The server independently checks for that exact identity before erasing the data.
- Older clients send `DELETE /api/v1/me/account/data` or `DELETE /api/v1/me/account-data`. Their legacy receipt acknowledges removal from view. They use the same protected cleanup worker. The second URL still requires a recent login.

The server checks for unfinished work at startup and every 15 seconds. Only a successful Firebase removal or a confirmed missing Firebase user permits removal of the avatar, saved routes, ticks, preferences and profile. Uncertain results stay pending. A live account regains access while the server watches for late responses for up to ten minutes. The worker never issues sign-in deletion requests. Cleanup retries after a restart or storage failure. On completion, a digest blocks stale tokens for two hours. Shared climbing areas, routes and topo images stay intact.

Deploy the server before installing the updated iOS app. Check `GET /ready/account-deletion` for HTTP 200 and the `Kraxler-Account-Deletion` header with value `identity-first`. This read-only check caches the permission result for one minute. The backend needs Firebase user lookup and deletion permissions and access to the Google Cloud Resource Manager permission check. When rolling back, keep reconciliation running until outstanding jobs finish.

The delivery limits still apply across registrations. Verification and address changes share a 30-second cooldown and a limit of five messages per address per UTC day on each server process.

## Email verification

Private endpoints require a verified email on password sign-ins. Apple and Google sign-ins can continue directly. The check runs on the claims from a Firebase Admin verified ID token. Public climbing data stays available.

### Test locally

Run the Firebase CLI from this directory in a separate terminal. The test configuration binds to the local machine and uses a disposable demo project.

```sh
npx firebase-tools@16.0.1 emulators:start --only auth --project demo-kraxler-phase15 --config firebase.test.json
```

With the emulator running, use `KRAXLER_AUTH_EMULATOR=1 npm test` to include registration, address changes, password reset and identity deletion. The [iOS simulator test](../ios/README.md#account-verification) uses the same emulator. A normal test run skips three emulator tests across two suites.

### Enable branded email on the existing server

The iPhone sends a Firebase ID token to `POST /account/send`. Registration uses the authenticated account’s address. A change request also supplies `newEmail` and requires a verified password account with a sign-in within the last five minutes. The app asks for the current password if the sign-in is too old. Passwords stay with Firebase.

Forgot password sends only the email address to `POST /account/password-reset`. All well-formed requests receive the same empty 202 response before account lookup. Only active accounts with a password provider can receive a link. Opening a reset link checks it without changing credentials. The mobile page submits matching passwords of at least 15 characters directly to Firebase using the project’s public web API key. Allow Identity Toolkit requests from the page as well as the server.

With `RESEND_API_KEY` unset, the server selects Firebase's built-in sender. The app also recognizes the older Kraxler API's explicit missing-route response. A timeout, ambiguous response or quota error never triggers a second delivery through Firebase.

Before enabling delivery on a deployment:

1. Include `emails/` and `public/account/` alongside `dist/`. Serve `/account/action`, `/account/mark.png`, and `/account/confirm` from the API’s public HTTPS origin. Set `KRAXLER_EMAIL_ORIGIN` to that origin without a trailing slash. Check that the bare action URL shows an invalid link.
2. Set `FIREBASE_PROJECT_ID` and `FIREBASE_WEB_API_KEY` for the iOS app's project. The web key must allow server-side Identity Toolkit calls. The [Admin SDK](https://firebase.google.com/docs/admin/setup) needs credentials with permission to read users and [generate email links](https://docs.cloud.google.com/identity-platform/docs/reference/rest/v1/accounts/sendOobCode). Use application default credentials or supply `FIREBASE_CLIENT_EMAIL` and `FIREBASE_PRIVATE_KEY` together through the host's private settings. Never include a service account file in the app, repository or deployment archive.
3. In Resend, verify `auth.kraxler.app`, leave click and open tracking off, and use a [sending-only key](https://resend.com/docs/api-reference/api-keys/create-api-key) restricted to that subdomain. Set `RESEND_API_KEY` only in the server's secret settings. Keep the Free plan and leave pay-as-you-go disabled.
4. After restarting, register with an inbox you control. Check the message from **Kraxler <accounts@auth.kraxler.app>**, the branded page, reopening the app, and a change to a second inbox. Reopen a used link to check rejection. Test Forgot password from sign-in, including a used reset link. Leave the existing Firebase handler for address recovery and older clients in place.

The API inserts only the mode and single-use code into the link fragment. The page clears browser history for that URL and posts the code to the same origin. Legacy query links remain supported. Exclude account request bodies, authorization headers and query strings from logs. Never log the rendered emails or provider response bodies.

The sender allows up to 90 attempts per UTC day per server process, with five attempts per recipient or account operation and a 30-second cooldown. Password resets use a separate cooldown and at most 30 of those 90 attempts. Public lookups are limited to 30 per minute, with 30 seconds between requests per address. Those counters reset on restart. The [Resend Free limits](https://resend.com/pricing) apply across the account. To revert to Firebase delivery, remove `RESEND_API_KEY` and restart. This disables new requests for branded password resets. Keep the confirmation page and its Firebase configuration available for outstanding links.

# Backend API

The Kraxler API is built with Node.js, Express, and TypeScript.

## Requirements

- Node.js 22 or later
- npm 11 or later

## Local development

```sh
npm install
cp .env.example .env
npm run dev
```

The service listens on port `3000` by default.

## Available commands

- `npm run dev` — start the API and reload after source changes
- `npm run build` — compile the TypeScript application
- `npm test` — run the automated tests once
- `npm run test:watch` — rerun tests while files change
- `npm run lint` — check the source and tests for code-quality issues

## Service status

- `GET /health` confirms that the API process is running.
- `GET /ready` confirms that the API can serve requests and reach MongoDB.

## Email verification

Private endpoints require a verified email on password sign-ins. Apple and Google sign-ins can continue directly. The check runs on the claims from a Firebase Admin verified ID token. Public climbing data stays available.

### Test locally

Run the Firebase CLI from this directory in a separate terminal. The test configuration binds to the local machine and uses a disposable demo project.

```sh
firebase emulators:start --only auth --project demo-kraxler-phase15 --config firebase.test.json
```

With the emulator running, use `KRAXLER_AUTH_EMULATOR=1 npm test` to include the full registration and address change test. The [iOS simulator test](../ios/README.md#account-verification) uses the same emulator. A normal test run skips the two opt-in tests in their respective suites.

### Activate the branded confirmation page after approval

1. Deploy the API with `public/account` alongside `dist`. Set `FIREBASE_PROJECT_ID` and `FIREBASE_WEB_API_KEY` for the same Firebase project as the iOS app. The key must allow Identity Toolkit requests from the server. Keep service account credentials on the server.
2. Exclude query strings for `/account` from hosting and proxy logs. Treat action links as single-use credentials. Test the HTTPS path `/account/action` with a disposable account. A bare URL should show an invalid link. A GET alone cannot confirm an address. The page removes the query from history and posts the code to `/account/confirm`.
3. Configure the [Firebase email action URL](https://firebase.google.com/docs/auth/custom-email-handler) to use the deployed HTTPS origin plus `/account/action`. The setting is shared across templates. Check registration, an address change and recovery before releasing. Recovery and password resets are forwarded to the project's standard handler. To roll back, restore the standard handler in Firebase and keep the new endpoint available while previously issued links remain valid.

### Email delivery

Firebase Authentication sends both messages. Use **Kraxler** as the sender name and **Verify your Kraxler email** for registration. Use **Confirm your new email** for the replacement address where supported. Keep the security notice to the old address distinct.

[Firebase limits changes to managed email bodies](https://support.google.com/firebase/answer/7000714?hl=en). The [registration](emails/verify-email.html) and [new address](emails/confirm-new-email.html) HTML designs are prepared for a custom sender. They are outside the public directory and are not sent by Firebase. If a custom sender is adopted, supply an HTML-escaped, trusted HTTPS asset origin without a trailing slash as `{{assetOrigin}}` and the HTML-escaped Firebase confirmation link as `{{actionUrl}}`. Disable link tracking and send each message only once.

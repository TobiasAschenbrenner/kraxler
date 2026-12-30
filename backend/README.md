[← Kraxler](../README.md)

# Backend API

The TypeScript service uses Express 5 and Mongoose. Follow the [local setup](../README.md#run-locally) to start the public catalogue. Run the commands below from `backend/`.

## Requests

All paths in these tables start with `/api/v1`. Supply `bbox` as `west,south,east,north` in degrees.

| Method and path | Result |
| --- | --- |
| `GET /areas?bbox=2,48,12,50` | Areas inside the bounding box |
| `GET /map-routes?bbox=2,48,12,50` | Route summaries for visible crags, their sectors and any starts inside the box |
| `GET /areas/:areaId/routes` | Routes in the area and its descendants, with optional filters |
| `GET /routes/:routeId` | One route with its description and available topo references |
| `GET /search?q=cuvier` | Matching areas and routes |

Map summaries omit descriptions and topo references. Fetch the route detail when a climber opens a route.

Private requests require `Authorization: Bearer <Firebase ID token>`. Password accounts must verify their email first.

| Method and path | Purpose |
| --- | --- |
| `GET /me/routes` | List the signed-in user’s library |
| `GET` or `PUT /me/routes/:routeId` | Read or replace both `isSaved` and `isTicked` |
| `GET` or `PUT /me/profile` | Read the profile or change the name and photo |
| `PUT /me/profile/preferences` | Replace disciplines and grade bounds |

<details>
<summary>Example preference update</summary>

```json
{
  "styles": [
    { "discipline": "sport", "scale": "french", "minimum": "6a", "maximum": "7b" },
    { "discipline": "bouldering", "scale": "vScale" }
  ]
}
```

Omitted bounds mean any grade. An empty `styles` array allows all disciplines. Send `onboarding` only when completing or skipping setup.

</details>

## Service configuration

Keep development values in `.env` and production secrets in the host’s environment. Use the same Firebase project as the iPhone app.

- **Database.** Set `MONGODB_URI`. The HTTP port defaults to `3000`.
- **Private endpoints.** Set `FIREBASE_PROJECT_ID`. Use application default credentials, for example `GOOGLE_APPLICATION_CREDENTIALS` pointing to a private service account file. Alternatively, supply `FIREBASE_CLIENT_EMAIL` and `FIREBASE_PRIVATE_KEY` together.
- **Profile photos.** Set `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_API_KEY` and `CLOUDINARY_API_SECRET` together. Install Sharp’s optional platform packages.
- **Production.** Run `npm run build`, then `npm start`. Deploy `emails/` and `public/account/` alongside `dist/`. Check `/health` and `/ready` after restart.

<details>
<summary>Configure branded account email</summary>

1. Set `KRAXLER_EMAIL_ORIGIN` to the public HTTPS origin without a trailing slash. Set `FIREBASE_WEB_API_KEY` for Identity Toolkit. Firebase Admin needs user lookup and link generation permissions.
2. Verify `auth.kraxler.app` in Resend, disable open and click tracking and set a sending-only `RESEND_API_KEY` restricted to the subdomain.
3. With a disposable account, check verification, change of address, password reset and rejection of reused links.

The unversioned endpoints are `POST /account/send`, `POST /account/password-reset`, `GET /account/action` and `POST /account/confirm`. With no Resend key, verification uses Firebase delivery. Keep the action page available for links already sent.

Each server process allows 90 attempts per UTC day, including up to 30 password resets. Recipient limits include a 30-second cooldown and five attempts per day.

</details>

<details>
<summary>Account deletion and interrupted requests</summary>

Check `GET /ready/account-deletion` for HTTP 200. Firebase Admin needs user lookup and deletion permissions plus access to the Google Cloud Resource Manager permission check. Use a disposable account for deletion tests.

Send the bearer token and the JSON body `{"confirm":true}` with each request.

- **Email or Google.** Call `POST /api/v1/me/account/prepare`, then `DELETE /api/v1/me/account` within two minutes using the same account and provider.
- **Apple.** Reauthenticate, then call `POST /api/v1/me/account/prepare-apple` within five minutes. The app revokes the grant and removes the Firebase identity.

| Response | Action |
| --- | --- |
| `409` | Let the active write or cleanup finish before retrying. |
| `412` | Check Firebase deletion permissions before another attempt. |
| `202` with `cleanupPending` | Identity removal succeeded. Keep the cleanup worker running until it finishes. |

</details>

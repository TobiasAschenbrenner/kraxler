[Kraxler](../README.md) / Security

# Security and privacy

**The climbing catalogue is shared. Each climber owns their profile, preferences, saved routes and ticks.** The API authenticates private requests even when the iPhone already has a signed-in session.

## Threat model

![Trust boundaries between the device, Express and managed services](images/threat-model.svg)

The API treats client input as untrusted. Private routes take the account ID from a verified Firebase token. Shared catalogue reads accept anonymous requests. The table groups threats by STRIDE category.

| Threat | Control | Evidence |
|---|---|---|
| Spoofing · forged session or unverified address | [Authentication](../backend/src/middleware/require-authentication.ts) verifies bearer tokens. Password sign-ins need a verified email. Address changes require a recent sign-in and confirmation at the new address. | [Verification](../backend/test/verification.integration.test.ts) · [Email actions](../backend/test/email-actions.integration.test.ts) |
| Elevation of privilege · access to another library | Private reads and writes use the verified UID. Responses carry `private, no-store`. | [Account isolation](../backend/test/personal-routes.integration.test.ts) |
| Tampering · malformed coordinates or catalogue records | [Map queries](../backend/src/modules/areas/area.query.ts) validate bounds. Imports check area ancestry, grades and media references. | [Bounds](../backend/test/areas.integration.test.ts) · [Imports](../backend/test/climbing-import.integration.test.ts) |
| Information disclosure · credentials, searches or locations in logs | The [request logger](../backend/src/middleware/request-logger.ts) records the request ID, method, route template, status and duration. [Account actions](../backend/src/app.ts) run before it. | [Success, error and unknown paths](../backend/test/request-logger.integration.test.ts) |
| Information disclosure · second user on a shared phone | The library cache separates accounts. Sign-out clears the protected profile file. | [Account switching](../ios/Kraxler/KraxlerTests/LibraryStateSafetyTests.swift) · [Profile cache](../ios/Kraxler/KraxlerTests/ProfileTests.swift) |
| Denial of service · excessive image processing | Body, pixel and per-account upload limits bound the work of [image processing](../backend/src/modules/profile/avatar-image.ts). | [Upload limits](../backend/test/profile.integration.test.ts) |
| Tampering · a late write during deletion | [Account activity](../backend/src/modules/deletion/account-deletion.ts) coordinates writes and waits for confirmed identity removal before cleanup. | [Concurrent writes](../backend/test/personal-routes.integration.test.ts) · [Recovery](../backend/test/account-deletion.integration.test.ts) |

**Operational limits.** Upload limits apply per server process. The application log policy covers Express. Hosting and proxy logs have their own settings. Treat signed photo links and single-use email links as credentials when sharing diagnostics.

Kraxler ships the public map token and Firebase client configuration with the app. Firebase Admin and Cloudinary credentials belong in the [backend environment](../backend/.env.example). Git ignores the local configuration files. The [dependency audit](../.github/workflows/dependencies.yml) checks the backend lockfile weekly.

## What happens to a profile photo?

1. The iPhone sends a **256 × 256 JPEG up to 48 KiB**. The server allows six attempts per account per minute per process. Sharp decodes at most 65,536 pixels and strips source metadata by re-encoding.
2. [Avatar storage](../backend/src/modules/profile/avatar-storage.ts) gives new photos random IDs and uses authenticated Cloudinary delivery. MongoDB stores the reference. The owner’s profile returns a [time-limited download URL](https://cloudinary.com/documentation/control_access_to_media#providing_time_limited_access_to_private_media_assets). Treat the URL as a credential while valid.
3. **The link expires after one hour. The photo remains.** Reloading the profile issues a fresh link. The [offline profile](../ios/Kraxler/Kraxler/Core/Persistence/OfflineProfileStore.swift) saves the name and thumbnail under iOS file protection, excludes the folder from backups and omits the URL and email. After normal sign-out, the same account can reuse an in-memory thumbnail once within two minutes.

The protected delivery policy applies to new uploads. [Older photo references](../backend/README.md#profile-photos) remain readable until replacement. Shared topo images have a separate delivery path.

## When deletion is interrupted

The [server verifier](../backend/src/auth/auth-token.ts) uses [Firebase ID token verification](https://firebase.google.com/docs/auth/admin/verify-id-tokens) and checks [session revocation](https://firebase.google.com/docs/auth/admin/manage-sessions) for sensitive deletion requests.

- **Email and Google** use an active session and a short-lived preparation bound to the same user and provider. The server removes the Firebase identity. The app also attempts to disconnect the matching Google account.
- **Apple** requires fresh authorization. The iPhone revokes Apple authorization and removes the Firebase identity. The server independently checks that identity.
- **Recovery** runs on server startup and every 15 seconds. An uncertain outcome preserves the private data. Confirmed identity removal permits cleanup of the photo, profile, preferences, saves and ticks. A failed cleanup can then be retried safely.

See [server configuration and deletion checks](../backend/README.md#account-deletion) and [iPhone account tests](../ios/Kraxler/KraxlerTests/AccountDeletionTests.swift). Use disposable accounts for manual deletion checks.

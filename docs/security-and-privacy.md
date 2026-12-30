[← Kraxler](../README.md)

# Security and privacy

The climbing catalogue is public. Profiles, preferences, saved routes and ticks belong to one Firebase account.

## Threat model

**The highest risks are account takeover and permanent data loss.** Threats come from anonymous callers, other users and people with access to a shared phone or a forwarded link.

![Trust boundaries between the iPhone, the API and Firebase, Atlas and Cloudinary. The API checks identity and input before accessing private data.](images/threat-model.svg)

Firebase Admin verifies private requests. Password accounts also require a verified email address. For branded emails, Resend delivers a single-use link that the recipient opens in a browser.

| STRIDE | What could go wrong | Safeguard |
| --- | --- | --- |
| Spoofing | Someone tries to change an email address with a revoked session. | The API checks for revocation. The user must confirm the new address. |
| Tampering | A modified request supplies invalid map bounds. | Zod validates coordinates, filters and write payloads. |
| Repudiation | A user disputes a library update. | Express logs the request ID, route template, status and duration. |
| Information disclosure | A second user sees the previous climber’s library. | The phone separates libraries by user ID. Private responses use `private, no-store`. |
| Denial of service | Repeated uploads exhaust image processing capacity. | Each process accepts six photo attempts per account per minute. Sharp caps decoding at 65,536 pixels. |
| Elevation of privilege | A user tries to delete someone else’s account. | The API uses the verified user ID and rejects a supplied target. |

### Residual risks

- Someone with an unlocked phone could change the sign-in email or delete the Kraxler account (email or Google sign-in).
- Anyone with a signed photo link can use it for one hour. Older public links work until replacement or removal.
- Restarting a server process resets its upload counters.
- Logs trace requests but cannot prove who held the phone. Check proxy logs separately.

<details>
<summary>How the safeguards are tested</summary>

- **Identity.** The Firebase Auth emulator exercises registration, email changes and link reuse. API tests check revoked sessions and account isolation.
- **Input and privacy.** Tests cover invalid coordinates, malformed images, upload limits and omission of search terms, coordinates and credentials from logs.
- **Deletion.** Tests simulate concurrent writes, lost responses and restarts. An uncertain outcome must preserve private data.

</details>

## Email changes and password resets

- **Change Email** uses the current session. The old address stays active until the user confirms the new one. Apple and Google addresses are read-only in Kraxler.
- **Password reset** returns `202` for any well-formed address before account lookup. The response is the same whether an account exists or not.

## Profile photos

Sharp re-encodes each 256 × 256 JPEG (up to 48 KiB) to strip metadata. Cloudinary stores new photos under random IDs with authenticated delivery.

The protected offline profile contains only the name and thumbnail. Signing out clears the file.

## Account deletion

**The server waits for confirmed identity removal before erasing private data.**

- **Email and Google.** The API checks for revocation and requires confirmation within two minutes of preparation. It then deletes the Firebase identity.
- **Apple.** The phone obtains fresh authorisation, revokes the grant and deletes the Firebase identity.

After active writes finish, cleanup removes the profile, preferences, photo, saves and ticks. The worker checks pending jobs at startup and every 15 seconds.

The [backend guide](../backend/README.md) lists the required credentials, requests and recovery responses.

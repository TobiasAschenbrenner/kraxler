# Kraxler

<a href="https://stats.uptimerobot.com/W4Unmpz3eV">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://badge.uptimerobot.com/psp/138a8264f6844cb7b5d0214896a0bd12.svg?style=logo&amp;theme=dark">
    <img src="https://badge.uptimerobot.com/psp/138a8264f6844cb7b5d0214896a0bd12.svg?style=logo&amp;theme=light" alt="Kraxler API status">
  </picture>
</a>

Kraxler is an offline climbing guide for iPhone. Climbers download an area’s map, routes and **topos** (photos showing the line of a climb). The app saves bookmarks and completed climbs (**ticks**) locally and syncs them when reception returns.

The SwiftUI app uses Mapbox for maps and SwiftData for downloaded routes. A TypeScript API built with Express serves the catalogue from MongoDB Atlas.

<details>
<summary><strong>Watch the iPhone walkthrough (1:29)</strong></summary>

Find a route, download the area and log a climb in Airplane Mode. See how your Library updates when you reconnect.

https://github.com/user-attachments/assets/40a26306-f479-463b-b04c-14a2475c6f73

</details>

## Documentation

| Guide | What it covers |
| --- | --- |
| [Architecture and deployment](docs/architecture.md) | Data flow, offline storage, sync, releases and monitoring |
| [Database design and recovery](docs/database.md) | Relationships, indexes, imports and restore checks |
| [Security and privacy](docs/security-and-privacy.md) | Threat model, authentication and account deletion |
| [Clean code and automated testing](docs/quality-and-testing.md) | Code structure, test coverage and GitHub Actions |
| [Performance](docs/performance/README.md) | Map rendering, API response times and connection bursts |

## Run locally

The iPhone app uses the hosted API by default. You can also run the public catalogue locally without Firebase or Cloudinary credentials.

### Catalogue API

Use Node.js 24, npm 11 and a running MongoDB instance. Start at the repository root.

```sh
cd backend
npm ci
cp -n .env.example .env
```

Check that `MONGODB_URI` in `.env` points to a **development database**. The default is `mongodb://127.0.0.1:27017/kraxler`.

```sh
npm run seed
npm run dev
```

The seed creates or updates six area records and five routes. In a second terminal, check the connection and search the sample catalogue.

```sh
curl -fsS http://localhost:3000/ready
curl -fsS 'http://localhost:3000/api/v1/search?q=cuvier'
```

Expect `ready` and two areas, **Cuvier** and **Bas Cuvier**.

[Backend setup and API](backend/README.md) · [Postman walkthrough](postman/README.md)

### iPhone app

Use Xcode 27+ and an iOS 26+ simulator or iPhone.

1. Create `ios/Kraxler/Config/MapboxSecrets.xcconfig` with `MAPBOX_ACCESS_TOKEN = your_public_mapbox_token`.
2. Open `ios/Kraxler/Kraxler.xcodeproj`. Select the **Kraxler** scheme and a simulator.
3. Press **⌘R** to run. Sign in with email, Apple or Google.

The [iOS guide](ios/README.md) covers local API configuration, device signing and offline behaviour. The simulator tests use fixtures and can run without a personal map token or live account.

## Project context

Kraxler is a solo university capstone project.

**Use of AI tools** — AI assisted with architecture, implementation, debugging, refactoring, testing and documentation. The author made the implementation decisions and performed the final validations.

# SPEC.md – Fantasy Empires Wars API (Draft v0.1)

Backend for the Fantasy Empires Wars game. Scope for now: **Auth** and **Save/Load**. This is a study project:
correctness and learning matter more than scale.

## 1. Goals and non-goals

### Goals

- Practice the full JWT auth lifecycle: register, login, short-lived access token, rotating refresh token, logout,
  account deletion.
- Store and load game saves for logged-in users (up to 10 slots each).
- Keep the game playable **without** an account. The API is optional.
- Learn to build the backend with AI agents (code agent, test agent, reviewer) driven by GitHub Issues.

### Non-goals (v1)

- No multiplayer.
- No server-side validation of game state. The backend cannot verify a save and does not try to.
- No email sending: no verification mails, no password reset.
- No social login (Google, GitHub).
- No production-grade scaling, HA or monitoring.

### Planned later (not in v1, do not build yet)

- Leaderboard.
- Server-side AI turn logic. Open problem: the game logic lives in TypeScript. See open questions.
- A real admin UI (v1 has only a stub, see section 7).
- Email verification and password reset, GDPR data export, social login.

## 2. Architecture and assumptions

| Topic            | Decision                                                             |
|------------------|----------------------------------------------------------------------|
| Style            | Modular monolith, one deployable                                     |
| Language / build | Java 25 (LTS), Gradle                                                |
| Framework        | Spring Boot 4.2.x                                                    |
| Packages         | By feature: `auth`, `user`, `save`, `admin`, `common`                |
| Database         | PostgreSQL, schema managed by Flyway                                 |
| API              | REST, `/api/v1/...`, JSON, OpenAPI generated from code               |
| Errors           | RFC 9457 Problem Details (`application/problem+json`)                |
| Frontend         | React app on GitHub Pages (different origin, so CORS is required)    |
| Hosting          | Not decided. Run locally with `compose.yaml` first. See milestone M7 |

**Frontend contract:** the frontend owns the game-state schema. The backend stores the state as an opaque JSON document
plus `schemaVersion`, and never interprets it. The frontend migrates old saves on load.

**Frontend types:** TypeScript types for the API are generated from the OpenAPI document, so frontend and backend cannot
drift apart.

## 3. Auth

### 3.1 Model

- `users(id uuid, email unique, password_hash, role, created_at, last_active_at)`
- `refresh_tokens(id uuid, user_id, token_hash, family_id, expires_at, revoked_at, created_at)`
- Roles: `USER`, `ADMIN`.

### 3.2 Rules

- **Registration cap:** at most `app.registration.max-users` accounts (default **5**). When the cap is reached,
  registration is rejected. The cap is a configuration property so it can be raised or removed when the project goes
  public.
- Email is normalized (trimmed, lower-cased) and unique.
- Password: minimum 10 characters, hashed with a Spring Security `PasswordEncoder` (BCrypt or Argon2). Never logged,
  never returned.
- **Access token:** JWT, lifetime **15 minutes**, claims `sub` (user id), `roles`, `iat`, `exp`. Signed with a secret
  from an environment variable. The secret is never committed.
- **Refresh token:** opaque random value, only its hash is stored, default lifetime 7 days, **rotated on every use**.
  Re-using an already used refresh token revokes the whole token family (theft detection).
- Refresh token travels in the JSON body (not a cookie), because frontend and API are on different origins.
- **Brute-force protection:** a simple in-memory limit on failed logins per IP and email (default: 5 failures in 15
  minutes returns 429). Login failures never reveal whether the email exists.

### 3.3 Endpoints

| Method | Path                    | Auth          | Purpose                         |
|--------|-------------------------|---------------|---------------------------------|
| POST   | `/api/v1/auth/register` | none          | Create account                  |
| POST   | `/api/v1/auth/login`    | none          | Get access and refresh token    |
| POST   | `/api/v1/auth/refresh`  | refresh token | Rotate tokens                   |
| POST   | `/api/v1/auth/logout`   | refresh token | Revoke the refresh token        |
| GET    | `/api/v1/users/me`      | access token  | Current user                    |
| DELETE | `/api/v1/users/me`      | access token  | Delete account and all its data |

### 3.4 Acceptance criteria

Acceptance criteria are short, testable statements for each endpoint: what must happen in the success case **and** in
the important failure cases. They become the test cases and the checklist in each GitHub Issue.

**Register**

- Valid email and password: 201, user stored, password stored only as a hash.
- Same email again (any letter case): 409.
- Password shorter than 10 characters or invalid email: 400 with field errors.
- Registration cap reached: 403 with problem type `registration-closed`.

**Login**

- Correct credentials: 200 with `accessToken`, `refreshToken`, `expiresIn`.
- Wrong password and unknown email give the same 401 response.
- Sixth failed attempt inside the window: 429.
- Successful login updates `last_active_at`.

**Refresh**

- Valid refresh token: 200 with a new pair, old refresh token becomes unusable.
- Re-using an old refresh token: 401 and all tokens of that family are revoked.
- Expired or unknown token: 401.

**Logout**

- Valid refresh token: 204, token can no longer be used. Repeating the call stays 204 (idempotent).

**Me**

- Valid access token: 200 with id, email, role, createdAt.
- Missing, expired or tampered token: 401.

**Delete account**

- 204\. The user, their refresh tokens and all their saves are gone.
- The old access token is rejected afterwards, or at the latest after it expires (15 minutes). Document which one is
  implemented.

### 3.5 Inactive account cleanup

- A scheduled job runs daily and deletes accounts with `last_active_at` older than `app.cleanup.inactive-days` (default
  **90**), including their saves and tokens.
- `ADMIN` accounts are never deleted automatically.
- The job logs how many accounts it deleted (no emails in the log).
- No mail is sent, since v1 has no email.

## 4. Saves

### 4.1 Model

`saves(id uuid, owner_id, name, schema_version, meta jsonb, state jsonb, version bigint, created_at, updated_at)`

- `state`: the game state, opaque to the backend.
- `meta`: small summary sent by the client for the save list, e.g.
  `{ "turn": 12, "playerCount": 4, "mapSize": "medium" }`. The backend does not interpret it either, other than the size
  limit.
- `version`: used for optimistic locking.

### 4.2 Limits

- Max **10 saves per user**.
- Max request body **2 MB** (to be confirmed against a real save, see open questions).
- Name: 1 to 60 characters, unique per user.
- Request must contain `schemaVersion` (integer) and valid JSON for `state` and `meta`.

### 4.3 Endpoints (all require an access token)

| Method | Path                 | Purpose                                                                    |
|--------|----------------------|----------------------------------------------------------------------------|
| GET    | `/api/v1/saves`      | List own saves (id, name, schemaVersion, meta, updatedAt), without `state` |
| POST   | `/api/v1/saves`      | Create a save                                                              |
| GET    | `/api/v1/saves/{id}` | Load a save including `state`                                              |
| PUT    | `/api/v1/saves/{id}` | Overwrite a save, requires `If-Match: <version>`                           |
| DELETE | `/api/v1/saves/{id}` | Delete a save                                                              |

### 4.4 Acceptance criteria

**Create**

- Valid request: 201 with id, version 1.
- Name already used by this user: 409.
- Already 10 saves: 409 with problem type `save-limit-reached`.
- Body over 2 MB: 413. Invalid JSON or missing `schemaVersion`: 400.

**List**

- Returns only the caller’s saves, newest first, without `state`.

**Load**

- Own save: 200, `state` is byte-for-byte equivalent JSON to what was saved (round-trip).
- Save of another user: **404** (not 403, so existence is not revealed). Same for an unknown id.

**Overwrite**

- Matching `If-Match`: 200, version incremented, `updatedAt` changed.
- Stale `If-Match` (changed in another tab): 412, nothing overwritten.
- Missing `If-Match`: 428.
- Another user’s save: 404.

**Delete**

- Own save: 204, afterwards GET returns 404. Another user’s save: 404.

## 5. Cross-cutting

- **Errors:** all errors are Problem Details with a stable `type`, no stack traces, no internal messages.
- **CORS:** only configured frontend origins (GitHub Pages URL and `localhost` for development).
- **Security headers and HTTPS:** HTTPS is assumed in any deployed environment.
- **Secrets:** JWT secret, DB credentials and the admin bootstrap password come from environment variables only.
- **Logging:** no passwords, tokens or emails in logs.
- **Privacy:** account deletion (3.3) and inactivity cleanup (3.5) are part of v1. A data export is planned later.
- **Observability:** Actuator health endpoint only.

## 6. Testing, agents and definition of done

### Roles

| Agent              | May change                                                                  | Must not change   |
|--------------------|-----------------------------------------------------------------------------|-------------------|
| **Code agent**     | `src/main`, unit tests in `src/test`                                        | integration tests |
| **Test agent**     | integration tests (`*IT`, `@SpringBootTest` with Testcontainers PostgreSQL) | production code   |
| **Reviewer agent** | comments only                                                               | anything          |

If the test agent finds a bug, it reports it in the issue or PR instead of fixing production code.

### Test rules

- Every endpoint in sections 3 and 4 has integration tests for each acceptance criterion.
- Unit tests cover pure logic (token service, password rules, cleanup selection).
- Integration tests use a real PostgreSQL via Testcontainers, never an in-memory substitute.

### Definition of done (per issue)

- All acceptance criteria are covered by tests, and all tests pass in CI.
- OpenAPI document updated.
- `AGENTS.md` updated if a convention changed.
- Auth-related PRs get a human review before merge.
- Nobody pushes to `main`; everything goes through a pull request.

## 7. Admin stub

- An `ADMIN` user is created at startup from environment variables if none exists.
- `GET /api/v1/admin/stats` (role `ADMIN` only) returns `{ userCount, saveCount }`.
- Normal users get 403. No UI in v1.

## 8. Milestones (become GitHub Issues)

| ID    | Milestone                                                                                                        |
|-------|------------------------------------------------------------------------------------------------------------------|
| M0    | Skeleton: Spring Boot project, `compose.yaml` with Postgres, Flyway, health endpoint, CI running `./gradlew check` |
| M1    | Register and login (with registration cap and login limiter)                                                     |
| M2    | Refresh with rotation, logout, `/users/me`                                                                       |
| M3    | Account deletion and inactivity cleanup job                                                                      |
| M4    | Saves CRUD with limits, ownership and optimistic locking                                                         |
| M5    | Frontend integration: state serializer (Sets to arrays and back), login screen, save and load dialogs            |
| M6    | Admin stub                                                                                                       |
| M7    | Pick a free hosting option and deploy (optional)                                                                 |
| Later | Leaderboard, server-side AI turns, email flows                                                                   |

## 9. Open questions

1. **Hosting (M7):** free options change often and many sleep when idle or limit the free database. Decide when M0 to M4
   are done. Until then, local only.
2. **Save size:** measure a real serialized `GameState` for the biggest map size, then confirm or change the 2 MB limit.
3. **Server-side AI turns:** the game logic is TypeScript. Options: a Node service next to the API, porting the logic to
   Java, or running it only on the client. Needs a decision before work on it starts.
4. **Registration cap vs. invite code:** keep the plain cap of 5, or add an optional invite code so only people you
   invite can use the free slots.
5. **JWT signing:** a shared HMAC secret is simplest. An RSA key pair is closer to production and worth trying later for
   learning.
6. **Refresh token lifetime and cleanup period:** defaults 7 days and 90 days, adjust as you like.
7. **Access token after account deletion:** reject immediately (needs a lookup per request) or accept until expiry
   (simpler).

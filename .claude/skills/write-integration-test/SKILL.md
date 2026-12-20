---
name: write-integration-test
description: Procedure for writing integration tests (SpringBootTest with Testcontainers PostgreSQL) that cover the acceptance criteria of an endpoint in docs/SPEC.md. Use whenever integration tests are needed for auth, user or save endpoints.
---

# Write integration tests

Goal: one test per acceptance criterion in `docs/SPEC.md`, success and failure cases, run against a real PostgreSQL.

## 1. Collect the criteria

- Open the SPEC.md section for the endpoint and list every acceptance criterion as a checklist.
- Failure cases matter as much as success: 400, 401, 403, 404, 409, 412, 413, 428, 429, exactly as the spec states.

## 2. Test class layout

- File name ends with `IT`, for example `SaveControllerIT`, under `src/test/java/...` in the same feature package.
- `@SpringBootTest` plus `@Import(TestcontainersConfiguration.class)`. That class (in `src/test`, package
  `io.github.j8kin.fantasyempiresapi`) provides the PostgreSQL container via `@ServiceConnection`. Reuse it; do not
  start containers per test class.
- Follow the imports and style of existing `*IT` classes (for example `HealthEndpointIT`); Spring Boot 4 moved some
  test classes to new packages, so copy imports from working tests instead of guessing.
- HTTP calls: use what the project already uses (MockMvc by default). Test through the HTTP API like a real client; do
  not call services directly.
- No in-memory database. No mocking of the repository layer in integration tests.

## 3. Test data and isolation

- Every test creates what it needs and does not depend on other tests or their order.
- Create helpers in `src/test` for repeated setup:
    - `registerUser(email, password)`
    - `loginAndGetTokens(email, password)` returning access and refresh token
    - `createSave(token, name, body)`
- Clean the database between tests (for example truncate tables in `@BeforeEach`) or use unique emails per test.
- Registration is capped by a property; set `app.registration.max-users` explicitly in tests that depend on it.

## 4. Naming and structure

- Name tests after behavior: `register_withExistingEmail_returns409`, `anotherUsersSave_returns404`.
- Arrange, act, assert. Assert status code, the problem `type` for errors, and the important body fields.
- For security-relevant cases also assert what must **not** happen (for example the other user's save is unchanged).

## 5. Cases that are easy to forget

- Missing, expired, tampered token gives 401.
- Another user's resource gives 404, not 403.
- Round trip: what is saved is exactly what is loaded.
- Limits: the 10th save succeeds, the 11th gives 409; body over the size limit gives 413.
- Concurrency: stale `If-Match` gives 412 and leaves data unchanged.
- Refresh token rotation: the old token no longer works; reusing it revokes the family.
- Deleting an account removes the user's saves and tokens.

## 6. Rules

- Never modify production code (`src/main/**`) or Flyway migrations.
- Never weaken, skip or `@Disabled` a test to get a green build.
- Assert what the **spec** says, not whatever the code currently does.
- Never print or log tokens or passwords.

## 7. If a test fails because of a bug

Leave the test failing and report:

- Acceptance criterion (quoted from SPEC.md)
- Expected result
- Actual result
- How to reproduce

## 8. Finish

- Run `./gradlew check` (or `./gradlew integrationTest` while iterating).
- Report a coverage table: criterion, test name, status (passing / failing on purpose / not covered, with reason).

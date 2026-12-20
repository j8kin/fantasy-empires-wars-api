# AGENTS.md

Backend API for the Fantasy Empires Wars game (auth + save/load). Study project.
Source of truth for behavior: `docs/SPEC.md`. Read the relevant section before coding.

## Stack
Java 25, Gradle, Spring Boot 4.2.x, PostgreSQL, Flyway, Spring Security (JWT).
Package by feature under `io.github.j8kin.fantasyempiresapi`: `auth`, `user`, `save`, `admin`, `common`.

## Commands
- Build and all tests: `./gradlew check`
- Unit tests only: `./gradlew test`
- Integration tests only: `./gradlew integrationTest` (needs Docker)
- Run the app: `docker compose up -d`, then `./gradlew bootRun`
- Local database: `docker compose up -d`

## Conventions
- Constructor injection only. DTOs are Java records. No Lombok.
- Controllers are thin; logic lives in services.
- Errors are RFC 9457 Problem Details; never expose stack traces.
- DB changes only via new Flyway migrations. Never edit an existing migration.
- Never log passwords, tokens or emails.
- Game state is an opaque JSON blob; the backend never interprets it.

## Testing
- Unit tests: `*Test`, no Spring context.
- Integration tests: `*IT`, `@SpringBootTest` + Testcontainers PostgreSQL via `@Import(TestcontainersConfiguration.class)`. No in-memory DB.
- Every acceptance criterion in SPEC.md gets a test.

## Boundaries
- Never push to `main`; work on a branch and open a pull request.
- Never commit secrets; configuration comes from environment variables.
- Do not add dependencies, endpoints or features that are not in SPEC.md without asking.
- If something in SPEC.md is unclear or wrong, ask or comment instead of guessing.

## Definition of done
Tests pass (`./gradlew check`), OpenAPI updated, this file updated if a convention changed.
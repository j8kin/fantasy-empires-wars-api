# fantasy-empires-wars-api
BE API for [Fantasy Empires Wars game](https://github.com/j8kin/fantasy-empires-wars)

Spring Boot 4.2 / Java 25 / Gradle / PostgreSQL. Behavior is specified in [docs/SPEC.md](docs/SPEC.md);
rules for humans and AI agents are in [AGENTS.md](AGENTS.md).

## Run locally
```bash
docker compose up -d      # PostgreSQL on localhost:5432
./gradlew bootRun         # API on http://localhost:8080
curl localhost:8080/actuator/health
```

## Test
```bash
./gradlew test              # unit tests (*Test)
./gradlew integrationTest   # integration tests (*IT), needs Docker (Testcontainers)
./gradlew check             # both
```

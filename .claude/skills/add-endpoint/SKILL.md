---
name: add-endpoint
description: Step-by-step procedure for adding or changing a REST endpoint in this Spring Boot API (controller, DTOs, service, repository, migration, security, errors, unit tests). Use whenever a task adds or changes an /api/v1 endpoint.
---

# Add a REST endpoint

Follow these steps in order. The behavior comes from `docs/SPEC.md`; this file only describes *how* to build it here.

## 1. Read the contract

- Find the endpoint in SPEC.md (method, path, auth, request/response, limits).
- Copy its acceptance criteria into your plan. Every status code listed there must be produced by your code.

## 2. Place the code (package by feature)

```
io.github.j8kin.fantasyempiresapi.<feature>/
  <Feature>Controller.java     // HTTP only
  <Feature>Service.java        // logic, transactions
  <Feature>Repository.java     // Spring Data JPA
  <Feature>.java               // JPA entity
  dto/                         // request/response records
```

Features: `auth`, `user`, `save`, `admin`. Shared code goes in `common`.

## 3. DTOs

- Requests and responses are Java `record`s. Never expose entities.
- Validate input with Bean Validation (`@NotBlank`, `@Size`, `@Email`) and `@Valid` on the controller parameter.
- Never include password hashes, token hashes or internal ids you do not need in a response.

## 4. Controller

- Path starts with `/api/v1/`. Use the correct status code (201 on create with a `Location` header, 204 on delete).
- Keep it thin: map request to a service call, map the result to a response.
- Get the current user from the authenticated principal, never from a request field.

## 5. Service

- Constructor injection. `@Transactional` on methods that write.
- **Ownership:** load user-owned data with the owner in the query (for example `findByIdAndOwnerId`). If nothing is
  found, throw the same "not found" error as for a missing id, so the API answers **404** and never reveals that another
  user's data exists.
- Enforce limits from the spec in the service (for example max 10 saves per user, max users).

## 6. Persistence

- Schema changes only through a **new** Flyway migration `V<next>__<description>.sql`. Never edit an existing one.
- Check the highest existing version number before naming the file.
- Use optimistic locking (`@Version`) where the spec requires `If-Match` / 412.

## 7. Security

- Decide whether the route is public or authenticated and update the security configuration explicitly. Default is
  authenticated.
- Role-restricted routes (admin) are restricted in the security configuration, not only in the controller.

## 8. Errors

- Use RFC 9457 Problem Details (`ProblemDetail`) through the central exception handler. Add a new exception type plus a
  handler mapping instead of building responses in the controller.
- Use the stable problem `type` names from the spec (for example `registration-closed`, `save-limit-reached`).
- No stack traces and no internal messages in responses.

## 9. OpenAPI

- Make sure the endpoint shows up in the generated OpenAPI document with request, response and error shapes. Use the
  project's existing OpenAPI setup; do not add a new library without asking.

## 10. Unit tests (yours) and handover

- Unit-test pure logic in the service and helpers (`*Test`, no Spring context, Mockito for collaborators).
- Do **not** write integration tests (`*IT`). That is the test agent's job.
- Run `./gradlew check`.
- In your final report list the acceptance criteria that still need integration tests.

## Checklist before you finish

- [ ] Every acceptance criterion has a code path
- [ ] No entity leaks into a response
- [ ] Ownership checked via the query, 404 for foreign data
- [ ] New Flyway migration (if the schema changed), old ones untouched
- [ ] Security rules updated
- [ ] No passwords, tokens or emails logged
- [ ] No unrelated changes or new dependencies

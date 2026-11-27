# Community app: rough setup design

## Intent
A neighbourhood app for HackaTUM (charity project) to reduce loneliness: people find
communities near them, meet through events, help each other with skills and resources,
and start their own charity projects.

## Goals
- Rough monorepo that the team can start building features in right away.
- iOS app (Swift/SwiftUI) talking to a FastAPI backend with Postgres.
- Every box in the architecture diagram has a home in the code.

## Non-goals
- Finished features, production deployment, CI, Keycloak, Google login (later).
- Splitting the backend into separate services.

## Build order (cut from the bottom if time runs out)
1. login, create/join community, find nearby communities
2. events (create, join)
3. skill and resource sharing
4. chat
5. newsfeed

## Approaches
- **A. Monorepo, modular FastAPI monolith (chosen).** One deployable, a module per diagram box.
- B. Service per subsystem: more infrastructure than a hackathon needs.
- C. Two repos: harder to share the API contract and commit together.

## Layout
```
ios/                      SwiftUI app (Xcode project, features mirror diagram components)
backend/
  app/
    main.py
    core/                 config, db session, auth (Apple token check, own JWTs)
    modules/              communities, events, news, skills, resources, chat
                          (each: router.py, models.py, schemas.py)
  tests/
  pyproject.toml          managed with uv
db/migrations/            Flyway SQL files (V1__init.sql, ...)
docker-compose.yml        postgres (PostGIS image) + flyway + backend
docs/
```

## Decisions made together
- Monorepo; Sign in with Apple as the only login, backend issues its own JWTs.
- SwiftUI for iOS.
- Flyway for migrations (plain SQL).
- Apple developer account used later for signing, TestFlight and Sign in with Apple.

## My calls (override freely)
- Postgres with PostGIS, so "communities near me" is one geo query on coordinates and radius.
- SQLAlchemy models are written by hand to match the Flyway SQL (Flyway has no autogenerate).
- iOS API client generated from FastAPI's OpenAPI spec, later.
- Chat starts as polling, WebSockets only if there is time.
- Initial schema from the class diagram: user, community, membership, event, event_participant
  (organizer/participant), news, chat, message. Open questions in the diagram (impact, Stadtteile)
  stay out of the first migration.

## Left to the builder
Exact table columns, naming, Xcode project settings and bundle ID.

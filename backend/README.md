# ResQ Backend Service

Backend API, authentication, database models, and flood-risk inference endpoints for the ResQ disaster relief app.

## Planned Boundary with `mobile/`

Models in `mobile/lib/core/models/app_models.dart` define the client contract:
- `GET /api/risk` -> `FloodRiskInfo` (area, risk level `low` | `medium` | `high`, summary, updated timestamp)
- `GET /api/shelters` -> `ShelterInfo` list (live occupancy, coordinates, availability)
- `GET|POST /api/incidents` -> `IncidentItem` list & crowd-sourced reports
- `GET /api/alerts` -> `AlertNotice` broadcasts
- `POST /api/auth/*` -> user session & role claims

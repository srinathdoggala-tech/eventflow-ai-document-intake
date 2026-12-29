# API Authentication Review & Migration Path (IAM / JWT)

## Current State

Today `src/knowledgeflow/api/security.py` authenticates clients with static **API keys** sent in `X-API-Key`:

- **What is solid:** keys are long random tokens stored only as SHA-256 hashes, compared in constant time (`hmac.compare_digest`), scoped (`jobs:read`, `jobs:write`, `jobs:delete`), support optional `expires_at`, and allow zero-downtime rotation via multiple entries per `client_id`. Unauthenticated errors return one uniform `401` message.
- **Limitations before production scale:**
  1. Static credentials live longer than short-lived tokens if not rotated.
  2. Keys are loaded from the Lambda environment variable `KF_API_KEYS` (AWS caps total Lambda env vars at **4 KB**).
  3. Revoking a key requires restarting or redeploying the API Lambda.
  4. API keys do not support federation, OIDC discovery, or AWS-native SigV4 callers.

Because all auth checks live behind `api/security.py` and `authorised()` in `api/app.py`, migrating requires **zero changes** to `services/`, `processing/`, `worker/`, or `adapters/`.

---

## Option Comparison

| Criterion | Static API Keys (Current) | Option A: AWS IAM (SigV4) | Option B: JWT / OAuth2 (Cognito / OIDC) |
| --- | --- | --- | --- |
| Best fit | Local dev & early prototypes | Internal AWS services (Lambda, ECS, EC2) | External apps, partners, multi-tenant SaaS |
| Short-lived creds | Manual expiry (`--days`) | Yes (STS temporary credentials) | Yes (5–60 min access tokens) |
| Env-var 4 KB ceiling | Yes | Eliminated | Eliminated |
| Immediate revocation | Redeploy needed | Detach IAM policy / revoke session | Short TTL + OIDC revocation/blocklist |
| Enforcement point | FastAPI (`api/security.py`) | API Gateway HTTP API (`authorization_type = "AWS_IAM"`) | API Gateway HTTP API JWT authorizer |
| Caller complexity | Single header | AWS SigV4 signing (`botocore`/SDK) | Standard OAuth2 client-credentials flow |

---

## Recommended Path

- **Internal AWS consumers only → Option A (AWS IAM SigV4)** on API Gateway. Zero IdP cost, zero shared secrets, native CloudTrail audit trail.
- **External / cross-cloud consumers → Option B (JWT / OAuth2 via Amazon Cognito or OIDC)** on API Gateway. Standard `Authorization: Bearer <jwt>` client-credentials flow.

## Phased Zero-Downtime Migration Plan

### Phase 1 — Dual-Accept Behind `api/security.py`

1. Add a thin principal resolver returning the existing `Principal(client_id, scopes)` dataclass from either:
   - **IAM mode:** API Gateway HTTP API v2 passes `event.requestContext.authorizer.iam.userArn` / `roleId` (read via Mangum's `request.scope["aws.event"]`). Map ARN/role → `(client_id, scopes)` using a DynamoDB config item (`CONFIG#CLIENT#<arn>`) or SSM/Secrets Manager, **never** trusting client-supplied headers.
   - **JWT mode:** API Gateway HTTP API JWT authorizer validates signature, `iss`, `aud`, and `exp` *before* Lambda executes, forwarding claims in `event.requestContext.authorizer.jwt.claims`. Map a fixed claim (e.g., `client_id` or `sub`) and OAuth `scope` claim (e.g., `eventflow/jobs:read`, `eventflow/jobs:write`, `eventflow/jobs:delete`) to `Principal`.
2. Keep `X-API-Key` working temporarily on a feature toggle while migrating one consumer at a time.
3. Keep `GET /health/live` unauthenticated; keep `GET /health/ready` excluded from API Gateway routes.

### Phase 2 — Cut Over Clients & Enable Gateway Authorizer

1. Provision the API Gateway authorizer in `infra/terraform/modules/api_gateway/main.tf`:
   - **IAM:** set `authorization_type = "AWS_IAM"` on all `/v1/*` routes and grant each calling IAM role `execute-api:Invoke` scoped to its allowed routes/methods.
   - **JWT:** add `aws_apigatewayv2_authorizer` (`authorizer_type = "JWT"`, `identity_sources = ["$request.header.Authorization"]`, `jwt_configuration { issuer, audience }`) and attach `authorization_type = "JWT"` + `authorizer_id` on `/v1/*` routes.
2. Verify each consumer authenticates, receives `401` on missing/expired tokens, `403` on missing scopes, and `404` on cross-tenant job IDs.

### Phase 3 — Remove Static Keys from Production

1. Set `KF_API_KEYS = "[]"` (or disable API-key fallback when `KF_AUTH_MODE != "api_key"`).
2. Remove old key hashes and confirm CloudWatch API logs show zero fallback auth usage.
3. Keep `X-API-Key` **only** in `KF_ENVIRONMENT=local` for zero-setup Docker Compose demos if desired.

## Verification Checklist Before Production

- [ ] Missing, malformed, wrong-audience, and expired tokens return `401` with no secret/claim leakage
- [ ] Valid token lacking `jobs:write` or `jobs:delete` returns `403` (`INSUFFICIENT_SCOPE`)
- [ ] Client A token cannot read/retry/delete Client B jobs (`404`)
- [ ] Rate-limit counters in DynamoDB key off the verified `client_id` from the authorizer, never a request header
- [ ] Lambda `KF_API_KEYS` is empty or unused in production Terraform variables

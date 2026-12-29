# Dayfold — Application Architecture

The journal core uses a local-first, layered design. Presentation depends on application/domain services; services depend on repository and security abstractions; local storage and cloud providers implement those abstractions. Feature screens must never call SQL or provider SDKs directly.

## Boundaries

- **Presentation:** Flutter screens, routing, responsive layouts and state.
- **Application/domain:** journal use cases, vault rules, backup/sync orchestration.
- **Local data:** Drift repositories, migrations, local change log and encrypted files.
- **Security:** vault lifecycle, authenticated encryption, key derivation and secure storage.
- **Cloud adapters:** provider-specific object storage and change discovery.
- **Managed cloud:** optional Supabase adapter, activated only for paid managed-cloud users.

## Write path

1. Validate a journal command.
2. Encrypt private fields.
3. Persist the entry revision and immutable sync operation in one local transaction.
4. Update the interface from local committed state.
5. Queue cloud work asynchronously.

Network failure must never roll back a committed local entry.

## Cloud modes

- Local-only: no account, cloud SDK or network dependency.
- BYOC: direct provider connection, no Dayfold account or Supabase dependency.
- Managed: optional Supabase service after server-side entitlement verification.

## Guardrails

No plaintext journal content or vault key in cloud storage. No Supabase dependency in BYOC/local-only startup. No direct cloud SDK imports from feature screens. No silent conflict overwrite. Backup retention is independent from sync deletion.
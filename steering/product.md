---
inclusion: always
name: product
description: "Product overview: what Sampleco is, who uses it, launch scope, voice, the shared vocabulary, and the index of product spec shards. Always loaded; open the shard it points to for any rule."
---

# Product Overview — Sampleco

<!-- A fork rewrites this file for its product. Each section says in one line what goes there. Keep it short: it is
always loaded, so every line costs every request. Rules live in the shards, not here. -->

**Sampleco is the template's sample product: an organization signs up, invites its team, gives each member a role,
and receives notifications.** Replace this paragraph with two or three sentences on what your product does for whom.

## Actors

Who uses the product. Rights and limits live in the linked shard.

| Actor | Who | Spec |
|---|---|---|
| **Organization** | The client account. One account, many members | [organization and roles](product-specs/spec-organization-and-roles.md) |
| **Owner** | Whoever created the organization. One per organization | [Owner and admin](product-specs/spec-organization-and-roles.md#owner-and-admin) |
| **Admin** | The owner, or a member given the Admin role. Runs the organization day to day | [Owner and admin](product-specs/spec-organization-and-roles.md#owner-and-admin) |
| **Member** | An invited teammate with one role | [Roles](product-specs/spec-organization-and-roles.md#roles) |
| **Staff** | The product's operators; the admin console is not specified yet | — |

## Launch scope

What ships first: languages, payments, and currency once the product sells something. The backend reads the languages (`profile-policy.ts`).

| | At launch |
|---|---|
| **Languages** | English and 简体中文, chosen by each user for themselves (Settings → Profile & preferences) |
| **Payments** | Stripe |

## Voice

How the product speaks. The backend's error text follows it (`api-error-catalog.ts`).

Text a user reads, on a screen or in an email, error text included, is easy, welcoming and polite, never
confronting.

## Vocabulary

One term per concept, in code, UI copy and docs. The meaning here is a pointer; the rules are in the linked shard.
Add a row for every term your shards define.

| Term | Meaning | Spec |
|---|---|---|
| **Organization** | The client's account; owns everything its members produce | [organization](product-specs/spec-organization-and-roles.md#organization) |
| **Role** | A named set of per-feature access levels, capabilities and approval abilities. Each member has exactly one | [roles](product-specs/spec-organization-and-roles.md#roles) |
| **Feature** | A page or area a role grants *No access*, *View* or *Edit* | [roles](product-specs/spec-organization-and-roles.md#roles) |
| **Notification** | A message to one user about one item, on the Notifications page and by email | [notifications](product-specs/spec-notifications.md) |

## Spec shards

**`product-specs/spec-*.md` is the only source of truth; anything not in it is not decided.** Say
so rather than inferring a rule. Each rule lives in one shard and the others link to it. Each shard
ends with its open questions.

| Shard | Owns |
|---|---|
| [`spec-organization-and-roles.md`](product-specs/spec-organization-and-roles.md) | Organization account, owner and admin, ownership transfer, member accounts and removal, roles, feature access, capabilities, approval abilities, default roles |
| [`spec-notifications.md`](product-specs/spec-notifications.md) | Notifications page and bell, notification kinds, delivery channel, deep links |
| [`spec-app-shell.md`](product-specs/spec-app-shell.md) | Left navigation, header, mobile tab bar |
| [`spec-settings.md`](product-specs/spec-settings.md) | Account & Settings: profile, notifications, sign-in and security, organization pages, the member view and My access |

### Adding a shard

- One file per area, `product-specs/spec-<area>.md`, added to the table above.
- Front matter `inclusion: auto` with a `name` and a `description` that lists what the shard covers and ends with
  "Load for …": the description is what makes an agent open it.
- One rule in one shard; other shards link to it.
- End with `## Open questions`.

### By directory

`inclusion: auto` matches the request, not the open file, so working in one of these means the
shard applies whether or not the request names it.

| Editing | Load |
|---|---|
| `app/**`, `web/**` — any user-facing screen | `spec-app-shell.md` and `spec-organization-and-roles.md`, plus the shard that owns the screen |
| `admin-console/**` — staff tooling | Not specified yet. Ask before building |
| `backend/**` — schema, enums, auth rules | the shard owning that domain, since universal §3.5 makes the backend the owner of every shared enum |

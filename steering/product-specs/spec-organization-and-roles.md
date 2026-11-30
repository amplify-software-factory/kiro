---
inclusion: auto
name: spec-organization-and-roles
description: "Organization account, owner vs admin rights, ownership transfer, member accounts (invite, suspend, remove, change role), what happens to a removed member, roles with per-feature access and approval abilities, the default roles. Load for auth, permissions, team management or any role-gated screen."
---

# Spec — Organization and Roles

A core shard: the template backend implements it. A fork extends it as its features add pages, capabilities and
approvals, and keeps each rule here.

## Organization

- Signing up creates an **organization**. The person who signs up is its **owner**.
- Everything the members produce belongs to the organization, not to a person.
- An organization is *Active*, *Deactivated* or *Deleted*. Deactivating can be undone (reactivate); deleting cannot.

## Owner and admin

| | Owner | Admin |
|---|---|---|
| Who | The person who created the account. One per organization | The owner, or any member given the Admin role |
| Every feature, every setting | ✓ | ✓ |
| Renew or upgrade the plan, buy credits | ✓ | ✓ |
| **See or change billing info** (payment method, invoices, billing address) | ✓ **exclusive** | ✗ |
| Deactivate, reactivate or delete the organization | ✓ exclusive | ✗ |

**Ownership can be transferred.** Only the owner starts it, to an active member of the organization.
There is still exactly one owner, and billing info and the right to deactivate or delete move with ownership. The
former owner becomes an Admin.

## Members

Admins manage members in [Settings](spec-settings.md#organization) → Team members: a list with photo, name and email. The owner is
marked *Owner* and has no controls; every other member has a role dropdown, **Suspend** and **Remove**.
Your own row is marked *You* and has no controls either: no one changes their own role, suspends
or removes themselves (another admin or the owner does).

| Action | Rule |
|---|---|
| **Invite** | Full name, work email and role. The member gets an email invite to set their password; it can be resent while the member is *Invited* |
| **Suspend** | The member can no longer sign in to the organization; their data stays. **Unsuspend** gives access back |
| **Remove** | The member leaves the organization ([below](#removing-a-member)) |
| **Change role** | From the role dropdown. A member has exactly one role |

A membership is *Invited*, *Active*, *Suspended* or *Removed*.

### Removing a member

Their work stays; only their access goes.

1. **What they produced stays** where it is, owned by the organization. Their avatar is grayed out and labelled
   *Former member* everywhere it appears.
2. **The person's account is freed.** They are signed out, but can sign in again. Belonging to no
   organization, they see a screen to create their own or wait for an invitation, and any
   organization may invite their email. The same holds for everyone in an organization the owner
   deletes.

A fork whose features assign work (tasks, chats) adds here what happens to that work when its member is removed.

## Roles

**Every feature is something a role can be granted or denied.** A role (the UI's name for a group of
members) carries an access level per feature, a set of capabilities and a set of approval abilities; every member of
the role gets exactly that.

- **Only an admin manages roles:** create, rename, delete, set any access level on any feature, and move
  members between roles. The Admin role can never be deleted.
- **The product ships [default roles](#default-roles).** Admins edit them like any custom role.
- **Access per feature:** *No access* (hidden), *View* or *Edit*.
- **Features:** Billing & plans, Team & access. A new page joins this list when it is specified.
- **Capabilities:** *Buy credits*. A new act beyond feature access joins this list when it is specified.
- **Always on, not a role feature:** Notifications and the member's own settings (profile,
  notifications, sign-in & security, My access).
- **Approval abilities:** Manage members. A feature that needs a sign-off adds its ability here.

### Roles & access levels screen

In Settings → Roles & access levels (*Rename roles and define what each one can see, edit and
approve*):

- **The role list**, the Owner included. Each role has a name and a base level, a dropdown (Admin, Manager,
  Standard, Restricted). **New role** adds a custom one.
- **Per role:** the feature grid (No access, View, Edit), the capabilities and the approval abilities as checkboxes.

### Default roles

The Owner is above every role and is not listed. `E` Edit, `V` View, `—` No access.

| Feature | Admin | Manager | Viewer |
|---|---|---|---|
| Billing & plans | E | V | — |
| Team & access | E | V | — |
| Buy credits | ✓ | ✓ | — |

| Approves | Admin | Manager | Viewer |
|---|---|---|---|
| Manage members | ✓ | — | — |

Base levels: Admin is *Admin*, Manager is *Manager*, Viewer is *Restricted*.

## Open questions

- What does a role's base level (*Manager*, *Standard*, *Restricted*) control beyond the feature grid?
- Is a removed member recoverable?

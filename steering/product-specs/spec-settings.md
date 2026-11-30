---
inclusion: auto
name: spec-settings
description: "Account & Settings page, admin and member views: profile and preferences, notification toggles, sign-in and security (password, sessions), roles, team members, workspace setup, danger zone, My access. Load for the settings page, the password, signing out everywhere or deactivating the organization."
---

# Spec — Account & Settings

*Your own account, plus the organization settings you manage.* An admin sees both groups; a member sees a reduced
version ([member view](#member-view)).

## Layout

- **Left column:** the signed-in user's card (photo, name, role), then two groups.
- **My account:** Profile and preferences, Notifications, Sign-in and security, My access.
- **Organization:** Roles & access levels, Team members, Workspace setup, Danger zone.

## My account

### Profile and preferences

*How teammates see you, and how the app looks for you.*

| Field | Rule |
|---|---|
| Photo | Upload or remove |
| Full name | Editable |
| Email | Read-only: the email the user signs in with |
| Job title | Editable |
| Phone | Editable, with country code |
| Language | English or 简体中文 |
| Appearance | Light or dark |

### Notifications

*Only what needs you.* One on/off toggle per notification kind, and one delivery channel for all of them. The kinds
are samples a product replaces: [notifications](spec-notifications.md#notification-kinds).

### Sign-in and security

*Keep your own account safe.*

- **Password:** **Change password** asks for the current password, then a new one.
- **Sign out everywhere:** ends the user's sessions on every device.
- **Two-factor authentication**, when the password was last changed, and the list of active sessions are shown but
  not connected yet: the toggle explains that, and the other two stay empty.

## Organization

Admin only, apart from the read-only Team members page in the [member view](#member-view).

- **Roles & access levels** and **Team members**: [organization and roles](spec-organization-and-roles.md).
- **Workspace setup:** a card with the onboarding status (*Not started*, *In progress*, *Skipped*, *Completed*) and
  **Finish setup** or, once completed, **Review setup**. Onboarding has one step, the organization's name and
  website; a product replaces it with its own steps.

### Danger zone

*Owner only.*

- **Deactivate organization:** hides the organization from members until the owner reactivates it.
- **Delete organization:** permanently removes the organization and all its data.

## Member view

*Your own account and what your role can access.* What a member who is not an admin sees:

- **My account**, including **My access**, plus a read-only **Team members** page: name, avatar and role of every
  active member, never emails, invitations or controls. No other Organization page.
- The user card shows the member's role (*Manager*, *Viewer*).

### My access

*Your role is Viewer. Only an admin can change it.* Read-only.

- **Feature access:** each feature with this role's level as a badge (**View**, **Edit**).
- **What I can approve:** this role's approval abilities, such as *Manage members*.
- **Need more access? Ask the Admin.**

## Open questions

- *Ask the Admin* is text only. Should it name an admin, or open a request to one?
- Features at *No access*: hidden from My access, or listed as *No access*?
- Two-factor, password age and active sessions have no backend yet. Which comes first?

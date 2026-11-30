---
inclusion: auto
name: spec-notifications
description: "Notifications: the header bell, the page listing a user's notifications, read/unread state, the notification kinds and their settings toggles, delivery channel, and where each one deep-links. Load for notifications, the bell, unread counts, email or deep links."
---

# Spec — Notifications

A core shard: the template backend implements it. A fork replaces the sample kinds with its own.

**One page lists every notification the user has received, newest first.** Each shows whether it is
read, and clicking it opens the item it is about.

## Entry point

- The **bell** in the app header opens the Notifications page. It shows a dot or count when there
  are unread notifications.

## The list

| Element | Rule |
|---|---|
| **Order** | Newest first |
| **Status** | **Unread** or **Read**, visibly different |
| **Content** | What happened, what it concerns, and when |
| **Click** | Opens the target ([where a click goes](#where-a-click-goes)) and marks it read |

- A notification belongs to one user. Reading it does not mark it read for anyone else.

## Notification kinds

Each kind is an on/off toggle in Settings → [Notifications](spec-settings.md#notifications). A kind switched off creates nothing.

These five are **sample kinds**: they are the toggles the template backend stores (`NotificationPreferences`).
A fork renames or replaces them with the kinds its features create, here and in the backend together.

| Kind | When |
|---|---|
| **Approvals waiting for me** | A teammate delivered work that needs the user's sign-off |
| **Tasks assigned to me** | A teammate hands the user a piece of work |
| **My runs** | A long job the user started finishes or needs input |
| **New inquiries** | Someone outside the organization asks the user a question |
| **Weekly digest** | A Monday summary of the week |

- **Delivery channel**, one choice for every kind: *Email + In-app*, *Email only* or *In-app only*.
  **In-app** means this page and the bell.

## Where a click goes

Every notification carries its target, so the click lands on the exact item, not a section. Each kind's target is
the page of the item it is about; a fork writes the table when it writes its kinds.

- If the target no longer exists or the user lost access to it, the click explains that instead of
  opening an empty page.

## Open questions

- **Mobile push**: a delivery channel on the mobile app? Settings offer only email and in-app.
- **Bulk actions**: *Mark all as read*, mark one as unread, delete or archive?
- **Filters**: by read/unread, by kind?
- **Retention**: kept forever, or for a set period?
- **Page or panel**: a full page, a drop-down panel from the bell, or both?
- Does a notification read on the web show as read on mobile, and the reverse? (Assumed yes: read
  state belongs to the user, not the device.)

---
inclusion: auto
name: spec-app-shell
description: "App shell around every page: the left navigation groups and pages, the organization block, the header (history, title, theme, language, bell, avatar) and the mobile tab bar. Load for navigation, the header, routing or adding a page."
---

# Spec — App Shell

## Left navigation

| Group | Pages |
|---|---|
| Overview | Home: the product's first page, a placeholder until a product writes its own |

A product adds a group as one entry in the navigation list, with its pages in order, and its own shard for each page.

- Bottom of the navigation: the organization (avatar, name), which opens Settings, and **Log out**.

## Header

- Back/forward and the recent-pages history, then the page title.
- Language and theme toggles.
- The notification bell ([entry point](spec-notifications.md#entry-point)).
- The signed-in user's avatar and name, which open Settings →
  [Profile and preferences](spec-settings.md#profile-and-preferences).

## Mobile tab bar

On phones the left navigation is replaced by a bottom tab bar: **Home**, **Notifications**, **Settings**, and
**More**, which opens the whole navigation, the language and theme toggles and the organization block in a sheet.

## Open questions

- Home holds a placeholder card. What a product's home page shows is that product's decision.

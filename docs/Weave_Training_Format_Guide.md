---
title: EC Weave — Training Document Format Guide
audience: internal
description: Specification for how training documents are structured, formatted, and styled for the Weave documentation website.
version: 1.0
last_updated: 2026-11-28
---

# EC Weave — Training Document Format Guide

> **For:** Authors writing or updating EC Weave training documentation  
> **Purpose:** Define the format and conventions for all Weave training files so the documentation website can parse and render them consistently

---

## Overview

All EC Weave training documents are **Markdown files** stored in the `docs/` folder of the repository. The documentation website reads these files directly from the repository and renders them using the design system defined in this guide.

The site is structured as:
- A **sidebar with persona tabs** (End User / Admin) for navigation
- A **home view** with a card grid of all topics
- **Lesson pages** with breadcrumb, title, description, badges, and body content
- A **changelog section** at the bottom of each guide, with a link to the full `CHANGELOG.md`

---

## File Naming Convention

| Audience | Filename pattern | Example |
|---|---|---|
| End users | `Weave_End_User_*.md` | `Weave_End_User_Guide.md` |
| Admins | `Weave_Admin_*.md` | `Weave_Admin_Guide.md` |
| All audiences | `Weave_*.md` | `Weave_Quick_Start.md` |
| Internal / meta | `Weave_*_Format_Guide.md` | `Weave_Training_Format_Guide.md` |

---

## Frontmatter Schema

Every training document must begin with YAML frontmatter:

```yaml
---
title: EC Weave — [Document Title]
audience: end-user | admin | all | internal
description: One-sentence description shown in the site's document picker.
version: 2.0
last_updated: YYYY-MM-DD
sections:
  - id: getting-started
    label: Getting Started
  - id: sending-emails
    label: Sending Emails
---
```

| Field | Type | Required | Description |
|---|---|---|---|
| `title` | string | ✓ | Full document title including "EC Weave —" prefix |
| `audience` | enum | ✓ | `end-user`, `admin`, `all`, or `internal` |
| `description` | string | ✓ | One sentence shown in the navigation card |
| `version` | number | ✓ | Document version number |
| `last_updated` | date | ✓ | ISO date of last content update (YYYY-MM-DD) |
| `sections` | array | — | Navigation sections with `id` and `label` pairs |

---

## Document Structure

### Top-Level Structure

Every training document follows this layout order:

```
# Document Title

> **For:** [audience description]
> **Permission set required:** [permission set name]  (if applicable)

---

## Section 1 Heading

### Topic 1.1 Heading

Content...

### Topic 1.2 Heading

Content...

---

## What's New

[Changelog summary with link to full CHANGELOG.md]

---

*Footer links*
```

### Audience Badge Line

Each topic heading should have a badge line immediately below it indicating who the content is for and approximate time to complete (if applicable):

```markdown
### Topic Title

> `[End User]` `[5 min]`

Content...
```

| Badge | When to use |
|---|---|
| `[End User]` | Content for Salesforce end users who send emails |
| `[Admin]` | Content for Salesforce admins who build templates |
| `[Reference]` | Reference material (not step-by-step) |
| `[5 min]` / `[10 min]` / `[30 min]` | Estimated time to complete |

---

## Content Patterns

### Callouts

Use GitHub-flavored callout syntax. The site renders these as styled banners.

```markdown
> [!INFO]
> Informational note. Use for context, tips, or background knowledge.

> [!SUCCESS]
> Success confirmation. Use for "you are done when…" statements.

> [!WARNING]
> Warning. Use for caveats, limits, or things that can go wrong.

> [!DANGER]
> Destructive or irreversible action. Use sparingly.
```

**Rendered styles:**

| Callout | Background | Border | Icon |
|---|---|---|---|
| `[!INFO]` | `#eef2ff` | `#c7d7fa` | ℹ️ |
| `[!SUCCESS]` | `#ecfdf5` | `#a7f3d0` | ✅ |
| `[!WARNING]` | `#fffbeb` | `#fde68a` | ⚠️ |
| `[!DANGER]` | `#fef2f2` | `#fca5a5` | 🚫 |

---

### Steps

Use ordered lists for step-by-step instructions. The site renders these as numbered step cards.

```markdown
**Steps:**

1. **Step title in bold**  
   Explanation of this step. Explain what happens after the user takes the action.

2. **Second step title**  
   Explanation...

3. **Third step title**  
   Explanation...
```

Rules:
- Bold the step title on its own line
- Leave a blank line between steps for readability
- End every step sequence with a `[!SUCCESS]` callout stating when the user is done

---

### Tables

Use Markdown tables for comparisons, quick reference, and troubleshooting.

```markdown
| Column A | Column B | Column C |
|---|---|---|
| Row 1 value | Row 1 value | Row 1 value |
| Row 2 value | Row 2 value | Row 2 value |
```

**When to use tables vs. lists:**
- **Table** — comparisons between options, feature matrices, error message reference, field definitions
- **List** — things that happen in sequence, non-comparable items, brief tips

---

### Code Blocks

Use fenced code blocks with language identifiers.

````markdown
```apex
SfmcTemplatePublisher.PublishResult result =
    SfmcTemplatePublisher.publishTemplate(templateId);
```

```bash
sf project deploy start --source-dir force-app
```

```xml
<?xml version="1.0" encoding="UTF-8"?>
<QuickAction xmlns="...">
  ...
</QuickAction>
```

```json
{
  "recordId": "003xxxxxxxxxxxx"
}
```
````

---

### UI Labels and Keyboard Keys

- **UI labels** (button names, field labels, tab names): use `**bold**` inline or backtick for visual distinction
- **Keyboard keys**: use backtick inline code: `Enter`, `Ctrl+S`, `Tab`
- **Salesforce API names**: use backtick inline code: `Weave_Template_Config__c`, `{{Parent.Name}}`
- **Merge tags**: use backtick inline code: `` `{{Parent.Name}}` ``

---

### Merge Tag Formatting

Always use backtick inline code for merge tags and API names:

```markdown
Use `{{Parent.FirstName}}` to personalize the subject line.
```

---

## Color Palette (Design System)

The documentation website uses this color system. All colors are defined as CSS custom properties.

### Light Mode

| Token | Value | Usage |
|---|---|---|
| `--bg` | `#f8f9fc` | Page background |
| `--surface` | `#ffffff` | Card and panel background |
| `--surface2` | `#f1f4f9` | Secondary surface, code blocks, table headers |
| `--border` | `#e2e8f0` | Borders, dividers |
| `--fg` | `#1a202c` | Primary text |
| `--fg2` | `#4a5568` | Secondary text, body descriptions |
| `--fg3` | `#718096` | Tertiary text, placeholder text, section labels |
| `--accent` | `#2055d4` | Primary interactive elements, links, active states, step numbers |
| `--accent-bg` | `#eef2ff` | Info callout background, card icon background, active nav background |
| `--accent-border` | `#c7d7fa` | Info callout border |
| `--success` | `#0f7444` | Success text |
| `--success-bg` | `#ecfdf5` | Success callout background |
| `--warning` | `#92400e` | Warning text |
| `--warning-bg` | `#fffbeb` | Warning callout background |
| `--danger` | `#991b1b` | Danger/error text |
| `--danger-bg` | `#fef2f2` | Danger callout background |

### Dark Mode

| Token | Value |
|---|---|
| `--bg` | `#0f1117` |
| `--surface` | `#1a1d2e` |
| `--surface2` | `#242838` |
| `--border` | `#2d3348` |
| `--fg` | `#e2e8f0` |
| `--fg2` | `#a0aec0` |
| `--fg3` | `#718096` |
| `--accent` | `#79b5ff` |
| `--accent-bg` | `#1a2340` |
| `--accent-border` | `#2d4080` |
| `--success` | `#34d399` |
| `--success-bg` | `#0d2d1f` |
| `--warning` | `#fbbf24` |
| `--warning-bg` | `#2d1f00` |
| `--danger` | `#f87171` |
| `--danger-bg` | `#2d0f0f` |

---

## Typography

| Element | Font | Size | Weight |
|---|---|---|---|
| H1 — Document title | Space Grotesk | 32px | 700 |
| H2 — Section title | Space Grotesk | 11px all-caps | 700, letter-spacing 0.1em |
| H3 — Step / topic title | Space Grotesk | 15px | 600 |
| Body text | Inter | 15px | 400 |
| Body secondary | Inter | 14px | 400, `--fg2` color |
| Table header | Inter | 12px all-caps | 600, `--fg2` color, letter-spacing 0.04em |
| Table cell | Inter | 14px | 400 |
| Code / API names | Space Grotesk mono | 13px | — |
| Badge text | Inter | 12px | 500 |
| Nav section label | Inter | 10px all-caps | 700, letter-spacing 0.08em, `--fg3` |
| Nav item | Inter | 13px | 400 / 600 (active) |

---

## Page Layout

The documentation site uses a **sidebar + main panel** layout:

```
┌──────────────────┬──────────────────────────────────┐
│  SIDEBAR (280px) │  MAIN CONTENT (flex: 1)          │
│                  │                                   │
│  Logo            │  Home view:                       │
│  [End User|Admin]│  Hero heading + card grid         │
│                  │  — or —                           │
│  NAV SECTIONS    │  Lesson view:                     │
│  > Section A     │  Breadcrumb / Title / Desc /      │
│    - Item 1      │  Badges / Body content            │
│    - Item 2      │                                   │
│  > Section B     │                                   │
│    - Item 3      │                                   │
└──────────────────┴──────────────────────────────────┘
```

| Element | Specification |
|---|---|
| Sidebar width | 280px fixed |
| Main content max-width | 820px (lesson view: 720px) |
| Main content padding | 48px top/left, 24px+ right, 80px bottom |
| Body font size | 15px, line-height 1.6 |
| Card grid | `auto-fill, minmax(220px, 1fr)`, gap 14px |
| Step layout | `grid-template-columns: 32px 1fr`, gap 16px |
| Step number | 28px circle, `--accent` background, white text |

---

## Navigation Structure

Training documents map to navigation items using the section structure in frontmatter. The site parses each `##` heading as a section and each `###` heading as a nav item within that section.

```yaml
# Frontmatter
sections:
  - id: getting-started
    label: Getting Started
  - id: building-templates
    label: Building Templates
```

```markdown
## Getting Started        ← matches id: getting-started

### What is EC Weave?    ← nav item
### Before you begin     ← nav item

## Building Templates    ← matches id: building-templates

### Create a template    ← nav item
```

---

## Changelog Section

Every guide ends with a **What's New** section that:
1. Links to the full `CHANGELOG.md`
2. Shows the latest 3–5 release highlights inline
3. Groups by date in descending order

```markdown
## What's New

For the full release history, see [CHANGELOG.md](../CHANGELOG.md).

### Latest (YYYY-MM-DD)

- **Feature name** — brief description of what changed and why it matters to this audience

### YYYY-MM-DD

- **Feature name** — brief description

### Earlier Releases

- **Feature name** — brief description of significant earlier features
```

---

## Footer Links

Every training document ends with a one-line footer linking to related documents:

```markdown
---

*EC Weave by Evolving Consulting · [End User Guide](Weave_End_User_Guide.md) · [Admin Guide](Weave_Admin_Guide.md) · [Deployment Guide](Weave_Deployment_Guide.md)*
```

---

## Authoring Checklist

Before committing a new or updated training document:

- [ ] Frontmatter is complete (title, audience, description, version, last_updated)
- [ ] `last_updated` is set to today's date
- [ ] `version` is incremented if content changed significantly
- [ ] All callouts use `[!INFO]`, `[!SUCCESS]`, `[!WARNING]`, or `[!DANGER]`
- [ ] Steps use ordered lists with bold step titles
- [ ] Tables are used for comparisons, reference, and troubleshooting
- [ ] API names and merge tags are in backtick inline code
- [ ] A "What's New" section reflects the latest CHANGELOG.md entries
- [ ] Footer links are present
- [ ] File is in `docs/` and follows the naming convention

---

*EC Weave by Evolving Consulting · [End User Guide](Weave_End_User_Guide.md) · [Admin Guide](Weave_Admin_Guide.md)*

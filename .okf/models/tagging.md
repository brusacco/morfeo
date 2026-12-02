---
type: Model
title: Tagging
description: Polymorphic join record connecting tags to taggable content and preserving tag contexts
resource: app/models/tagging.rb
tags: [join, tagging, polymorphic, entries]
timestamp: 2026-12-02T00:00:00Z
---

# Overview

`Tagging` is the database join model used to associate a [Tag](tag.md) with polymorphic taggable content. The implementation belongs to both `tag` and `taggable` and is destroyed when its tag is removed.

# Storage and Context

Tagging records preserve the polymorphic target through `taggable_type` and `taggable_id`. A taggable entry can use separate contexts such as `tags` for body/content tagging and `title_tags` for title tagging.

# Main Relationships

- A tagging belongs to a [Tag](tag.md).
- A tagging belongs polymorphically to content such as [Entry](entry.md).
- [Entry](entry.md) uses the tagging joins to expose content tags and title tags.
- [Topic](topic.md) also relates to tags through its many-to-many topic/tag association.

# Operational Notes

`Tag` callbacks enqueue `Tags::TagEntriesJob` after create/update. Direct `Tag#entries` and `Tag#title_entries` associations provide a faster alternative to external search for recent, report-scoped entry queries.

---
type: Architecture
title: Development Guidelines
description: Durable Rails development conventions, operational workflow, and documentation ownership
tags: [rails, development, workflow, security]
timestamp: 2026-09-22T00:00:00Z
---

# Overview

Morfeo is a Rails news-monitoring and analytics platform. Detailed system knowledge belongs in this OKF bundle; repository instructions should remain a short routing layer that directs contributors here.

# Local Development

```bash
bin/dev

docker-compose up
```

`bin/dev` starts Rails and the Tailwind watcher. Docker Compose provides the Elasticsearch and Redis dependencies used by the application.

# Rails Conventions

## Services

Business logic belongs in service objects that inherit from `ApplicationService` and are invoked with `.call(...)`. Services return a result object with `success?` and either `data` or `error`; callers should handle failure explicitly.

## Controllers

- Keep controllers responsible for request handling and assigning view data.
- Put aggregate/report calculations in the appropriate dashboard or PDF service.
- Eager-load associations for collections rendered by views to avoid N+1 queries.
- Scope expensive dashboard work through the existing aggregators and caching layers.

## Topic Access

Topic-facing controllers authenticate users and use `TopicAuthorizable` after loading the topic:

```ruby
before_action :authenticate_user!
before_action :set_topic
before_action :authorize_topic_access!, only: [:show, :pdf]
```

Access requires an enabled topic and an assignment to the current user.

# Data and Background Work

- SQLite is used in development; MySQL is the production database.
- Redis backs caching and operational state.
- Scheduled rake tasks, defined in `config/schedule.rb`, perform most background processing.
- After an API deployment, run `scripts/social_api_smoke.sh` against the deployed host with `MOOPIO_EDITORIAL_API_TOKEN`. Fail or roll back when a Facebook/X collection or catalog exceeds the 2-second smoke budget or does not return 200.
- When modifying schedules, crawlers, reports, or cache keys, consult the corresponding architecture concept before changing code.

# Security and Operations

- Keep credentials exclusively in environment variables or Rails credentials; never commit them or paste them into documentation.
- Treat Twitter session cookies and third-party API tokens as secrets. Use the account-status and environment-verification rake tasks rather than logging token values.
- Validate user-controlled inputs, use parameterized Active Record queries, and preserve authorization checks on new topic endpoints.

# Documentation Ownership

## YARD and RDoc

Application, library, and configuration Ruby sources use YARD-compatible documentation blocks. Run `ruby scripts/document_ruby_yard.rb` for an idempotent baseline pass over declarations, then run `bundle exec yardoc` or `rake documentation:generate` to render HTML under `doc/yard`. The baseline pass covers files, classes, modules, constants, and method signatures; it does not replace domain-specific prose, which should describe real behavior, parameters, return values, cache keys, errors, and side effects.

Keep YARD tags next to public and protected methods when the signature or contract is not obvious. Prefer `@param`, `@option`, `@return`, `@raise`, and `@yield` to describe executable behavior rather than restating the method name.

## Mandatory change workflow

After every code or documentation change, before completing the task:

1. Update RDoc/YARD documentation after every code change. Document affected classes, modules, constants, methods, parameters, return values, exceptions, and side effects. Run `ruby scripts/document_ruby_yard.rb` as the baseline pass and `bundle exec yardoc` or `rake documentation:generate` before completing the task.
2. Identify the relevant OKF concept for the affected model, route, service contract, scheduled task, crawler, cache, report, API, or integration.
3. Update that concept with the new behavior, business rules, interfaces, response shapes, configuration, and operational implications.
4. Quote every YAML frontmatter scalar that contains `: ` or another YAML-significant character. Do not rely on scalar parsing for titles, descriptions, names, sources, or log-related values.
5. Add a concise material-change entry to `log.md` when the change affects architecture, data contracts, workflows, security, or behavior.
6. Keep `copilot-instructions.md` concise and link to the relevant OKF concept instead of duplicating implementation details.
7. Run `okf validate .okf` immediately after every frontmatter edit, then run `okf lint .okf` and resolve every warning introduced by the documentation update.

Documentation synchronization is not optional. A change is not complete until the relevant OKF content and `log.md` entry are updated and the bundle passes lint.

# Related

- [Models](models/) - Domain data structures
- [Business Rules](business_rules/) - Product and processing behavior
- [Caching Strategy](caching_strategy.md) - Cache architecture
- [Aggregator Services](aggregator_services.md) - Dashboard aggregation conventions
- [PDF Report Generation](pdf_report_generation.md) - Report generation behavior
- [Scheduled Tasks](scheduled_tasks.md) - Background schedule
- [Crawler Infrastructure](crawler_infrastructure.md) - Collection mechanisms
- [Twitter Account Management](twitter_account_management.md) - Twitter credential rotation

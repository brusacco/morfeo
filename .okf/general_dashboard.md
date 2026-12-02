---
type: Architecture
title: General Dashboard
description: Cross-channel executive dashboard combining Digital, Facebook, X/Twitter, and Instagram reporting
tags: [dashboards, analytics, reports, aggregation, social]
timestamp: 2026-12-02T00:00:00Z
---

# Overview

The General Dashboard is Morfeo's cross-channel executive report for a topic. It combines Digital articles, Facebook posts, X/Twitter posts, and Instagram posts into a single range-scoped view, an HTML dashboard, and a printable PDF.

# Request Flow

- `GeneralDashboardController#set_topic` resolves the topic and enforces `TopicAuthorizable` access.
- `GeneralDashboardController#show` accepts `start_date` and `end_date`, defaulting to `DAYS_RANGE` and now.
- `GeneralDashboardController#pdf` accepts `days_range`, resolves it to a start/end window, uses PDF caching, and renders through `GeneralDashboardPresenter`.
- The route is `GET /general_dashboards/:id` for the dashboard and `GET /general_dashboards/:id/pdf` for the PDF.

# Aggregation

`GeneralDashboardServices::AggregatorService` builds:

- executive summary
- channel performance
- temporal intelligence
- sentiment analysis
- reach analysis
- competitive analysis
- top and viral content
- word analysis
- publishing-time recommendations

The implementation combines relations from all four channels and writes a 30-minute snapshot at `general_dashboard:v9:topic:<topic_id>:payload:<start_date>:<end_date>`. Relations that should reflect the latest database rows are attached after the stable cache snapshot is read.

# Metric Semantics

- Digital, Facebook, and X/Twitter participate in the cross-channel baseline subject to each platform's available observations and estimate rules.
- Instagram contributes mention and interaction counts and provider-observed video views.
- Instagram video views are never presented as reach and are excluded from cross-channel reach totals and charts.
- Instagram engagement rate is unavailable because interactions cover all content while views apply only to videos.
- Instagram has no equivalent sentiment source and is excluded from weighted global sentiment and distribution calculations.
- Cross-channel engagement rate uses Digital, Facebook, and X/Twitter interactions aligned with the compatible reach denominator.

The full metric provenance and limitations are documented in [Views Estimation](business_rules/views_estimation.md) and [Metric Calibration Evidence 2026-09-26](business_rules/metric_calibration_evidence_2026_09_26.md).

# Presentation

- `GeneralDashboardPresenter` normalizes executive, channel, temporal, sentiment, reach, and content values for the PDF.
- The HTML view renders channel comparisons, temporal intelligence, sentiment, reach, top content, word analysis, and recommendations.
- The PDF supports the same cross-channel story while preserving channel-specific provenance and unavailable-data states.

# Related Concepts

- [Aggregator Services](aggregator_services.md)
- [Caching Strategy](caching_strategy.md)
- [Business Reporting](business_rules/reporting.md)
- [Digital Reports](digital_reports/index.md)
- [Facebook Reports](facebook_reports/index.md)
- [Twitter Reports](twitter_reports/index.md)
- [Instagram Reports](instagram_reports/index.md)

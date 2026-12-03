# frozen_string_literal: true
# File: Aggregator Service
#
# Defines the aggregator service implementation.
#

# GeneralDashboardServices provides application behavior for this part of Morfeo.
#
module GeneralDashboardServices
  # Professional aggregation service for CEO-level reporting
  # Combines data from all sources: Digital Media, Facebook, Twitter
  # Following best practices from PR Analytics research (2024-2025)
  class AggregatorService < ApplicationService
    attr_reader :topic, :start_date, :end_date

    # Performs initialize behavior.
    #
    # @param topic [Object] argument supplied to the operation.
    # @param start_date: DAYS_RANGE.days.ago.beginning_of_day [Object] argument supplied to the operation.
    # @param end_date: Time.zone.now.end_of_day [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def initialize(topic:, start_date: DAYS_RANGE.days.ago.beginning_of_day, end_date: Time.zone.now.end_of_day)
      @topic = topic
      @start_date = start_date
      @end_date = end_date
      @tag_names = @topic.tags.pluck(:name) # Cache tag names to avoid multiple pluck calls
    end

    # Performs call behavior.
    #
    # @return [Object] operation result.
    def call
      snapshot =
        fetch_cached_with_race_protection(cache_key, expires_in: 30.minutes) do
          build_dashboard_snapshot
        end

      attach_content_relations(snapshot)
    end

    private

    # Performs cache key behavior.
    #
    # @return [Object] operation result.
    def cache_key
      "general_dashboard:v9:topic:#{topic.id}:payload:#{start_date.to_date.iso8601}:#{end_date.to_date.iso8601}"
    end

    # Performs build dashboard snapshot behavior.
    #
    # @return [Object] operation result.
    def build_dashboard_snapshot
      {
        executive_summary: build_executive_summary,
        channel_performance: build_channel_performance,
        temporal_intelligence: build_temporal_intelligence_lightweight,
        sentiment_analysis: build_sentiment_analysis,
        reach_analysis: build_reach_analysis,
        competitive_analysis: build_competitive_analysis,
        top_content: build_top_content_snapshot,
        word_analysis: build_word_analysis_lightweight,
        recommendations: build_recommendations
      }
    end

    # Performs attach content relations behavior.
    #
    # @param snapshot [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def attach_content_relations(snapshot)
      snapshot.merge(
        top_content: snapshot.fetch(:top_content).merge(
          top_entries: top_digital_entries,
          top_facebook_posts: top_facebook_posts,
          top_tweets: top_tweets,
          top_instagram_posts: top_instagram_posts,
          viral_content: identify_viral_content
        )
      )
    end

    # ========================================
    # EXECUTIVE SUMMARY
    # ========================================
    # Performs build executive summary behavior.
    #
    # @return [Object] operation result.
    def build_executive_summary
      {
        total_mentions: total_mentions,
        total_interactions: total_interactions,
        total_reach: total_reach,
        total_reach_estimated: reach_estimated?,
        average_sentiment: average_sentiment,
        trend_velocity: overall_trend_velocity,
        share_of_voice: share_of_voice,
        engagement_rate: engagement_rate,
        period: {
          start: start_date,
          end: end_date,
          days: (end_date.to_date - start_date.to_date).to_i
        }
      }
    end

    # ========================================
    # CHANNEL PERFORMANCE
    # ========================================
    # Performs build channel performance behavior.
    #
    # @return [Object] operation result.
    def build_channel_performance
      {
        digital: {
          name: 'Medios Digitales',
          icon: 'fa-newspaper',
          color: 'indigo',
          mentions: digital_data[:count],
          interactions: digital_data[:interactions],
          reach: digital_data[:reach],
          reach_estimated: digital_data[:reach_estimated],
          engagement_rate: calculate_engagement_rate(digital_data[:interactions], digital_data[:reach]),
          sentiment: digital_sentiment,
          trend: digital_data[:trend],
          share: calculate_share(digital_data[:count], total_mentions)
        },
        facebook: {
          name: 'Facebook',
          icon: 'fa-facebook',
          color: 'blue',
          mentions: facebook_data[:count],
          interactions: facebook_data[:interactions],
          reach: facebook_data[:reach],
          reach_estimated: facebook_data[:reach_estimated],
          engagement_rate: calculate_engagement_rate(facebook_data[:interactions], facebook_data[:reach]),
          sentiment: facebook_sentiment,
          trend: facebook_data[:trend],
          share: calculate_share(facebook_data[:count], total_mentions)
        },
        twitter: {
          name: 'Twitter/X',
          icon: 'fa-twitter',
          color: 'sky',
          mentions: twitter_data[:count],
          interactions: twitter_data[:interactions],
          reach: twitter_data[:reach],
          reach_estimated: twitter_data[:reach_estimated],
          engagement_rate: calculate_engagement_rate(twitter_data[:interactions], twitter_data[:reach]),
          sentiment: twitter_sentiment,
          trend: twitter_data[:trend],
          share: calculate_share(twitter_data[:count], total_mentions)
        },
        instagram: {
          name: 'Instagram',
          icon: 'fa-brands fa-instagram',
          color: 'pink',
          mentions: instagram_data[:count],
          interactions: instagram_data[:interactions],
          views: instagram_data[:views],
          views_source: instagram_data[:views_source],
          engagement_rate: nil,
          sentiment: instagram_sentiment,
          trend: instagram_data[:trend],
          share: calculate_share(instagram_data[:count], total_mentions)
        }
      }
    end

    # ========================================
    # TEMPORAL INTELLIGENCE (Lightweight version)
    # ========================================
    # Performs build temporal intelligence lightweight behavior.
    #
    # @return [Object] operation result.
    def build_temporal_intelligence_lightweight
      {
        digital: nil, # Skip expensive calculations
        facebook: nil,
        twitter: nil,
        combined: {
          optimal_time: calculate_combined_optimal_time_simple,
          trend_velocity: overall_trend_velocity,
          engagement_velocity: overall_engagement_velocity,
          peak_hours: {},
          peak_days: {}
        }
      }
    end

    # Performs calculate combined optimal time simple behavior.
    #
    # @return [Object] operation result.
    def calculate_combined_optimal_time_simple
      nil
    end

    # ========================================
    # SENTIMENT ANALYSIS
    # ========================================
    # Performs build sentiment analysis behavior.
    #
    # @return [Object] operation result.
    def build_sentiment_analysis
      {
        overall: {
          score: average_sentiment,
          distribution: combined_sentiment_distribution,
          trend: sentiment_trend,
          confidence: overall_sentiment_confidence
        },
        by_channel: {
          digital: digital_sentiment_detail,
          facebook: facebook_sentiment_detail,
          twitter: twitter_sentiment_detail
        },
        alerts: detect_sentiment_alerts
      }
    end

    # ========================================
    # REACH ANALYSIS
    # ========================================
    # Performs build reach analysis behavior.
    #
    # @return [Object] operation result.
    def build_reach_analysis
      {
        total_reach: total_reach,
        by_channel: {
          digital: digital_data[:reach],
          facebook: facebook_data[:reach],
          twitter: twitter_data[:reach]
        },
        estimated_channels: {
          digital: digital_data[:reach_estimated],
          facebook: facebook_data[:reach_estimated],
          twitter: twitter_data[:reach_estimated]
        },
        sources_by_channel: {
          digital: digital_data[:reach_source],
          facebook: facebook_data[:reach_source],
          twitter: twitter_data[:reach_source]
        },
        total_reach_estimated: reach_estimated?,
        # estimated_impressions: total_impressions,  # REMOVED - Not defensible without tracking pixels
        unique_sources: unique_sources_count,
        geographic_distribution: geographic_distribution
      }
    end

    # ========================================
    # COMPETITIVE ANALYSIS
    # ========================================
    # Performs build competitive analysis behavior.
    #
    # @return [Object] operation result.
    def build_competitive_analysis
      {
        share_of_voice: share_of_voice,
        market_position: market_position,
        growth_rate: growth_rate,
        comparison: {
          this_topic: {
            mentions: total_mentions,
            interactions: total_interactions
          },
          all_topics: {
            mentions: all_topics_mentions,
            interactions: all_topics_interactions
          },
          percentages: {
            mentions_share: calculate_share(total_mentions, all_topics_mentions),
            interactions_share: calculate_share(total_interactions, all_topics_interactions)
          }
        }
      }
    end

    # ========================================
    # TOP CONTENT
    # ========================================
    # Performs build top content snapshot behavior.
    #
    # @return [Object] operation result.
    def build_top_content_snapshot
      {
        trending_topics: trending_topics
      }
    end

    # ========================================
    # WORD ANALYSIS (Lightweight version)
    # ========================================
    # Performs build word analysis lightweight behavior.
    #
    # @return [Object] operation result.
    def build_word_analysis_lightweight
      {
        top_words: [], # Skip expensive text processing
        top_bigrams: [],
        trending_terms: [],
        sentiment_words: {
          positive: topic.positive_words&.split(',') || [],
          negative: topic.negative_words&.split(',') || []
        }
      }
    end

    # ========================================
    # RECOMMENDATIONS (AI-powered insights)
    # ========================================
    # Performs build recommendations behavior.
    #
    # @return [Object] operation result.
    def build_recommendations
      {
        best_publishing_time: best_publishing_time_recommendation,
        best_channel: best_channel_recommendation,
        content_suggestions: content_suggestions,
        sentiment_actions: sentiment_action_items,
        growth_opportunities: growth_opportunities
      }
    end

    # ========================================
    # HELPER METHODS - DATA COLLECTION
    # ========================================

    # Performs digital data behavior.
    #
    # @return [Object] operation result.
    def digital_data
      @digital_data ||=
        begin
          entries = topic.report_entries(start_date, end_date)
          previous_entries = topic.report_entries(start_date - (end_date - start_date), start_date)
          current_stats = entries.distinct.reorder(nil).pluck(
            Arel.sql('COUNT(DISTINCT entries.id)'),
            Arel.sql('SUM(entries.total_count)')
          ).first || [0, 0]
          count = current_stats[0]
          interactions = current_stats[1] || 0

          # Reach estimation methodology:
          # Conservative 3x multiplier - assumes each interaction represents ~3 readers
          # This is defensible as a conservative estimate (much lower than typical 8-15x)
          # For precise reach, implement tracking pixels on news sites
          {
            count: count,
            interactions: interactions,
            reach: interactions * 3, # Conservative estimate
            reach_estimated: true,
            reach_source: :estimated,
            trend: calculate_trend(count, previous_entries.distinct.count)
          }
        end
    end

    # Performs facebook data behavior.
    #
    # @return [Object] operation result.
    def facebook_data
      @facebook_data ||=
        begin
          if @tag_names.empty?
            return {
              count: 0,
              interactions: 0,
              reach: 0,
              reach_estimated: true,
              reach_source: :estimated,
              trend: 0
            }
          end

          # Single combined query for all aggregations (more efficient)
          current_stats = FacebookEntry
                          .where(posted_at: start_date..end_date)
                          .tagged_with(@tag_names, any: true)
                          .pluck(
                            Arel.sql('COUNT(DISTINCT facebook_entries.id)'),
                            Arel.sql('SUM(reactions_total_count + comments_count + share_count)'),
                            Arel.sql('SUM(views_count)')
                          )
                          .first || [0, 0, 0]

          # Single query for previous period count
          previous_entries_count = FacebookEntry
                                   .where(posted_at: (start_date - (end_date - start_date))..start_date)
                                   .tagged_with(@tag_names, any: true)
                                   .count('DISTINCT facebook_entries.id')

          {
            count: current_stats[0],
            interactions: current_stats[1] || 0,
            reach: current_stats[2] || 0,
            reach_estimated: true,
            reach_source: :estimated,
            trend: calculate_trend(current_stats[0], previous_entries_count)
          }
        end
    end

    # Performs twitter data behavior.
    #
    # @return [Object] operation result.
    def twitter_data
      @twitter_data ||=
        begin
          if @tag_names.empty?
            return {
              count: 0,
              interactions: 0,
              reach: 0,
              reach_estimated: false,
              reach_source: :actual,
              trend: 0
            }
          end

          # Single combined query for all aggregations (more efficient)
          current_stats = TwitterPost
                          .where(posted_at: start_date..end_date)
                          .tagged_with(@tag_names, any: true)
                          .pluck(
                            Arel.sql('COUNT(DISTINCT twitter_posts.id)'),
                            Arel.sql('SUM(favorite_count + retweet_count + reply_count + quote_count)'),
                            Arel.sql('SUM(views_count)')
                          )
                          .first || [0, 0, 0]

          # Single query for previous period count
          previous_posts_count = TwitterPost
                                 .where(posted_at: (start_date - (end_date - start_date))..start_date)
                                 .tagged_with(@tag_names, any: true)
                                 .count('DISTINCT twitter_posts.id')

          posts_count = current_stats[0]
          interactions = current_stats[1] || 0
          views = current_stats[2] || 0

          # Reach estimation: Use actual views when available, otherwise conservative 10x multiplier
          # 10x is conservative estimate (industry typical is 15-30x for Twitter)
          reach = views > 0 ? views : interactions * 10

          {
            count: posts_count,
            interactions: interactions,
            reach: reach,
            reach_estimated: views.zero?,
            reach_source: views.zero? ? :fallback_estimate : :actual,
            trend: calculate_trend(posts_count, previous_posts_count)
          }
        end
    end

    # Performs instagram data behavior.
    #
    # @return [Object] operation result.
    def instagram_data
      @instagram_data ||=
        if @tag_names.empty?
          { count: 0, interactions: 0, views: nil, views_source: :unavailable, trend: 0 }
        else
          current_stats = InstagramPost
                          .where(posted_at: start_date..end_date)
                          .tagged_with(@tag_names, any: true)
                          .pluck(
                            Arel.sql('COUNT(DISTINCT instagram_posts.id)'),
                            Arel.sql('SUM(likes_count + comments_count)'),
                            Arel.sql('SUM(video_view_count)')
                          )
                          .first || [0, 0, 0]
          previous_posts_count = InstagramPost
                                 .where(posted_at: (start_date - (end_date - start_date))..start_date)
                                 .tagged_with(@tag_names, any: true)
                                 .count('DISTINCT instagram_posts.id')

          {
            count: current_stats[0],
            interactions: current_stats[1] || 0,
            views: current_stats[2],
            views_source: current_stats[2].nil? ? :unavailable : :actual,
            trend: calculate_trend(current_stats[0], previous_posts_count)
          }
        end
    end

    # Performs total mentions behavior.
    #
    # @return [Object] operation result.
    def total_mentions
      digital_data[:count] + facebook_data[:count] + twitter_data[:count] + instagram_data[:count]
    end

    # Performs total interactions behavior.
    #
    # @return [Object] operation result.
    def total_interactions
      digital_data[:interactions] + facebook_data[:interactions] + twitter_data[:interactions] + instagram_data[:interactions]
    end

    # Performs reach channel interactions behavior.
    #
    # @return [Object] operation result.
    def reach_channel_interactions
      digital_data[:interactions] + facebook_data[:interactions] + twitter_data[:interactions]
    end

    # Performs total reach behavior.
    #
    # @return [Object] operation result.
    def total_reach
      digital_data[:reach] + facebook_data[:reach] + twitter_data[:reach]
    end

    # Performs reach estimated? behavior.
    #
    # @return [Object] operation result.
    def reach_estimated?
      [digital_data, facebook_data, twitter_data].any? { |data| data[:reach_estimated] }
    end

    # REMOVED - Not a valid industry standard, cannot defend methodology
    # def total_impressions
    #   total_reach * 1.3 # This multiplier is arbitrary and not defensible
    # end

    # ========================================
    # SENTIMENT CALCULATIONS
    # ========================================

    # Performs average sentiment behavior.
    #
    # @return [Object] operation result.
    def average_sentiment
      # Weighted average across all channels
      digital_score = digital_sentiment[:average] * digital_data[:count]
      facebook_score = facebook_sentiment[:average] * facebook_data[:count]
      twitter_score = twitter_sentiment[:average] * twitter_data[:count]

      total = digital_data[:count] + facebook_data[:count] + twitter_data[:count]
      return 0 if total.zero?

      ((digital_score + facebook_score + twitter_score) / total).round(2)
    end

    # Performs digital sentiment behavior.
    #
    # @return [Object] operation result.
    def digital_sentiment
      @digital_sentiment ||=
        begin
          entries = topic.report_entries(start_date, end_date)

          # Single query with GROUP BY instead of 3 separate queries
          # Use reorder(nil) to remove ORDER BY clause before GROUP BY
          polarities = entries.reorder(nil).group(:polarity).count

          # Handle both string and integer polarity values
          positive = polarities['positive'] || polarities[1] || 0
          neutral = polarities['neutral'] || polarities[0] || 0
          negative = polarities['negative'] || polarities[2] || 0
          total = positive + neutral + negative

          {
            average: total.zero? ? 0 : ((positive - negative).to_f / total * 100).round(1),
            distribution: {
              positive: positive,
              neutral: neutral,
              negative: negative,
              positive_pct: total.zero? ? 0 : (positive.to_f / total * 100).round(1),
              neutral_pct: total.zero? ? 0 : (neutral.to_f / total * 100).round(1),
              negative_pct: total.zero? ? 0 : (negative.to_f / total * 100).round(1)
            }
          }
        end
    end

    # Performs facebook sentiment behavior.
    #
    # @return [Object] operation result.
    def facebook_sentiment
      @facebook_sentiment ||=
        begin
          summary = topic.facebook_sentiment_summary(start_time: start_date, end_time: end_date)
          if summary
            {
              average: summary[:average_sentiment],
              distribution: summary[:sentiment_distribution]
            }
          else
            { average: 0, distribution: {} }
          end
        end
    end

    # Performs twitter sentiment behavior.
    #
    # @return [Object] operation result.
    def twitter_sentiment
      # Twitter doesn't have sentiment yet, return neutral
      @twitter_sentiment ||= { average: 0, distribution: {} }
    end

    # Performs instagram sentiment behavior.
    #
    # @return [Object] operation result.
    def instagram_sentiment
      @instagram_sentiment ||= { average: 0, distribution: {} }
    end

    # Performs digital sentiment detail behavior.
    #
    # @return [Object] operation result.
    def digital_sentiment_detail
      digital_sentiment.merge(channel: 'digital')
    end

    # Performs facebook sentiment detail behavior.
    #
    # @return [Object] operation result.
    def facebook_sentiment_detail
      facebook_sentiment.merge(channel: 'facebook')
    end

    # Performs twitter sentiment detail behavior.
    #
    # @return [Object] operation result.
    def twitter_sentiment_detail
      twitter_sentiment.merge(channel: 'twitter')
    end

    # Performs instagram sentiment detail behavior.
    #
    # @return [Object] operation result.
    def instagram_sentiment_detail
      instagram_sentiment.merge(channel: 'instagram')
    end

    # Performs combined sentiment distribution behavior.
    #
    # @return [Object] operation result.
    def combined_sentiment_distribution
      dist = digital_sentiment[:distribution] || {}
      fb_dist = facebook_sentiment[:distribution] || {}

      {
        positive: (dist[:positive] || 0) + (fb_dist[:very_positive]&.[](:count) || 0) + (fb_dist[:positive]&.[](:count) || 0),
        neutral: (dist[:neutral] || 0) + (fb_dist[:neutral]&.[](:count) || 0),
        negative: (dist[:negative] || 0) + (fb_dist[:very_negative]&.[](:count) || 0) + (fb_dist[:negative]&.[](:count) || 0)
      }
    end

    # Performs sentiment trend behavior.
    #
    # @return [Object] operation result.
    def sentiment_trend
      current_sentiment = average_sentiment

      # Skip expensive previous period calculation for now
      # TODO: Optimize this with cached aggregates
      {
        current: current_sentiment,
        previous: 0,
        change: 0,
        direction: 'stable'
      }
    end

    # Performs overall sentiment confidence behavior.
    #
    # @return [Object] operation result.
    def overall_sentiment_confidence
      # Based on sample size
      total = total_mentions
      case total
      when 0...10 then 0.2
      when 10...50 then 0.5
      when 50...200 then 0.7
      when 200...1000 then 0.85
      else 0.95
      end
    end

    # Performs detect sentiment alerts behavior.
    #
    # @return [Object] operation result.
    def detect_sentiment_alerts
      alerts = []

      # Negative spike detection
      if average_sentiment < -30
        alerts << {
          type: 'crisis',
          severity: 'high',
          message: 'Sentimiento muy negativo detectado',
          recommendation: 'Revisar inmediatamente y preparar respuesta de crisis'
        }
      end

      # Rapid sentiment decline
      trend = sentiment_trend
      if trend[:change] < -20
        alerts << {
          type: 'warning',
          severity: 'medium',
          message: 'Rápida caída en el sentimiento',
          recommendation: 'Monitorear de cerca y considerar acción correctiva'
        }
      end

      # Highly positive trend
      if average_sentiment > 50 && trend[:direction] == 'improving'
        alerts << {
          type: 'opportunity',
          severity: 'low',
          message: 'Sentimiento muy positivo y en aumento',
          recommendation: 'Momento ideal para amplificar el mensaje'
        }
      end

      alerts
    end

    # ========================================
    # COMPETITIVE & MARKET ANALYSIS
    # ========================================

    # Performs share of voice behavior.
    #
    # @return [Object] operation result.
    def share_of_voice
      return 0 if all_topics_mentions.zero?

      (total_mentions.to_f / all_topics_mentions * 100).round(1)
    end

    # Performs all topics mentions behavior.
    #
    # @return [Object] operation result.
    def all_topics_mentions
      @all_topics_mentions ||=
        begin
          digital = Entry.enabled.where(published_at: start_date..end_date).count
          # Use count(:id) for social sources to avoid tagged_with issues
          facebook = FacebookEntry.where(posted_at: start_date..end_date).count(:id)
          twitter = TwitterPost.where(posted_at: start_date..end_date).count(:id)
          instagram = InstagramPost.where(posted_at: start_date..end_date).count(:id)
          digital + facebook + twitter + instagram
        end
    end

    # Performs all topics interactions behavior.
    #
    # @return [Object] operation result.
    def all_topics_interactions
      @all_topics_interactions ||=
        begin
          digital = Entry.enabled.where(published_at: start_date..end_date).sum(:total_count)
          facebook = FacebookEntry.where(posted_at: start_date..end_date).sum(Arel.sql('reactions_total_count + comments_count + share_count'))
          twitter = TwitterPost.where(posted_at: start_date..end_date).sum(Arel.sql('favorite_count + retweet_count + reply_count + quote_count'))
          instagram = InstagramPost.where(posted_at: start_date..end_date).sum(Arel.sql('likes_count + comments_count'))
          digital + facebook + twitter + instagram
        end
    end

    # Performs market position behavior.
    #
    # @return [Object] operation result.
    def market_position
      # PERFORMANCE FIX: Disabled expensive N+1 calculation
      # The original implementation created a new service instance for EVERY topic,
      # causing 300+ database queries and taking 10-15 seconds.
      #
      # TODO: Implement batch calculation if market position is needed:
      # - Use single queries to get mentions for all topics at once
      # - Group by topic_id and aggregate
      # - Rank based on aggregated results
      #
      # For now, return basic info without expensive ranking
      {
        rank: nil,
        total_topics: Topic.active.count,
        percentile: nil
      }
    end

    # Performs growth rate behavior.
    #
    # @return [Object] operation result.
    def growth_rate
      # Simplified growth calculation using trend velocities already calculated
      avg_trend = (digital_data[:trend] + facebook_data[:trend] + twitter_data[:trend] + instagram_data[:trend]) / 4.0
      avg_trend.round(1)
    end

    # ========================================
    # TEMPORAL INTELLIGENCE
    # ========================================

    # Performs calculate combined optimal time behavior.
    #
    # @return [Object] operation result.
    def calculate_combined_optimal_time
      digital_optimal = topic.optimal_publishing_time
      facebook_optimal = topic.facebook_optimal_publishing_time(start_time: start_date, end_time: end_date)
      twitter_optimal = topic.twitter_optimal_publishing_time(start_time: start_date, end_time: end_date)
      instagram_optimal = topic.instagram_optimal_publishing_time(start_time: start_date, end_time: end_date)

      # Weight by engagement
      [digital_optimal, facebook_optimal, twitter_optimal, instagram_optimal].compact.max_by do |opt|
        opt[:avg_engagement]
      end
    end

    # Performs combined peak hours behavior.
    #
    # @return [Object] operation result.
    def combined_peak_hours
      # Aggregate peak hours across all channels
      digital_peaks = topic.peak_publishing_times_by_hour
      facebook_peaks = topic.facebook_peak_publishing_times_by_hour(start_time: start_date, end_time: end_date)
      twitter_peaks = topic.twitter_peak_publishing_times_by_hour(start_time: start_date, end_time: end_date)
      instagram_peaks = topic.instagram_peak_publishing_times_by_hour(start_time: start_date, end_time: end_date)

      combined = {}
      [digital_peaks, facebook_peaks, twitter_peaks, instagram_peaks].each do |peaks|
        peaks.each do |hour, data|
          combined[hour] ||= { avg_engagement: 0, entry_count: 0 }
          combined[hour][:avg_engagement] += data[:avg_engagement]
          combined[hour][:entry_count] += data[:entry_count]
        end
      end

      combined.sort_by { |_hour, data| -data[:avg_engagement] }
              .first(3).to_h
    end

    # Performs combined peak days behavior.
    #
    # @return [Object] operation result.
    def combined_peak_days
      # Aggregate peak days across all channels
      digital_peaks = topic.peak_publishing_times_by_day
      facebook_peaks = topic.facebook_peak_publishing_times_by_day(start_time: start_date, end_time: end_date)
      twitter_peaks = topic.twitter_peak_publishing_times_by_day(start_time: start_date, end_time: end_date)
      instagram_peaks = topic.instagram_peak_publishing_times_by_day(start_time: start_date, end_time: end_date)

      combined = {}
      [digital_peaks, facebook_peaks, twitter_peaks, instagram_peaks].each do |peaks|
        peaks.each do |day, data|
          combined[day] ||= { avg_engagement: 0, entry_count: 0 }
          combined[day][:avg_engagement] += data[:avg_engagement]
          combined[day][:entry_count] += data[:entry_count]
        end
      end

      combined.sort_by { |_day, data| -data[:avg_engagement] }
              .first(3).to_h
    end

    # Performs overall trend velocity behavior.
    #
    # @return [Object] operation result.
    def overall_trend_velocity
      digital_trend =
        begin
          topic.trend_velocity[:velocity_percent]
        rescue StandardError
          0
        end
      facebook_trend =
        begin
          topic.facebook_trend_velocity(start_time: start_date, end_time: end_date)[:velocity_percent]
        rescue StandardError
          0
        end
      twitter_trend =
        begin
          topic.twitter_trend_velocity(start_time: start_date, end_time: end_date)[:velocity_percent]
        rescue StandardError
          0
        end
      instagram_trend =
        begin
          topic.instagram_trend_velocity(start_time: start_date, end_time: end_date)[:velocity_percent]
        rescue StandardError
          0
        end

      avg = ((digital_trend + facebook_trend + twitter_trend + instagram_trend) / 4.0).round(1)

      {
        velocity_percent: avg,
        direction: if avg > 0
                     'up'
                   else
                     (avg < 0 ? 'down' : 'stable')
                   end,
        trend: if avg > 10
                 'creciendo'
               else
                 (avg < -10 ? 'decreciendo' : 'estable')
               end
      }
    end

    # Performs overall engagement velocity behavior.
    #
    # @return [Object] operation result.
    def overall_engagement_velocity
      digital_eng =
        begin
          topic.engagement_velocity[:velocity_percent]
        rescue StandardError
          0
        end
      facebook_eng =
        begin
          topic.facebook_engagement_velocity(start_time: start_date, end_time: end_date)[:velocity_percent]
        rescue StandardError
          0
        end
      twitter_eng =
        begin
          topic.twitter_engagement_velocity(start_time: start_date, end_time: end_date)[:velocity_percent]
        rescue StandardError
          0
        end
      instagram_eng =
        begin
          topic.instagram_engagement_velocity(start_time: start_date, end_time: end_date)[:velocity_percent]
        rescue StandardError
          0
        end

      avg = ((digital_eng + facebook_eng + twitter_eng + instagram_eng) / 4.0).round(1)

      {
        velocity_percent: avg,
        direction: if avg > 0
                     'up'
                   else
                     (avg < 0 ? 'down' : 'stable')
                   end,
        trend: if avg > 15
                 'alto'
               else
                 (avg < -15 ? 'bajo' : 'moderado')
               end
      }
    end

    # ========================================
    # CONTENT ANALYSIS
    # ========================================

    # Performs top digital entries behavior.
    #
    # @return [Object] operation result.
    def top_digital_entries
      topic.report_entries(start_date, end_date)
           .order(total_count: :desc)
           .limit(5)
           .includes(:site) # Eager load to avoid N+1
    end

    # Performs top facebook posts behavior.
    #
    # @return [Object] operation result.
    def top_facebook_posts
      return FacebookEntry.none if @tag_names.empty?

      FacebookEntry.where(posted_at: start_date..end_date)
                   .tagged_with(@tag_names, any: true)
                   .order(Arel.sql('reactions_total_count + comments_count + share_count DESC'))
                   .limit(5)
                   .includes(:page) # Eager load to avoid N+1
    end

    # Performs top tweets behavior.
    #
    # @return [Object] operation result.
    def top_tweets
      return TwitterPost.none if @tag_names.empty?

      TwitterPost.where(posted_at: start_date..end_date)
                 .tagged_with(@tag_names, any: true)
                 .order(Arel.sql('favorite_count + retweet_count + reply_count + quote_count DESC'))
                 .limit(5)
                 .includes(:twitter_profile) # Eager load to avoid N+1
    end

    # Performs top instagram posts behavior.
    #
    # @return [Object] operation result.
    def top_instagram_posts
      return InstagramPost.none if @tag_names.empty?

      InstagramPost.where(posted_at: start_date..end_date)
                   .tagged_with(@tag_names, any: true)
                   .order(Arel.sql('likes_count + comments_count DESC'))
                   .limit(5)
                   .includes(:instagram_profile)
    end

    # Performs identify viral content behavior.
    #
    # @return [Object] operation result.
    def identify_viral_content
      # Content with exceptionally high engagement
      {
        digital: identify_viral_digital,
        facebook: identify_viral_facebook,
        twitter: identify_viral_twitter,
        instagram: identify_viral_instagram
      }
    end

    # Performs identify viral instagram behavior.
    #
    # @return [Object] operation result.
    def identify_viral_instagram
      return [] if instagram_data[:count].zero?

      avg_engagement = instagram_data[:interactions] / Float(instagram_data[:count])
      threshold = avg_engagement * 5

      top_instagram_posts.select { |post| post.total_interactions > threshold }
    end

    # Performs identify viral digital behavior.
    #
    # @return [Object] operation result.
    def identify_viral_digital
      return [] if digital_data[:count].zero?

      avg_engagement = digital_data[:interactions] / digital_data[:count].to_f
      threshold = avg_engagement * 5

      top_digital_entries.select { |e| e.total_count > threshold }
    end

    # Performs identify viral facebook behavior.
    #
    # @return [Object] operation result.
    def identify_viral_facebook
      return [] if facebook_data[:count].zero?

      avg_engagement = facebook_data[:interactions] / facebook_data[:count].to_f
      threshold = avg_engagement * 5

      top_facebook_posts.select do |p|
        (p.reactions_total_count + p.comments_count + p.share_count) > threshold
      end
    end

    # Performs identify viral twitter behavior.
    #
    # @return [Object] operation result.
    def identify_viral_twitter
      return [] if twitter_data[:count].zero?

      avg_engagement = twitter_data[:interactions] / twitter_data[:count].to_f
      threshold = avg_engagement * 5

      top_tweets.select { |t| t.total_interactions > threshold }
    end

    # Performs trending topics behavior.
    #
    # @return [Object] operation result.
    def trending_topics
      # Get tag distribution
      topic.tags.pluck(:name)
    end

    # Performs combined word occurrences behavior.
    #
    # @return [Object] operation result.
    def combined_word_occurrences
      combined_text_occurrences[:word_occurrences]
    end

    # Performs combined bigram occurrences behavior.
    #
    # @return [Object] operation result.
    def combined_bigram_occurrences
      combined_text_occurrences[:bigram_occurrences]
    end

    # Performs combined text occurrences behavior.
    #
    # @return [Object] operation result.
    def combined_text_occurrences
      @combined_text_occurrences ||=
        begin
          digital_text = topic.report_entries(start_date, end_date).text_occurrences(word_limit: 50, bigram_limit: 50)
          facebook_text = FacebookEntry.text_occurrences(
            FacebookEntry.for_topic(topic, start_time: start_date, end_time: end_date, tag_names: @tag_names),
            word_limit: 50,
            bigram_limit: 50
          )
          twitter_text = TwitterPost.text_occurrences(
            TwitterPost.for_topic(topic, start_time: start_date, end_time: end_date, tag_names: @tag_names),
            word_limit: 50,
            bigram_limit: 50
          )

          {
            word_occurrences: merge_word_occurrences(
              [
                digital_text[:word_occurrences],
                facebook_text[:word_occurrences],
                twitter_text[:word_occurrences]
              ]
            ),
            bigram_occurrences: merge_word_occurrences(
              [
                digital_text[:bigram_occurrences],
                facebook_text[:bigram_occurrences],
                twitter_text[:bigram_occurrences]
              ]
            )
          }
        end
    end

    # Performs trending terms behavior.
    #
    # @return [Object] operation result.
    def trending_terms
      # Words that appeared significantly more in recent period
      current_words = combined_word_occurrences.first(20).to_h

      # Compare with previous period
      previous_service = self.class.new(
        topic: topic,
        start_date: start_date - (end_date - start_date),
        end_date: start_date
      )

      begin
        previous_words = previous_service.send(:combined_word_occurrences).to_h

        trending =
          current_words.select do |word, count|
            prev_count = previous_words[word] || 0
            count > prev_count * 1.5 # 50% increase
          end

        trending.sort_by { |_word, count| -count }
                .first(10)
      rescue StandardError
        current_words.first(10)
      end
    end

    # ========================================
    # RECOMMENDATIONS
    # ========================================

    # Performs best publishing time recommendation behavior.
    #
    # @return [Object] operation result.
    def best_publishing_time_recommendation
      optimal = calculate_combined_optimal_time
      unless optimal
        return {
          recommendation: 'No hay datos suficientes para recomendar un horario de publicación.',
          reasoning: 'Se requieren datos de engagement por día y hora para generar esta recomendación.'
        }
      end

      avg_engagement = optimal[:avg_engagement] || 0

      {
        recommendation: optimal[:recommendation],
        reasoning: "Basado en análisis de engagement promedio más alto (#{avg_engagement.round(1)}) en #{optimal[:day]} a las #{optimal[:hour]}:00"
      }
    end

    # Performs best channel recommendation behavior.
    #
    # @return [Object] operation result.
    def best_channel_recommendation
      channels = build_channel_performance
      best = channels.max_by { |_key, data| data[:engagement_rate] || 0 }

      {
        channel: best[1][:name],
        reasoning: "#{best[1][:name]} tiene la tasa de engagement más alta (#{best[1][:engagement_rate]}%)"
      }
    end

    # Performs content suggestions behavior.
    #
    # @return [Object] operation result.
    def content_suggestions
      suggestions = []

      # Based on viral content
      if identify_viral_content.values.any?(&:any?)
        suggestions << {
          type: 'content_type',
          suggestion: 'Crear más contenido similar al que ha generado mayor engagement',
          priority: 'high'
        }
      end

      # Based on sentiment
      if average_sentiment < 0
        suggestions << {
          type: 'sentiment',
          suggestion: 'Incorporar mensajes más positivos y soluciones en el contenido',
          priority: 'high'
        }
      end

      # Based on trending terms
      if trending_terms.any?
        top_term = trending_terms.first[0]
        suggestions << {
          type: 'trending',
          suggestion: "Aprovechar la tendencia de '#{top_term}' en futuras publicaciones",
          priority: 'medium'
        }
      end

      suggestions
    end

    # Performs sentiment action items behavior.
    #
    # @return [Object] operation result.
    def sentiment_action_items
      actions = []
      alerts = detect_sentiment_alerts

      alerts.each do |alert|
        actions << { action: alert[:recommendation], priority: alert[:severity], reason: alert[:message] }
      end

      actions
    end

    # Performs growth opportunities behavior.
    #
    # @return [Object] operation result.
    def growth_opportunities
      opportunities = []

      # Underperforming channels
      channels = build_channel_performance
      engagement_rates = channels.values.map { |c| c[:engagement_rate] }
                                 .compact
      return opportunities if engagement_rates.empty?

      avg_engagement = engagement_rates.sum / engagement_rates.size.to_f

      channels.each do |_key, data|
        next unless data[:engagement_rate] && data[:engagement_rate] < avg_engagement * 0.7

        opportunities << {
          area: data[:name],
          current: "#{data[:engagement_rate]}% engagement",
          potential: "Objetivo: #{avg_engagement.round(1)}% engagement",
          suggestion: "Optimizar estrategia en #{data[:name]}"
        }
      end

      # Low share of voice
      if share_of_voice < 20
        opportunities << {
          area: 'Share of Voice',
          current: "#{share_of_voice}%",
          potential: 'Objetivo: 25-30%',
          suggestion: 'Aumentar frecuencia y visibilidad de publicaciones'
        }
      end

      opportunities
    end

    # ========================================
    # UTILITY METHODS
    # ========================================

    # Performs calculate trend behavior.
    #
    # @param current [Object] argument supplied to the operation.
    # @param previous [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def calculate_trend(current, previous)
      return 0 if previous.zero?

      ((current - previous).to_f / previous * 100).round(1)
    end

    # Performs calculate share behavior.
    #
    # @param part [Object] argument supplied to the operation.
    # @param whole [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def calculate_share(part, whole)
      return 0 if whole.zero?

      (part.to_f / whole * 100).round(1)
    end

    # Performs calculate engagement rate behavior.
    #
    # @param interactions [Object] argument supplied to the operation.
    # @param reach [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def calculate_engagement_rate(interactions, reach)
      return 0 if reach.zero?

      (interactions.to_f / reach * 100).round(2)
    end

    # Performs engagement rate behavior.
    #
    # @return [Object] operation result.
    def engagement_rate
      calculate_engagement_rate(reach_channel_interactions, total_reach)
    end

    # Performs unique sources count behavior.
    #
    # @return [Object] operation result.
    def unique_sources_count
      # Optimized counting with DISTINCT at database level
      return 0 if @tag_names.empty?

      digital_sources = topic.report_entries(start_date, end_date).joins(:site).distinct.count('DISTINCT sites.id')

      facebook_sources = FacebookEntry.where(posted_at: start_date..end_date)
                                      .tagged_with(@tag_names, any: true)
                                      .joins(:page)
                                      .count('DISTINCT pages.id')

      twitter_sources = TwitterPost.where(posted_at: start_date..end_date)
                                   .tagged_with(@tag_names, any: true)
                                   .joins(:twitter_profile)
                                   .count('DISTINCT twitter_profiles.id')

      digital_sources + facebook_sources + twitter_sources
    end

    # Performs geographic distribution behavior.
    #
    # @return [Object] operation result.
    def geographic_distribution
      # Placeholder - would need geographic data
      {}
    end

    # Performs merge word occurrences behavior.
    #
    # @param word_arrays [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def merge_word_occurrences(word_arrays)
      combined = Hash.new(0)
      word_arrays.each do |words|
        words.each do |word, count|
          combined[word] += count
        end
      end
      combined.sort_by { |_word, count| -count }
              .first(100)
    end
  end
end

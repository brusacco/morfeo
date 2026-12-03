# frozen_string_literal: true
# File: Aggregator Service
#
# Defines the aggregator service implementation.
#

# FacebookDashboardServices provides application behavior for this part of Morfeo.
#
module FacebookDashboardServices
  # Service for aggregating Facebook dashboard data
  # Handles data loading, caching, and calculations for Facebook topic dashboards
  #
  # @example
  #   data = FacebookDashboardServices::AggregatorService.call(topic: @topic, top_posts_limit: 20)
  #   data[:facebook_data][:total_posts]  # => Total Facebook posts count
  #   data[:sentiment_analysis]           # => Sentiment analysis data
  class AggregatorService < ApplicationService
    # Cache expiration time for dashboard data
    CACHE_EXPIRATION = 30.minutes

    # Performs initialize behavior.
    #
    # @param topic [Object] argument supplied to the operation.
    # @param top_posts_limit: 20 [Object] argument supplied to the operation.
    # @param days_range: DAYS_RANGE [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def initialize(topic:, top_posts_limit: 20, days_range: DAYS_RANGE)
      @topic = topic
      @top_posts_limit = top_posts_limit
      @days_range = (days_range || DAYS_RANGE || 7).to_i # Default to 7 days if not provided
      @start_time = @days_range.days.ago.beginning_of_day
      @end_time = Time.zone.now.end_of_day
      @tags_data = @topic.tags.pluck(:id, :name)
      @tag_ids = @tags_data.map(&:first)
      @tag_names = @tags_data.map(&:last)
      @facebook_data_cache = nil # Memoization
    end

    # Performs call behavior.
    #
    # @return [Object] operation result.
    def call
      snapshot =
        fetch_cached_with_race_protection(cache_key, expires_in: CACHE_EXPIRATION) do
          build_dashboard_snapshot
        end

      attach_post_relations(snapshot)
    end

    private

    # Performs cache key behavior.
    #
    # @return [Object] operation result.
    def cache_key
      "facebook_dashboard:v6:topic:#{@topic.id}:payload:#{cache_date_range}"
    end

    # Performs cache date range behavior.
    #
    # @return [Object] operation result.
    def cache_date_range
      "#{@start_time.to_date.iso8601}:#{@end_time.to_date.iso8601}"
    end

    # Performs build dashboard snapshot behavior.
    #
    # @return [Object] operation result.
    def build_dashboard_snapshot
      {
        facebook_data: facebook_data.except(:entries, :top_posts),
        pages_data: load_pages_data,
        temporal_intelligence: load_temporal_intelligence,
        sentiment_analysis: load_sentiment_analysis,
        viral_content: detect_viral_content
      }
    end

    # Performs attach post relations behavior.
    #
    # @param snapshot [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def attach_post_relations(snapshot)
      posts = facebook_entries

      snapshot.merge(facebook_data: snapshot.fetch(:facebook_data).merge(entries: posts, top_posts: top_posts(posts)))
    end

    # Memoized facebook data to avoid reloading entries multiple times
    # Performs facebook data behavior.
    #
    # @return [Object] operation result.
    def facebook_data
      @facebook_data_cache ||= load_facebook_data
    end

    # Performs facebook entries behavior.
    #
    # @return [Object] operation result.
    def facebook_entries
      @facebook_entries ||= FacebookEntry.for_topic(
        @topic,
        start_time: @start_time,
        end_time: @end_time,
        tag_ids: @tag_ids
      )
    end

    # Performs load facebook data behavior.
    #
    # @return [Object] operation result.
    def load_facebook_data
      return empty_facebook_data if @tag_names.empty?

      # Single base query with all necessary includes
      entries = facebook_entries

      # Execute aggregations efficiently
      chart_data = calculate_chart_data(entries)
      statistics = calculate_statistics(entries)
      text_analysis = calculate_text_analysis(entries)
      tag_data = calculate_tag_data(entries)

      {
        tag_list: @tag_names,
        entries: entries,
        **chart_data,
        **statistics,
        **text_analysis,
        **tag_data
      }
    end

    # Performs calculate chart data behavior.
    #
    # @param entries [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def calculate_chart_data(entries)
      {
        chart_posts: FacebookEntry.grouped_counts(entries),
        chart_interactions: FacebookEntry.grouped_interactions(entries)
      }
    end

    # Performs calculate statistics behavior.
    #
    # @param entries [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def calculate_statistics(entries)
      total_posts, total_interactions, total_views = entries.except(:includes).reorder(nil).pluck(
        Arel.sql('COUNT(*)'),
        Arel.sql('COALESCE(SUM(facebook_entries.reactions_total_count + facebook_entries.comments_count + facebook_entries.share_count), 0)'),
        Arel.sql('COALESCE(SUM(facebook_entries.views_count), 0)')
      ).first || [0, 0, 0]

      # Safe division
      average_interactions = total_posts.zero? ? 0 : (total_interactions.to_f / total_posts).round(1)

      {
        total_posts: total_posts,
        total_interactions: total_interactions,
        total_views: total_views,
        views_estimated: true,
        views_source: :estimated,
        average_interactions: average_interactions
      }
    end

    # Use database ORDER BY for efficiency (single query)
    # Performs top posts behavior.
    #
    # @param entries [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def top_posts(entries)
      entries.reorder(
        Arel.sql('(facebook_entries.reactions_total_count + facebook_entries.comments_count + facebook_entries.share_count) DESC')
      ).limit(@top_posts_limit)
    end

    # Performs calculate text analysis behavior.
    #
    # @param entries [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def calculate_text_analysis(entries)
      FacebookEntry.text_occurrences(entries).merge(
        positive_words: parse_word_list(@topic.positive_words),
        negative_words: parse_word_list(@topic.negative_words)
      )
    end

    # Performs calculate tag data behavior.
    #
    # @param entries [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def calculate_tag_data(entries)
      tag_counts = entries.tag_counts_on(:tags).order(count: :desc).limit(20)

      # Single query for tag interactions
      tag_interactions = entries.reorder(nil)
                                .joins(:tags)
                                .group('tags.name')
                                .sum(Arel.sql('facebook_entries.reactions_total_count + facebook_entries.comments_count + facebook_entries.share_count'))
                                .sort_by { |_, value| -value }
                                .to_h

      {
        tag_counts: tag_counts,
        tag_interactions: tag_interactions
      }
    end

    # Performs load pages data behavior.
    #
    # @return [Object] operation result.
    def load_pages_data
      entries = facebook_data[:entries]
      return empty_pages_data if entries.empty?

      pages_data = calculate_pages_metrics(entries)
      site_data = calculate_site_metrics(entries)

      pages_data.merge(site_data)
    end

    # Performs calculate pages metrics behavior.
    #
    # @param entries [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def calculate_pages_metrics(entries)
      rows = entries.except(:includes).reorder(nil).left_joins(:page).group('pages.id', 'pages.name').pluck(
        Arel.sql('pages.id'),
        Arel.sql('pages.name'),
        Arel.sql('COUNT(*)'),
        Arel.sql('COALESCE(SUM(facebook_entries.reactions_total_count + facebook_entries.comments_count + facebook_entries.share_count), 0)')
      )
      pages_by_id = Page.where(id: rows.map(&:first).compact).includes(:site).index_by(&:id)
      pages_count = rows
                    .map do |id, name, count, _|
                      { page: pages_by_id[id], name: name || 'Sin página', count: count }
                    end
                    .sort_by { |data| -data[:count] }
      pages_interactions = rows
                           .map do |id, name, _, interactions|
                             { page: pages_by_id[id], name: name || 'Sin página', interactions: interactions }
                           end
                           .sort_by { |data| -data[:interactions] }

      {
        pages_count: pages_count,
        pages_interactions: pages_interactions
      }
    end

    # Performs calculate site metrics behavior.
    #
    # @param entries [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def calculate_site_metrics(entries)
      rows = entries.except(:includes).joins(page: :site).reorder(nil).group('sites.id', 'sites.name').pluck(
        Arel.sql('sites.id'),
        Arel.sql('sites.name'),
        Arel.sql('COUNT(*)'),
        Arel.sql('COALESCE(SUM(facebook_entries.reactions_total_count + facebook_entries.comments_count + facebook_entries.share_count), 0)')
      )
      site_top_counts = rows.sort_by { |_, _, count, _| -count }
                            .first(12).to_h { |id, _, count, _| [id, count] }
      site_counts = rows.to_h { |_, name, count, _| [name, count] }
      site_sums = rows.to_h { |_, name, _, interactions| [name, interactions] }

      {
        site_top_counts: site_top_counts,
        site_counts: site_counts,
        site_sums: site_sums
      }
    end

    # Performs load temporal intelligence behavior.
    #
    # @return [Object] operation result.
    def load_temporal_intelligence
      optimal_time = safe_call { @topic.facebook_optimal_publishing_time(start_time: @start_time, end_time: @end_time) }
      trend_velocity = safe_call do
        @topic.facebook_trend_velocity(start_time: @start_time, end_time: @end_time)
      end || default_velocity
      engagement_velocity = safe_call do
        @topic.facebook_engagement_velocity(start_time: @start_time, end_time: @end_time)
      end || default_velocity
      content_half_life = safe_call { @topic.facebook_content_half_life(start_time: @start_time, end_time: @end_time) }
      peak_hours = safe_call do
        @topic.facebook_peak_publishing_times_by_hour(start_time: @start_time, end_time: @end_time)
      end || {}
      peak_days = safe_call do
        @topic.facebook_peak_publishing_times_by_day(start_time: @start_time, end_time: @end_time)
      end || {}

      {
        temporal_summary: {
          optimal_time: optimal_time,
          trend_velocity: trend_velocity,
          engagement_velocity: engagement_velocity,
          content_half_life: content_half_life,
          peak_hours: peak_hours.sort_by { |_, value| -value[:avg_engagement] }
                                .first(3),
          peak_days: peak_days.sort_by { |_, value| -value[:avg_engagement] }
                              .first(3)
        },
        optimal_time: optimal_time,
        trend_velocity: trend_velocity,
        engagement_velocity: engagement_velocity,
        content_half_life: content_half_life,
        peak_hours: peak_hours,
        peak_days: peak_days,
        heatmap_data: safe_call do
          @topic.facebook_engagement_heatmap_data(start_time: @start_time, end_time: @end_time)
        end || []
      }
    end

    # Performs load sentiment analysis behavior.
    #
    # @return [Object] operation result.
    def load_sentiment_analysis
      sentiment_summary =
        safe_call do
          @topic.facebook_sentiment_summary(start_time: @start_time, end_time: @end_time)
        end

      result = extract_sentiment_data(sentiment_summary)

      result[:sentiment_trend] = safe_call { @topic.facebook_sentiment_trend } || default_sentiment_trend
      result[:sentiment_summary] = sentiment_summary

      result
    end

    # Performs extract sentiment data behavior.
    #
    # @param sentiment_summary [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def extract_sentiment_data(sentiment_summary)
      return {} unless sentiment_summary

      {
        sentiment_distribution: sentiment_summary[:sentiment_distribution],
        sentiment_over_time: sentiment_summary[:sentiment_over_time],
        reaction_breakdown: sentiment_summary[:reaction_breakdown],
        top_positive_posts: sentiment_summary[:top_positive_posts],
        top_negative_posts: sentiment_summary[:top_negative_posts],
        controversial_posts: sentiment_summary[:controversial_posts],
        emotional_trends: sentiment_summary[:emotional_trends]
      }
    end

    # Helper methods

    # Performs parse word list behavior.
    #
    # @param word_string [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def parse_word_list(word_string)
      word_string.present? ? word_string.split(',').map(&:strip) : []
    end

    # Performs safe call behavior.
    #
    # @return [Object] operation result.
    def safe_call
      yield
    rescue StandardError => e
      Rails.logger.error "Error in FacebookDashboardServices: #{e.class} - #{e.message}"
      Rails.logger.error e.backtrace.first(5).join("\n")
      nil
    end

    # Default values for missing data

    # Performs default velocity behavior.
    #
    # @return [Object] operation result.
    def default_velocity
      { velocity_percent: 0, direction: 'stable' }
    end

    # Performs default sentiment trend behavior.
    #
    # @return [Object] operation result.
    def default_sentiment_trend
      {
        trend: 'stable',
        change_percent: 0.0,
        recent_score: 0.0,
        previous_score: 0.0,
        direction: 'stable'
      }
    end

    # Performs empty facebook data behavior.
    #
    # @return [Object] operation result.
    def empty_facebook_data
      {
        tag_list: [],
        entries: FacebookEntry.none,
        chart_posts: {},
        chart_interactions: {},
        total_posts: 0,
        total_interactions: 0,
        total_views: 0,
        views_estimated: true,
        views_source: :estimated,
        average_interactions: 0,
        top_posts: [],
        word_occurrences: {},
        bigram_occurrences: {},
        tag_counts: [],
        positive_words: [],
        negative_words: [],
        tag_interactions: {}
      }
    end

    # Performs empty pages data behavior.
    #
    # @return [Object] operation result.
    def empty_pages_data
      {
        pages_count: [],
        pages_interactions: [],
        site_top_counts: {},
        site_counts: {},
        site_sums: {}
      }
    end

    # ========================================
    # VIRAL CONTENT DETECTION
    # ========================================
    # Performs detect viral content behavior.
    #
    # @return [Object] operation result.
    def detect_viral_content
      return [] if @tag_names.empty?

      # Get Facebook posts from last 24 hours
      recent_posts = FacebookEntry.for_topic(@topic, start_time: 24.hours.ago, end_time: Time.current).includes(:page)

      # Use .to_a.size instead of .count to avoid SQL issues with acts_as_taggable_on
      posts_array = recent_posts.to_a
      return [] if posts_array.empty?

      # Calculate baseline for comparison (median of non-zero values, or 1 if none)
      engagement_values = posts_array.map(&:total_interactions)
      non_zero_values = engagement_values.select { |v| v > 0 }

      baseline =
        if non_zero_values.size >= 3
          # Use median of non-zero values if we have enough data
          sorted = non_zero_values.sort
          calculate_median(sorted)
        elsif non_zero_values.any?
          # Use average of non-zero values if we have 1-2 values
          non_zero_values.sum / non_zero_values.size.to_f
        else
          # All zeros, use 1 to avoid division by zero
          1.0
        end

      # Dynamic threshold: Content is viral if it's 5x above median OR has >100 interactions
      # This adapts to the topic's typical engagement levels
      dynamic_threshold = [baseline * 5, 100].min

      # Get viral posts
      viral_posts = posts_array.select { |p| p.total_interactions > dynamic_threshold }
                               .sort_by { |p| -p.total_interactions }
                               .take(10)

      return [] if viral_posts.empty?

      viral_posts.map do |post|
        {
          post: post,
          multiplier: (post.total_interactions / baseline).round(1),
          engagement: post.total_interactions,
          posted_at: post.posted_at
        }
      end
    end

    # Performs calculate median behavior.
    #
    # @param sorted_array [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def calculate_median(sorted_array)
      size = sorted_array.size
      if size.odd?
        sorted_array[size / 2].to_f
      else
        (sorted_array[(size / 2) - 1] + sorted_array[size / 2]) / 2.0
      end
    end
  end
end

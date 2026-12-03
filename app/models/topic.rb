# frozen_string_literal: true
# File: Topic
#
# Defines the topic implementation.
#

require 'digest'

# Topic provides application behavior for this part of Morfeo.
#
class Topic < ApplicationRecord
  has_paper_trail on: %i[create destroy update]
  has_many :topic_stat_dailies, dependent: :destroy
  has_many :title_topic_stat_dailies, dependent: :destroy
  has_many :user_topics, dependent: :destroy
  has_many :users, through: :user_topics
  has_many :reports, dependent: :destroy
  has_many :templates, dependent: :destroy
  # has_many :topic_words, dependent: :destroy
  has_and_belongs_to_many :tags
  accepts_nested_attributes_for :tags

  # NEW: Direct entry associations for performance optimization
  has_many :entry_topics, dependent: :destroy
  has_many :entries, through: :entry_topics

  has_many :entry_title_topics, dependent: :destroy
  has_many :title_entries, through: :entry_title_topics, source: :entry

  before_update :remove_words_spaces

  # NEW: Auto-sync entries when tags are saved
  # This ensures that when an admin adds/removes tags from a topic,
  # existing entries with those tags are automatically linked
  #
  # Note: For HABTM associations, we queue the sync job after commit
  # since the association is saved after the main record
  after_commit :queue_entry_sync, on: %i[create update]

  # Performs queue entry sync behavior.
  #
  # @return [Object] operation result.
  def queue_entry_sync
    # Queue background job to avoid blocking admin UI
    # Syncs entries from last 60 days
    # The job itself will determine if there's anything new to sync
    SyncTopicEntriesJob.perform_later(id, 60)
    Rails.logger.info "Topic #{id}: Queued entry sync job"
  rescue StandardError => e
    Rails.logger.error "Topic #{id}: Failed to queue entry sync - #{e.message}"
    # Don't raise - this shouldn't break topic saving
  end

  scope :active, -> { where(status: true) }

  # Performs tag names behavior.
  #
  # @return [Object] operation result.
  def tag_names
    @tag_names ||= tags.map(&:name)
  end

  # Performs default date range behavior.
  #
  # @return [Object] operation result.
  def default_date_range
    { gte: DAYS_RANGE.days.ago.beginning_of_day, lte: Date.today.end_of_day }
  end

  # Performs entries matching tags behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @param context: :tags [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def entries_matching_tags(scope = Entry.all, context: :tags)
    scope.with_any_tag_ids(tags.select(:id), context: context)
  end

  # Performs report entries behavior.
  #
  # @param start_date [Object] argument supplied to the operation.
  # @param end_date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def report_entries(start_date, end_date)
    entries_matching_tags(
      Entry.enabled.where(published_at: start_date.beginning_of_day..end_date.end_of_day)
    ).order(total_count: :desc).joins(:site)
  end

  # Performs report title entries behavior.
  #
  # @param start_date [Object] argument supplied to the operation.
  # @param end_date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def report_title_entries(start_date, end_date)
    if ENV['USE_DIRECT_ENTRY_TOPICS'] == 'true'
      # NEW: Direct association
      title_entries.enabled
                   .where(published_at: start_date.beginning_of_day..end_date.end_of_day)
                   .order(total_count: :desc)
                   .joins(:site)
    else
      # OLD: Elasticsearch
      tag_list = tag_names
      result = Entry.search(
        where: {
          published_at: { gte: start_date.beginning_of_day, lte: end_date.end_of_day },
          title_tags: { in: tag_list }
        },
        fields: ['id']
      )
      Entry.where(id: result.map(&:id)).enabled.order(total_count: :desc).joins(:site)
    end
  end

  # Performs list entries behavior.
  #
  # @return [Object] operation result.
  def list_entries
    cache_key = "topic_#{id}_list_entries_v3"

    Rails.cache.fetch(cache_key, expires_in: 30.minutes) do
      list_entries_scope
    end
  end

  # Performs list entries scope behavior.
  #
  # @return [Object] operation result.
  def list_entries_scope
    entries_matching_tags(
      Entry.enabled.where(published_at: default_date_range[:gte]..default_date_range[:lte])
    ).order(published_at: :desc).joins(:site).includes(:tags)
  end

  # Performs all list entries behavior.
  #
  # @return [Object] operation result.
  def all_list_entries
    cache_key = "topic_#{id}_all_list_entries#{'_v2' if ENV['USE_DIRECT_ENTRY_TOPICS'] == 'true'}"

    Rails.cache.fetch(cache_key, expires_in: 30.minutes) do
      if ENV['USE_DIRECT_ENTRY_TOPICS'] == 'true'
        # NEW: All entries (no tag filtering, just date range)
        Entry.enabled
             .where(published_at: default_date_range[:gte]..default_date_range[:lte])
             .order(published_at: :desc)
             .joins(:site)
      else
        # OLD: Elasticsearch
        result = Entry.search(
          where: {
            published_at: default_date_range
          },
          order: { published_at: :desc },
          fields: ['id'],
          load: false
        )
        entry_ids = result.map(&:id)
        Entry.where(id: entry_ids).joins(:site)
      end
    end
  end

  # Performs title list entries behavior.
  #
  # @return [Object] operation result.
  def title_list_entries
    cache_key = "topic_#{id}_title_list_entries#{'_v2' if ENV['USE_DIRECT_ENTRY_TOPICS'] == 'true'}"

    Rails.cache.fetch(cache_key, expires_in: 30.minutes) do
      if ENV['USE_DIRECT_ENTRY_TOPICS'] == 'true'
        # NEW: Direct association for title tags
        title_entries.enabled
                     .where(published_at: default_date_range[:gte]..default_date_range[:lte])
                     .order(published_at: :desc)
                     .joins(:site)
      else
        # OLD: Elasticsearch
        tag_list = tag_names
        result = Entry.search(where: { published_at: default_date_range, title_tags: { in: tag_list } }, fields: ['id'])
        Entry.where(id: result.map(&:id)).enabled.order(published_at: :desc).joins(:site)
      end
    end
  end

  # Performs chart entries behavior.
  #
  # @param date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def chart_entries(date)
    cache_key = "topic_#{id}_chart_entries_#{date.to_date}#{'_v2' if ENV['USE_DIRECT_ENTRY_TOPICS'] == 'true'}"

    Rails.cache.fetch(cache_key, expires_in: 30.minutes) do
      if ENV['USE_DIRECT_ENTRY_TOPICS'] == 'true'
        # NEW: Direct association
        entries.enabled.where(published_at: date.all_day).order(total_count: :desc).joins(:site)
      else
        # OLD: Elasticsearch
        tag_list = tag_names
        result = Entry.search(
          where: {
            published_at: { gte: date.beginning_of_day, lte: date.end_of_day },
            tags: { in: tag_list }
          },
          fields: [:id],
          load: false
        )
        Entry.where(id: result.map(&:id)).enabled.order(total_count: :desc).joins(:site)
      end
    end
  end

  # Performs title chart entries behavior.
  #
  # @param date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def title_chart_entries(date)
    cache_key = "topic_#{id}_title_chart_entries_#{date.to_date}#{'_v2' if ENV['USE_DIRECT_ENTRY_TOPICS'] == 'true'}"

    Rails.cache.fetch(cache_key, expires_in: 30.minutes) do
      if ENV['USE_DIRECT_ENTRY_TOPICS'] == 'true'
        # NEW: Direct association for title tags
        title_entries.enabled.where(published_at: date.all_day).order(total_count: :desc).joins(:site)
      else
        # OLD: Elasticsearch
        tag_list = tag_names
        result = Entry.search(
          where: {
            published_at: { gte: date.beginning_of_day, lte: date.end_of_day },
            title_tags: { in: tag_list }
          },
          fields: [:id],
          load: false
        )
        Entry.where(id: result.map(&:id)).enabled.order(total_count: :desc).joins(:site)
      end
    end
  end

  # Performs analytics topic entries behavior.
  #
  # @return [Object] operation result.
  def analytics_topic_entries
    entries_matching_tags(Entry.enabled.normal_range).order(total_count: :desc).limit(20)
  end

  # ============================================
  # TEMPORAL INTELLIGENCE METHODS
  # ============================================

  # Peak Publishing Times Analysis
  # Returns hash with average engagement by hour of day
  # Performs peak publishing times by hour behavior.
  #
  # @return [Object] operation result.
  def peak_publishing_times_by_hour
    Rails.cache.fetch("topic_#{id}_peak_times_hour", expires_in: 30.minutes) do
      temporal_hour_day_buckets.group_by { |bucket| bucket[:hour] }
                               .sort.to_h do |hour, buckets|
        total_interactions = buckets.sum { |bucket| bucket[:total_interactions] }
        entry_count = buckets.sum { |bucket| bucket[:entry_count] }

        [hour, { avg_engagement: (Float(total_interactions) / entry_count).round(2), entry_count: entry_count }]
      end
    end
  end

  # Returns hash with average engagement by day of week (0=Sunday, 6=Saturday)
  # Performs peak publishing times by day behavior.
  #
  # @return [Object] operation result.
  def peak_publishing_times_by_day
    Rails.cache.fetch("topic_#{id}_peak_times_day", expires_in: 30.minutes) do
      temporal_hour_day_buckets.group_by { |bucket| bucket[:day_number] }
                               .sort.to_h do |day_number, buckets|
        total_interactions = buckets.sum { |bucket| bucket[:total_interactions] }
        entry_count = buckets.sum { |bucket| bucket[:entry_count] }

        [
          temporal_day_names[day_number],
          {
            avg_engagement: (Float(total_interactions) / entry_count).round(2),
            entry_count: entry_count,
            day_number: day_number
          }
        ]
      end
    end
  end

  # Combined heatmap data: hour x day of week
  # Performs engagement heatmap data behavior.
  #
  # @return [Object] operation result.
  def engagement_heatmap_data
    Rails.cache.fetch("topic_#{id}_engagement_heatmap", expires_in: 30.minutes) do
      temporal_hour_day_buckets.map do |bucket|
        {
          day: temporal_day_names[bucket[:day_number]],
          day_number: bucket[:day_number],
          hour: bucket[:hour],
          avg_engagement: (Float(bucket[:total_interactions]) / bucket[:entry_count]).round(2),
          entry_count: bucket[:entry_count]
        }
      end
    end
  end

  # Best time to publish (highest average engagement)
  # Performs optimal publishing time behavior.
  #
  # @return [Object] operation result.
  def optimal_publishing_time
    Rails.cache.fetch("topic_#{id}_optimal_time", expires_in: 30.minutes) do
      heatmap = engagement_heatmap_data
      return if heatmap.empty?

      best = heatmap.max_by { |d| d[:avg_engagement] }
      {
        day: best[:day],
        hour: best[:hour],
        avg_engagement: best[:avg_engagement],
        recommendation: "#{best[:day]} a las #{best[:hour]}:00 hrs"
      }
    end
  end

  # Content Half-Life Analysis
  # Estimates how long content stays relevant based on engagement patterns
  # Performs content half life behavior.
  #
  # @return [Object] operation result.
  def content_half_life
    Rails.cache.fetch("topic_#{id}_content_half_life", expires_in: 30.minutes) do
      recent_entries = list_entries.where('entries.published_at > ?', 30.days.ago)
                                   .where('entries.total_count > 0')
                                   .order('entries.published_at DESC')
                                   .limit(100)
                                   .pluck(:published_at, :total_count)

      return if recent_entries.empty?

      half_lives = []

      recent_entries.each do |published_at, total_count|
        # Estimate half-life: time when 50% of total engagement was reached
        # For simplicity, we'll use a heuristic: most engagement happens in first 24-48 hours
        age_in_hours = ((Time.current - published_at) / 1.hour).to_i

        # If entry is less than 24 hours old, skip (not enough data)
        next if age_in_hours < 24

        # Heuristic: high-engagement entries stay relevant longer
        if total_count > 100
          estimated_half_life = 36 # hours
        elsif total_count > 50
          estimated_half_life = 24
        elsif total_count > 20
          estimated_half_life = 18
        else
          estimated_half_life = 12
        end

        half_lives << estimated_half_life
      end

      return if half_lives.empty?

      {
        median_hours: median(half_lives),
        average_hours: (half_lives.sum.to_f / half_lives.size).round(1),
        sample_size: half_lives.size
      }
    end
  end

  # Trend Velocity
  # Rate of change in mentions over time (positive = growing, negative = declining)
  # Performs trend velocity behavior.
  #
  # @return [Object] operation result.
  def trend_velocity
    Rails.cache.fetch("topic_#{id}_trend_velocity", expires_in: 30.minutes) do
      recent_count = temporal_velocity_aggregates[:recent_count]
      previous_count = temporal_velocity_aggregates[:previous_count]

      # Return hash structure even when there is no previous count
      if previous_count.zero?
        return {
          velocity_percent: 0,
          recent_count: recent_count,
          previous_count: 0,
          trend: 'estable',
          direction: 'stable'
        }
      end

      velocity = ((recent_count - previous_count).to_f / previous_count * 100).round(1)

      {
        velocity_percent: velocity,
        recent_count: recent_count,
        previous_count: previous_count,
        trend: if velocity > 10
                 'creciendo'
               else
                 (velocity < -10 ? 'decreciendo' : 'estable')
               end,
        direction: if velocity > 0
                     'up'
                   else
                     (velocity < 0 ? 'down' : 'stable')
                   end
      }
    end
  end

  # Engagement Velocity (not just volume, but interaction rate)
  # Performs engagement velocity behavior.
  #
  # @return [Object] operation result.
  def engagement_velocity
    Rails.cache.fetch("topic_#{id}_engagement_velocity", expires_in: 30.minutes) do
      recent_interactions = temporal_velocity_aggregates[:recent_interactions]
      previous_interactions = temporal_velocity_aggregates[:previous_interactions]

      # Return hash structure even when there are no previous interactions
      if previous_interactions.zero?
        return {
          velocity_percent: 0,
          recent_interactions: recent_interactions,
          previous_interactions: 0,
          trend: 'moderado',
          direction: 'stable'
        }
      end

      velocity = ((recent_interactions - previous_interactions).to_f / previous_interactions * 100).round(1)

      {
        velocity_percent: velocity,
        recent_interactions: recent_interactions,
        previous_interactions: previous_interactions,
        trend: if velocity > 15
                 'alto'
               else
                 (velocity < -15 ? 'bajo' : 'moderado')
               end,
        direction: if velocity > 0
                     'up'
                   else
                     (velocity < 0 ? 'down' : 'stable')
                   end
      }
    end
  end

  # Engagement Decay Analysis
  # Shows how quickly engagement drops over time
  # Performs engagement decay curve behavior.
  #
  # @return [Object] operation result.
  def engagement_decay_curve
    Rails.cache.fetch("topic_#{id}_decay_curve", expires_in: 30.minutes) do
      entries_with_data = list_entries.where('entries.published_at > ?', 7.days.ago).where('entries.total_count > 0')

      return [] if entries_with_data.empty?

      decay_points = []

      # Group by hours since publication
      (0..168).step(12).each do |hours_ago|
        start_time = hours_ago.hours.ago
        end_time = (hours_ago + 12).hours.ago

        entries_in_window = entries_with_data.where('entries.published_at': end_time..start_time)
        avg_engagement = entries_in_window.any? ? entries_in_window.average('entries.total_count').to_f.round(2) : 0

        decay_points << {
          hours_since_publication: hours_ago,
          avg_engagement: avg_engagement,
          entry_count: entries_in_window.count
        }
      end

      decay_points.reverse
    end
  end

  # Peak Activity Hours (when most content is published)
  # Performs publishing frequency by hour behavior.
  #
  # @return [Object] operation result.
  def publishing_frequency_by_hour
    Rails.cache.fetch("topic_#{id}_publishing_frequency", expires_in: 30.minutes) do
      hourly_frequency = temporal_entries.group('HOUR(entries.published_at)').count

      Hash[hourly_frequency.map { |hour, count| [hour.to_i, count] }].sort.to_h
    end
  end

  # Temporal Summary - All temporal metrics in one call
  # Performs temporal intelligence summary behavior.
  #
  # @return [Object] operation result.
  def temporal_intelligence_summary
    {
      optimal_time: optimal_publishing_time,
      trend_velocity: trend_velocity,
      engagement_velocity: engagement_velocity,
      content_half_life: content_half_life,
      peak_hours: peak_publishing_times_by_hour.sort_by { |_, v| -v[:avg_engagement] }
                                               .first(3),
      peak_days: peak_publishing_times_by_day.sort_by { |_, v| -v[:avg_engagement] }
                                             .first(3)
    }
  end

  # Performs temporal hour day buckets behavior.
  #
  # @return [Object] operation result.
  def temporal_hour_day_buckets
    Rails.cache.fetch("topic_#{id}_temporal_hour_day_buckets", expires_in: 30.minutes) do
      temporal_entries.where('entries.total_count > 0')
                      .group('DAYOFWEEK(entries.published_at)', 'HOUR(entries.published_at)')
                      .order('DAYOFWEEK(entries.published_at)', 'HOUR(entries.published_at)')
                      .pluck(
                        Arel.sql('DAYOFWEEK(entries.published_at)'),
                        Arel.sql('HOUR(entries.published_at)'),
                        Arel.sql('COALESCE(SUM(entries.total_count), 0)'),
                        Arel.sql('COUNT(*)')
                      ).map do |day, hour, total_interactions, entry_count|
        {
          day_number: Integer(day) - 1,
          hour: Integer(hour),
          total_interactions: total_interactions,
          entry_count: entry_count
        }
      end
    end
  end

  # Performs temporal velocity aggregates behavior.
  #
  # @return [Object] operation result.
  def temporal_velocity_aggregates
    Rails.cache.fetch("topic_#{id}_temporal_velocity_aggregates", expires_in: 30.minutes) do
      now = Time.current
      recent_start = now - 24.hours
      previous_start = now - 48.hours
      recent_count, previous_count, recent_interactions, previous_interactions = temporal_entries.pick(
        Arel.sql(
          Entry.sanitize_sql_array(
            [
              <<~SQL.squish,
                COALESCE(SUM(CASE WHEN entries.published_at >= ? AND entries.published_at <= ? THEN 1 ELSE 0 END), 0),
                COALESCE(SUM(CASE WHEN entries.published_at >= ? AND entries.published_at < ? THEN 1 ELSE 0 END), 0),
                COALESCE(SUM(CASE WHEN entries.published_at >= ? AND entries.published_at <= ? THEN entries.total_count ELSE 0 END), 0),
                COALESCE(SUM(CASE WHEN entries.published_at >= ? AND entries.published_at < ? THEN entries.total_count ELSE 0 END), 0)
              SQL
              recent_start,
              now,
              previous_start,
              recent_start,
              recent_start,
              now,
              previous_start,
              recent_start
            ]
          )
        )
      )

      {
        recent_count: recent_count,
        previous_count: previous_count,
        recent_interactions: recent_interactions,
        previous_interactions: previous_interactions
      }
    end
  end

  # Performs temporal day names behavior.
  #
  # @return [Object] operation result.
  def temporal_day_names
    %w[Domingo Lunes Martes Miércoles Jueves Viernes Sábado]
  end

  # Performs temporal entries behavior.
  #
  # @return [Object] operation result.
  def temporal_entries
    list_entries.except(:joins, :includes, :order)
  end

  private :temporal_hour_day_buckets, :temporal_velocity_aggregates, :temporal_day_names, :temporal_entries

  # ============================================
  # FACEBOOK TEMPORAL INTELLIGENCE METHODS
  # ============================================

  # Performs facebook peak publishing times by hour behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def facebook_peak_publishing_times_by_hour(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_fb_peak_times_hour_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return {} if tag_names.empty?

      hourly_data = FacebookEntry
                    .from(FacebookEntry.table_name)
                    .where(facebook_entries: { posted_at: start_time..end_time })
                    .where('reactions_total_count + comments_count + share_count > 0')
                    .tagged_with(tag_names, any: true)
                    .unscope(:select)
                    .group('HOUR(facebook_entries.posted_at)')
                    .select('HOUR(facebook_entries.posted_at) as hour, AVG(reactions_total_count + comments_count + share_count) as avg_engagement, COUNT(*) as entry_count')

      result = {}
      hourly_data.each do |data|
        hour = data.hour.to_i
        result[hour] = { avg_engagement: data.avg_engagement.to_f.round(2), entry_count: data.entry_count }
      end
      result
    end
  end

  # Performs facebook peak publishing times by day behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def facebook_peak_publishing_times_by_day(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_fb_peak_times_day_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return {} if tag_names.empty?

      daily_data = FacebookEntry
                   .from(FacebookEntry.table_name)
                   .where(facebook_entries: { posted_at: start_time..end_time })
                   .where('reactions_total_count + comments_count + share_count > 0')
                   .tagged_with(tag_names, any: true)
                   .unscope(:select)
                   .group('DAYOFWEEK(facebook_entries.posted_at)')
                   .select('DAYOFWEEK(facebook_entries.posted_at) as day, AVG(reactions_total_count + comments_count + share_count) as avg_engagement, COUNT(*) as entry_count')

      result = {}
      day_names = %w[Domingo Lunes Martes Miércoles Jueves Viernes Sábado]

      daily_data.each do |data|
        day_num = data.day.to_i - 1
        result[day_names[day_num]] = {
          avg_engagement: data.avg_engagement.to_f.round(2),
          entry_count: data.entry_count,
          day_number: day_num
        }
      end
      result
    end
  end

  # Performs facebook engagement heatmap data behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def facebook_engagement_heatmap_data(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_fb_engagement_heatmap_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return [] if tag_names.empty?

      heatmap_data = FacebookEntry
                     .from(FacebookEntry.table_name)
                     .where(facebook_entries: { posted_at: start_time..end_time })
                     .where('reactions_total_count + comments_count + share_count > 0')
                     .tagged_with(tag_names, any: true)
                     .unscope(:select)
                     .group('DAYOFWEEK(facebook_entries.posted_at)', 'HOUR(facebook_entries.posted_at)')
                     .select(
                       'DAYOFWEEK(facebook_entries.posted_at) as day',
                       'HOUR(facebook_entries.posted_at) as hour',
                       'AVG(reactions_total_count + comments_count + share_count) as avg_engagement',
                       'COUNT(*) as entry_count'
                     )

      result = []
      day_names = %w[Domingo Lunes Martes Miércoles Jueves Viernes Sábado]

      heatmap_data.each do |data|
        day_num = data.day.to_i - 1
        hour_num = data.hour.to_i

        result << {
          day: day_names[day_num],
          day_number: day_num,
          hour: hour_num,
          avg_engagement: data.avg_engagement.to_f.round(2),
          entry_count: data.entry_count
        }
      end
      result
    end
  end

  # Performs facebook optimal publishing time behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def facebook_optimal_publishing_time(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_fb_optimal_time_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      heatmap = facebook_engagement_heatmap_data(start_time: start_time, end_time: end_time)
      return if heatmap.empty?

      best = heatmap.max_by { |d| d[:avg_engagement] }
      {
        day: best[:day],
        hour: best[:hour],
        avg_engagement: best[:avg_engagement],
        recommendation: "#{best[:day]} a las #{best[:hour]}:00 hrs"
      }
    end
  end

  # Performs facebook trend velocity behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def facebook_trend_velocity(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_fb_trend_velocity_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return { velocity_percent: 0, direction: 'stable' } if tag_names.empty?

      comparison_end = [end_time, Time.current].min
      recent_start = [comparison_end - 24.hours, start_time].max
      previous_start = [recent_start - 24.hours, start_time].max

      recent_count = FacebookEntry
                     .where(facebook_entries: { posted_at: recent_start..comparison_end })
                     .tagged_with(tag_names, any: true)
                     .count(:id)

      previous_count = FacebookEntry
                       .where('facebook_entries.posted_at >= ?', previous_start)
                       .where('facebook_entries.posted_at < ?', recent_start)
                       .tagged_with(tag_names, any: true)
                       .count(:id)

      return { velocity_percent: 0, direction: 'stable' } if previous_count.zero?

      velocity = ((recent_count - previous_count).to_f / previous_count * 100).round(1)

      {
        velocity_percent: velocity,
        recent_count: recent_count,
        previous_count: previous_count,
        trend: if velocity > 10
                 'creciendo'
               else
                 (velocity < -10 ? 'decreciendo' : 'estable')
               end,
        direction: if velocity > 0
                     'up'
                   else
                     (velocity < 0 ? 'down' : 'stable')
                   end
      }
    end
  end

  # Performs facebook engagement velocity behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def facebook_engagement_velocity(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_fb_engagement_velocity_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return { velocity_percent: 0, direction: 'stable' } if tag_names.empty?

      comparison_end = [end_time, Time.current].min
      recent_start = [comparison_end - 24.hours, start_time].max
      previous_start = [recent_start - 24.hours, start_time].max

      recent_interactions = FacebookEntry
                            .where(facebook_entries: { posted_at: recent_start..comparison_end })
                            .tagged_with(tag_names, any: true)
                            .sum('reactions_total_count + comments_count + share_count')

      previous_interactions = FacebookEntry
                              .where('facebook_entries.posted_at >= ?', previous_start)
                              .where('facebook_entries.posted_at < ?', recent_start)
                              .tagged_with(tag_names, any: true)
                              .sum('reactions_total_count + comments_count + share_count')

      return { velocity_percent: 0, direction: 'stable' } if previous_interactions.zero?

      velocity = ((recent_interactions - previous_interactions).to_f / previous_interactions * 100).round(1)

      {
        velocity_percent: velocity,
        recent_interactions: recent_interactions,
        previous_interactions: previous_interactions,
        trend: if velocity > 15
                 'alto'
               else
                 (velocity < -15 ? 'bajo' : 'moderado')
               end,
        direction: if velocity > 0
                     'up'
                   else
                     (velocity < 0 ? 'down' : 'stable')
                   end
      }
    end
  end

  # Performs facebook content half life behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def facebook_content_half_life(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_fb_content_half_life_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return if tag_names.empty?

      recent_entries = FacebookEntry
                       .where(facebook_entries: { posted_at: start_time..end_time })
                       .where('reactions_total_count + comments_count + share_count > 0')
                       .tagged_with(tag_names, any: true)
                       .order('facebook_entries.posted_at DESC')
                       .limit(100)

      return if recent_entries.empty?

      half_lives = []

      recent_entries.each do |entry|
        age_in_hours = ((Time.current - entry.posted_at) / 1.hour).to_i
        next if age_in_hours < 24

        total_interactions = entry.reactions_total_count + entry.comments_count + entry.share_count

        if total_interactions > 100
          estimated_half_life = 36
        elsif total_interactions > 50
          estimated_half_life = 24
        elsif total_interactions > 20
          estimated_half_life = 18
        else
          estimated_half_life = 12
        end

        half_lives << estimated_half_life
      end

      return if half_lives.empty?

      {
        median_hours: median(half_lives),
        average_hours: (half_lives.sum.to_f / half_lives.size).round(1),
        sample_size: half_lives.size
      }
    end
  end

  # Performs facebook temporal intelligence summary behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def facebook_temporal_intelligence_summary(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    {
      optimal_time: facebook_optimal_publishing_time(start_time: start_time, end_time: end_time),
      trend_velocity: facebook_trend_velocity(start_time: start_time, end_time: end_time),
      engagement_velocity: facebook_engagement_velocity(start_time: start_time, end_time: end_time),
      content_half_life: facebook_content_half_life(start_time: start_time, end_time: end_time),
      peak_hours: facebook_peak_publishing_times_by_hour(start_time: start_time, end_time: end_time).sort_by do |_, v|
        -v[:avg_engagement]
      end
                                                                                                    .first(3),
      peak_days: facebook_peak_publishing_times_by_day(start_time: start_time, end_time: end_time).sort_by do |_, v|
        -v[:avg_engagement]
      end
                                                                                                  .first(3)
    }
  end

  # ============================================
  # TWITTER TEMPORAL INTELLIGENCE METHODS
  # ============================================

  # Performs twitter peak publishing times by hour behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def twitter_peak_publishing_times_by_hour(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_tw_peak_times_hour_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return {} if tag_names.empty?

      hourly_data = TwitterPost
                    .from(TwitterPost.table_name)
                    .where(twitter_posts: { posted_at: start_time..end_time })
                    .where('favorite_count + retweet_count + reply_count + quote_count > 0')
                    .tagged_with(tag_names, any: true)
                    .unscope(:select)
                    .group('HOUR(twitter_posts.posted_at)')
                    .select('HOUR(twitter_posts.posted_at) as hour, AVG(favorite_count + retweet_count + reply_count + quote_count) as avg_engagement, COUNT(*) as entry_count')

      result = {}
      hourly_data.each do |data|
        hour = data.hour.to_i
        result[hour] = { avg_engagement: data.avg_engagement.to_f.round(2), entry_count: data.entry_count }
      end
      result
    end
  end

  # Performs twitter peak publishing times by day behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def twitter_peak_publishing_times_by_day(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_tw_peak_times_day_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return {} if tag_names.empty?

      daily_data = TwitterPost
                   .from(TwitterPost.table_name)
                   .where(twitter_posts: { posted_at: start_time..end_time })
                   .where('favorite_count + retweet_count + reply_count + quote_count > 0')
                   .tagged_with(tag_names, any: true)
                   .unscope(:select)
                   .group('DAYOFWEEK(twitter_posts.posted_at)')
                   .select('DAYOFWEEK(twitter_posts.posted_at) as day, AVG(favorite_count + retweet_count + reply_count + quote_count) as avg_engagement, COUNT(*) as entry_count')

      result = {}
      day_names = %w[Domingo Lunes Martes Miércoles Jueves Viernes Sábado]

      daily_data.each do |data|
        day_num = data.day.to_i - 1
        result[day_names[day_num]] = {
          avg_engagement: data.avg_engagement.to_f.round(2),
          entry_count: data.entry_count,
          day_number: day_num
        }
      end
      result
    end
  end

  # Performs twitter engagement heatmap data behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def twitter_engagement_heatmap_data(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_tw_engagement_heatmap_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return [] if tag_names.empty?

      heatmap_data = TwitterPost
                     .from(TwitterPost.table_name)
                     .where(twitter_posts: { posted_at: start_time..end_time })
                     .where('favorite_count + retweet_count + reply_count + quote_count > 0')
                     .tagged_with(tag_names, any: true)
                     .unscope(:select)
                     .group('DAYOFWEEK(twitter_posts.posted_at)', 'HOUR(twitter_posts.posted_at)')
                     .select(
                       'DAYOFWEEK(twitter_posts.posted_at) as day',
                       'HOUR(twitter_posts.posted_at) as hour',
                       'AVG(favorite_count + retweet_count + reply_count + quote_count) as avg_engagement',
                       'COUNT(*) as entry_count'
                     )

      result = []
      day_names = %w[Domingo Lunes Martes Miércoles Jueves Viernes Sábado]

      heatmap_data.each do |data|
        day_num = data.day.to_i - 1
        hour_num = data.hour.to_i

        result << {
          day: day_names[day_num],
          day_number: day_num,
          hour: hour_num,
          avg_engagement: data.avg_engagement.to_f.round(2),
          entry_count: data.entry_count
        }
      end
      result
    end
  end

  # Performs twitter optimal publishing time behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def twitter_optimal_publishing_time(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_tw_optimal_time_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      heatmap = twitter_engagement_heatmap_data(start_time: start_time, end_time: end_time)
      return if heatmap.empty?

      best = heatmap.max_by { |d| d[:avg_engagement] }
      {
        day: best[:day],
        hour: best[:hour],
        avg_engagement: best[:avg_engagement],
        recommendation: "#{best[:day]} a las #{best[:hour]}:00 hrs"
      }
    end
  end

  # Performs twitter trend velocity behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def twitter_trend_velocity(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_tw_trend_velocity_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return { velocity_percent: 0, direction: 'stable' } if tag_names.empty?

      comparison_end = [end_time, Time.current].min
      recent_start = [comparison_end - 24.hours, start_time].max
      previous_start = [recent_start - 24.hours, start_time].max

      recent_count = TwitterPost
                     .where(twitter_posts: { posted_at: recent_start..comparison_end })
                     .tagged_with(tag_names, any: true)
                     .size

      previous_count = TwitterPost
                       .where('twitter_posts.posted_at >= ?', previous_start)
                       .where('twitter_posts.posted_at < ?', recent_start)
                       .tagged_with(tag_names, any: true)
                       .size

      return { velocity_percent: 0, direction: 'stable' } if previous_count.zero?

      velocity = ((recent_count - previous_count).to_f / previous_count * 100).round(1)

      {
        velocity_percent: velocity,
        recent_count: recent_count,
        previous_count: previous_count,
        trend: if velocity > 10
                 'creciendo'
               else
                 (velocity < -10 ? 'decreciendo' : 'estable')
               end,
        direction: if velocity > 0
                     'up'
                   else
                     (velocity < 0 ? 'down' : 'stable')
                   end
      }
    end
  end

  # Performs twitter engagement velocity behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def twitter_engagement_velocity(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_tw_engagement_velocity_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return { velocity_percent: 0, direction: 'stable' } if tag_names.empty?

      comparison_end = [end_time, Time.current].min
      recent_start = [comparison_end - 24.hours, start_time].max
      previous_start = [recent_start - 24.hours, start_time].max

      recent_interactions = TwitterPost
                            .where(twitter_posts: { posted_at: recent_start..comparison_end })
                            .tagged_with(tag_names, any: true)
                            .sum('favorite_count + retweet_count + reply_count + quote_count')

      previous_interactions = TwitterPost
                              .where('twitter_posts.posted_at >= ?', previous_start)
                              .where('twitter_posts.posted_at < ?', recent_start)
                              .tagged_with(tag_names, any: true)
                              .sum('favorite_count + retweet_count + reply_count + quote_count')

      return { velocity_percent: 0, direction: 'stable' } if previous_interactions.zero?

      velocity = ((recent_interactions - previous_interactions).to_f / previous_interactions * 100).round(1)

      {
        velocity_percent: velocity,
        recent_interactions: recent_interactions,
        previous_interactions: previous_interactions,
        trend: if velocity > 15
                 'alto'
               else
                 (velocity < -15 ? 'bajo' : 'moderado')
               end,
        direction: if velocity > 0
                     'up'
                   else
                     (velocity < 0 ? 'down' : 'stable')
                   end
      }
    end
  end

  # Performs twitter content half life behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def twitter_content_half_life(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_tw_content_half_life_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return if tag_names.empty?

      recent_posts = TwitterPost
                     .where(twitter_posts: { posted_at: start_time..end_time })
                     .where('favorite_count + retweet_count + reply_count + quote_count > 0')
                     .tagged_with(tag_names, any: true)
                     .order('twitter_posts.posted_at DESC')
                     .limit(100)

      return if recent_posts.empty?

      half_lives = []

      recent_posts.each do |post|
        age_in_hours = ((Time.current - post.posted_at) / 1.hour).to_i
        next if age_in_hours < 24

        total_interactions = post.favorite_count + post.retweet_count + post.reply_count + post.quote_count

        if total_interactions > 100
          estimated_half_life = 36
        elsif total_interactions > 50
          estimated_half_life = 24
        elsif total_interactions > 20
          estimated_half_life = 18
        else
          estimated_half_life = 12
        end

        half_lives << estimated_half_life
      end

      return if half_lives.empty?

      {
        median_hours: median(half_lives),
        average_hours: (half_lives.sum.to_f / half_lives.size).round(1),
        sample_size: half_lives.size
      }
    end
  end

  # Performs twitter temporal intelligence summary behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def twitter_temporal_intelligence_summary(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    {
      optimal_time: twitter_optimal_publishing_time(start_time: start_time, end_time: end_time),
      trend_velocity: twitter_trend_velocity(start_time: start_time, end_time: end_time),
      engagement_velocity: twitter_engagement_velocity(start_time: start_time, end_time: end_time),
      content_half_life: twitter_content_half_life(start_time: start_time, end_time: end_time),
      peak_hours: twitter_peak_publishing_times_by_hour(start_time: start_time, end_time: end_time).sort_by do |_, v|
        -v[:avg_engagement]
      end
                                                                                                   .first(3),
      peak_days: twitter_peak_publishing_times_by_day(start_time: start_time, end_time: end_time).sort_by do |_, v|
        -v[:avg_engagement]
      end
                                                                                                 .first(3)
    }
  end

  # ============================================
  # INSTAGRAM TEMPORAL INTELLIGENCE METHODS
  # ============================================

  # Performs instagram peak publishing times by hour behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def instagram_peak_publishing_times_by_hour(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_ig_peak_times_hour_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return {} if tag_names.empty?

      hourly_data = InstagramPost
                    .from(InstagramPost.table_name)
                    .where(instagram_posts: { posted_at: start_time..end_time })
                    .where('likes_count + comments_count > 0')
                    .tagged_with(tag_names, any: true)
                    .unscope(:select)
                    .group('HOUR(instagram_posts.posted_at)')
                    .select('HOUR(instagram_posts.posted_at) as hour, AVG(likes_count + comments_count) as avg_engagement, COUNT(*) as entry_count')

      result = {}
      hourly_data.each do |data|
        hour = data.hour.to_i
        result[hour] = { avg_engagement: data.avg_engagement.to_f.round(2), entry_count: data.entry_count }
      end
      result
    end
  end

  # Performs instagram peak publishing times by day behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def instagram_peak_publishing_times_by_day(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_ig_peak_times_day_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return {} if tag_names.empty?

      daily_data = InstagramPost
                   .from(InstagramPost.table_name)
                   .where(instagram_posts: { posted_at: start_time..end_time })
                   .where('likes_count + comments_count > 0')
                   .tagged_with(tag_names, any: true)
                   .unscope(:select)
                   .group('DAYOFWEEK(instagram_posts.posted_at)')
                   .select('DAYOFWEEK(instagram_posts.posted_at) as day, AVG(likes_count + comments_count) as avg_engagement, COUNT(*) as entry_count')

      result = {}
      day_names = %w[Domingo Lunes Martes Miércoles Jueves Viernes Sábado]

      daily_data.each do |data|
        day_num = data.day.to_i - 1
        result[day_names[day_num]] = {
          avg_engagement: data.avg_engagement.to_f.round(2),
          entry_count: data.entry_count,
          day_number: day_num
        }
      end
      result
    end
  end

  # Performs instagram engagement heatmap data behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def instagram_engagement_heatmap_data(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_ig_engagement_heatmap_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return [] if tag_names.empty?

      heatmap_data = InstagramPost
                     .from(InstagramPost.table_name)
                     .where(instagram_posts: { posted_at: start_time..end_time })
                     .where('likes_count + comments_count > 0')
                     .tagged_with(tag_names, any: true)
                     .unscope(:select)
                     .group('DAYOFWEEK(instagram_posts.posted_at)', 'HOUR(instagram_posts.posted_at)')
                     .select(
                       'DAYOFWEEK(instagram_posts.posted_at) as day',
                       'HOUR(instagram_posts.posted_at) as hour',
                       'AVG(likes_count + comments_count) as avg_engagement',
                       'COUNT(*) as entry_count'
                     )

      result = []
      day_names = %w[Domingo Lunes Martes Miércoles Jueves Viernes Sábado]

      heatmap_data.each do |data|
        day_num = data.day.to_i - 1
        hour_num = data.hour.to_i

        result << {
          day: day_names[day_num],
          day_number: day_num,
          hour: hour_num,
          avg_engagement: data.avg_engagement.to_f.round(2),
          entry_count: data.entry_count
        }
      end
      result
    end
  end

  # Performs instagram optimal publishing time behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def instagram_optimal_publishing_time(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_ig_optimal_time_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      heatmap = instagram_engagement_heatmap_data(start_time: start_time, end_time: end_time)
      return if heatmap.empty?

      best = heatmap.max_by { |d| d[:avg_engagement] }
      {
        day: best[:day],
        hour: best[:hour],
        avg_engagement: best[:avg_engagement],
        recommendation: "#{best[:day]} a las #{best[:hour]}:00 hrs"
      }
    end
  end

  # Performs instagram trend velocity behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def instagram_trend_velocity(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_ig_trend_velocity_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return { velocity_percent: 0, direction: 'stable' } if tag_names.empty?

      comparison_end = [end_time, Time.current].min
      recent_start = [comparison_end - 24.hours, start_time].max
      previous_start = [recent_start - 24.hours, start_time].max

      recent_count = InstagramPost
                     .where(instagram_posts: { posted_at: recent_start..comparison_end })
                     .tagged_with(tag_names, any: true)
                     .size

      previous_count = InstagramPost
                       .where('instagram_posts.posted_at >= ?', previous_start)
                       .where('instagram_posts.posted_at < ?', recent_start)
                       .tagged_with(tag_names, any: true)
                       .size

      return { velocity_percent: 0, direction: 'stable' } if previous_count.zero?

      velocity = ((recent_count - previous_count).to_f / previous_count * 100).round(1)

      {
        velocity_percent: velocity,
        recent_count: recent_count,
        previous_count: previous_count,
        trend: if velocity > 10
                 'creciendo'
               else
                 (velocity < -10 ? 'decreciendo' : 'estable')
               end,
        direction: if velocity > 0
                     'up'
                   else
                     (velocity < 0 ? 'down' : 'stable')
                   end
      }
    end
  end

  # Performs instagram engagement velocity behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def instagram_engagement_velocity(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_ig_engagement_velocity_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return { velocity_percent: 0, direction: 'stable' } if tag_names.empty?

      comparison_end = [end_time, Time.current].min
      recent_start = [comparison_end - 24.hours, start_time].max
      previous_start = [recent_start - 24.hours, start_time].max

      recent_interactions = InstagramPost
                            .where(instagram_posts: { posted_at: recent_start..comparison_end })
                            .tagged_with(tag_names, any: true)
                            .sum('likes_count + comments_count')

      previous_interactions = InstagramPost
                              .where('instagram_posts.posted_at >= ?', previous_start)
                              .where('instagram_posts.posted_at < ?', recent_start)
                              .tagged_with(tag_names, any: true)
                              .sum('likes_count + comments_count')

      return { velocity_percent: 0, direction: 'stable' } if previous_interactions.zero?

      velocity = ((recent_interactions - previous_interactions).to_f / previous_interactions * 100).round(1)

      {
        velocity_percent: velocity,
        recent_interactions: recent_interactions,
        previous_interactions: previous_interactions,
        trend: if velocity > 15
                 'alto'
               else
                 (velocity < -15 ? 'bajo' : 'moderado')
               end,
        direction: if velocity > 0
                     'up'
                   else
                     (velocity < 0 ? 'down' : 'stable')
                   end
      }
    end
  end

  # Performs instagram content half life behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def instagram_content_half_life(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_ig_content_half_life_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      tag_names = tags.pluck(:name)
      return if tag_names.empty?

      recent_posts = InstagramPost
                     .where(instagram_posts: { posted_at: start_time..end_time })
                     .where('likes_count + comments_count > 0')
                     .tagged_with(tag_names, any: true)
                     .order('instagram_posts.posted_at DESC')
                     .limit(100)

      return if recent_posts.empty?

      half_lives = []

      recent_posts.each do |post|
        age_in_hours = ((Time.current - post.posted_at) / 1.hour).to_i
        next if age_in_hours < 24

        total_interactions = post.likes_count + post.comments_count

        # Instagram content typically has a longer half-life than Twitter
        if total_interactions > 100
          estimated_half_life = 48  # 2 days for high engagement
        elsif total_interactions > 50
          estimated_half_life = 36  # 1.5 days
        elsif total_interactions > 20
          estimated_half_life = 24  # 1 day
        else
          estimated_half_life = 18  # 18 hours
        end

        half_lives << estimated_half_life
      end

      return if half_lives.empty?

      {
        median_hours: median(half_lives),
        average_hours: (half_lives.sum.to_f / half_lives.size).round(1),
        sample_size: half_lives.size
      }
    end
  end

  # Performs instagram temporal intelligence summary behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def instagram_temporal_intelligence_summary(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    {
      optimal_time: instagram_optimal_publishing_time(start_time: start_time, end_time: end_time),
      trend_velocity: instagram_trend_velocity(start_time: start_time, end_time: end_time),
      engagement_velocity: instagram_engagement_velocity(start_time: start_time, end_time: end_time),
      content_half_life: instagram_content_half_life(start_time: start_time, end_time: end_time),
      peak_hours: instagram_peak_publishing_times_by_hour(start_time: start_time, end_time: end_time).sort_by do |_, v|
        -v[:avg_engagement]
      end
                                                                                                     .first(3),
      peak_days: instagram_peak_publishing_times_by_day(start_time: start_time, end_time: end_time).sort_by do |_, v|
        -v[:avg_engagement]
      end
                                                                                                   .first(3)
    }
  end

  # ============================================
  # FACEBOOK SENTIMENT ANALYSIS METHODS
  # ============================================

  # Performs facebook sentiment summary behavior.
  #
  # @param start_time: DAYS_RANGE.days.ago [Object] argument supplied to the operation.
  # @param end_time: Time.zone.now [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def facebook_sentiment_summary(start_time: DAYS_RANGE.days.ago, end_time: Time.zone.now)
    Rails.cache.fetch(
      "topic_#{id}_fb_sentiment_v2_#{start_time.to_date}_#{end_time.to_date}",
      expires_in: 30.minutes
    ) do
      entries = FacebookEntry.for_topic(self, start_time:, end_time:).where('reactions_total_count > 0')

      return if entries.empty?

      # Calculate statistical validity (load to array to avoid groupdate issues)
      entries_array = entries.to_a
      total_reactions = entries_array.sum(&:reactions_total_count)
      total_posts = entries_array.size
      significant_posts = entries_array.count { |e| e.statistically_significant? }

      {
        average_sentiment: entries.average(:sentiment_score).to_f.round(2),
        sentiment_distribution: calculate_sentiment_distribution(entries),
        top_positive_posts: entries.positive_sentiment.includes(:page).order(sentiment_score: :desc).limit(5),
        top_negative_posts: entries.negative_sentiment.includes(:page).order(sentiment_score: :asc).limit(5),
        controversial_posts: entries.controversial.includes(:page).order(controversy_index: :desc).limit(5),
        sentiment_over_time: sentiment_over_time(entries),
        reaction_breakdown: aggregate_reaction_breakdown(entries),
        emotional_trends: emotional_intensity_analysis(entries),
        statistical_validity: {
          total_posts: total_posts,
          total_reactions: total_reactions,
          avg_reactions_per_post: (total_reactions.to_f / total_posts).round(1),
          statistically_significant_posts: significant_posts,
          significance_percentage: (significant_posts.to_f / total_posts * 100).round(1),
          overall_confidence: calculate_overall_confidence(entries)
        }
      }
    end
  end

  # Performs facebook sentiment trend behavior.
  #
  # @return [Object] operation result.
  def facebook_sentiment_trend
    Rails.cache.fetch("topic_#{id}_fb_sentiment_trend", expires_in: 30.minutes) do
      recent = FacebookEntry.for_topic(self, start_time: 24.hours.ago)
                            .where('reactions_total_count > 0')
                            .average(:sentiment_score).to_f

      previous = FacebookEntry.for_topic(self, start_time: 48.hours.ago, end_time: 24.hours.ago)
                              .where('reactions_total_count > 0')
                              .average(:sentiment_score).to_f

      # Return default values if no data
      if recent.zero? || previous.zero?
        return {
          trend: 'stable',
          change_percent: 0.0,
          recent_score: 0.0,
          previous_score: 0.0,
          direction: 'stable'
        }
      end

      change = ((recent - previous) / previous.abs * 100).round(1)

      {
        recent_score: recent.round(2),
        previous_score: previous.round(2),
        change_percent: change,
        trend: if change > 5
                 'improving'
               else
                 (change < -5 ? 'declining' : 'stable')
               end,
        direction: if change > 0
                     'up'
                   else
                     (change < 0 ? 'down' : 'stable')
                   end
      }
    end
  end

  # Performs calculate sentiment distribution behavior.
  #
  # @param entries [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def calculate_sentiment_distribution(entries)
    # Load entries into an array to avoid conflicts with groupdate gem
    entries_array = entries.to_a
    total = entries_array.size
    return {} if total.zero?

    # Count occurrences using Ruby
    counts = entries_array.group_by(&:sentiment_label).transform_values(&:count)

    # Map enum string keys to counts
    very_positive_count = counts['very_positive'] || 0
    positive_count = counts['positive'] || 0
    neutral_count = counts['neutral'] || 0
    negative_count = counts['negative'] || 0
    very_negative_count = counts['very_negative'] || 0

    {
      very_positive: {
        count: very_positive_count,
        percentage: (very_positive_count.to_f / total * 100).round(1)
      },
      positive: {
        count: positive_count,
        percentage: (positive_count.to_f / total * 100).round(1)
      },
      neutral: {
        count: neutral_count,
        percentage: (neutral_count.to_f / total * 100).round(1)
      },
      negative: {
        count: negative_count,
        percentage: (negative_count.to_f / total * 100).round(1)
      },
      very_negative: {
        count: very_negative_count,
        percentage: (very_negative_count.to_f / total * 100).round(1)
      }
    }
  end

  # Performs sentiment over time behavior.
  #
  # @param entries [Object] argument supplied to the operation.
  # @param format: '%d/%m' [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def sentiment_over_time(entries, format: '%d/%m')
    # Remove existing order to avoid conflicts with GROUP BY
    entries.reorder(nil)
           .group_by_day(:posted_at, format:)
           .average(:sentiment_score)
           .transform_values { |v| v.to_f.round(2) }
  end

  # Performs aggregate reaction breakdown behavior.
  #
  # @param entries [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def aggregate_reaction_breakdown(entries)
    {
      love: entries.sum(:reactions_love_count),
      haha: entries.sum(:reactions_haha_count),
      wow: entries.sum(:reactions_wow_count),
      like: entries.sum(:reactions_like_count),
      thankful: entries.sum(:reactions_thankful_count),
      sad: entries.sum(:reactions_sad_count),
      angry: entries.sum(:reactions_angry_count)
    }
  end

  # Performs emotional intensity analysis behavior.
  #
  # @param entries [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def emotional_intensity_analysis(entries)
    {
      average_intensity: Float(entries.average(:emotional_intensity) || 0).round(2),
      high_intensity_count: entries.where('emotional_intensity > ?', FacebookEntry::HIGH_EMOTION_THRESHOLD).count(:id),
      low_intensity_count: entries.where('emotional_intensity < ?', 20.0).count(:id)
    }
  end

  # Performs calculate overall confidence behavior.
  #
  # @param entries [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def calculate_overall_confidence(entries)
    # Calculate weighted average confidence based on reaction counts
    total_reactions = entries.sum(:reactions_total_count)
    return 0.0 if total_reactions.zero?

    weighted_confidence =
      entries.sum do |entry|
        entry.sentiment_confidence * entry.reactions_total_count
      end

    (weighted_confidence / total_reactions).round(2)
  end

  private

  # Performs remove words spaces behavior.
  #
  # @return [Object] operation result.
  def remove_words_spaces
    self.positive_words = positive_words.to_s.delete(' ')
    self.negative_words = negative_words.to_s.delete(' ')
  end

  # Helper method to calculate median
  # Performs median behavior.
  #
  # @param array [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def median(array)
    return if array.empty?

    sorted = array.sort
    mid = sorted.length / 2
    sorted.length.odd? ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2.0
  end
end

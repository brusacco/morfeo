# frozen_string_literal: true
# File: Tag Controller
#
# Defines the tag controller implementation.
#

# TagController provides application behavior for this part of Morfeo.
#
class TagController < ApplicationController
  include TagAuthorizable

  before_action :authenticate_user!
  before_action :set_tag, only: %i[show comments report pdf]
  before_action :authorize_tag_access!, only: %i[show comments report pdf]

  # Constants
  CACHE_DURATION = 30.minutes

  caches_action :show,
                :report,
                :pdf,
                expires_in: CACHE_DURATION,
                cache_path: proc { |c|
                  { tag_id: c.params[:id], user_id: c.current_user.id, days_range: c.params[:days_range] }
                }

  # Performs entries data behavior.
  #
  # @return [Object] operation result.
  def entries_data
    tag_id = params[:tag_id]
    date_filter = params[:date]
    polarity = params[:polarity]
    title = params[:title]

    date = Date.parse(date_filter) if date_filter.present?

    tag = Tag.find_by(id: tag_id)
    polarity = validate_polarity(polarity)

    if tag
      if title == 'true'
        entries = tag.title_list_entries
      else
        entries = tag.list_entries
      end

      entries = entries.where(published_at: date.all_day) if date

      entries = entries.where(polarity:) if polarity
    end

    case polarity
    when 'neutral', '0'
      polarityName = 'Neutral'
    when 'positive', '1'
      polarityName = 'Positiva'
    when 'negative', '2'
      polarityName = 'Negativa'
    else
      polarityName = 'Todas'
    end

    render partial: 'home/chart_entries',
           locals: {
             topic_entries: entries,
             entries_date: date,
             topic: tag.name,
             polarity: polarityName
           },
           layout: false
  end

  # Performs validate polarity behavior.
  #
  # @param polarity [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def validate_polarity(polarity)
    valid_polarities = %w[neutral positive negative 0 1 2]
    valid_polarities.include?(polarity) ? polarity : nil
  end

  # Performs show behavior.
  #
  # @return [Object] operation result.
  def show
    # @tag is set by set_tag before_action
    # Authorization checked by authorize_tag_access!
    @entries = @tag.list_entries.includes(:site, :tags)

    @total_entries = @entries.size
    @total_interactions = @entries.sum(:total_count)

    @comments = Comment.where(entry_id: @entries.select(:id))
    @comments_word_occurrences = @comments.word_occurrences

    text_analysis = @entries.text_occurrences
    @word_occurrences = text_analysis[:word_occurrences]
    @bigram_occurrences = text_analysis[:bigram_occurrences]

    # Remove ORDER BY clause before GROUP BY to avoid MySQL ONLY_FULL_GROUP_BY error
    polarity_counts = @entries.reorder(nil).group(:polarity).count
    @neutrals = polarity_counts['neutral'] || 0
    @positives = polarity_counts['positive'] || 0
    @negatives = polarity_counts['negative'] || 0

    @percentage_positives = safe_percentage(@positives, @entries.size)
    @percentage_negatives = safe_percentage(@negatives, @entries.size)
    @percentage_neutrals = safe_percentage(@neutrals, @entries.size)

    @promedio = @total_entries.zero? ? 0 : @total_interactions / @total_entries

    @most_interactions = @entries.order(total_count: :desc).limit(20)

    @title_entries = @tag.title_list_entries
    # Remove ORDER BY clause before GROUP BY to avoid MySQL ONLY_FULL_GROUP_BY error
    @title_chart_entries = @title_entries.reorder(nil).group_by_day(:published_at)
    @title_chart_entries_counts = @title_chart_entries.count
    @title_chart_entries_sums = @title_chart_entries.sum(:total_count)

    # Remove ORDER BY clause before GROUP BY to avoid MySQL ONLY_FULL_GROUP_BY error
    site_counts_by_name = @entries.reorder(nil).group('sites.name').count
    site_sums_by_name = @entries.reorder(nil).group('sites.name').sum(:total_count)

    # Prepare site data in format similar to topics for 2-column display
    site_name_counts = site_counts_by_name.sort_by { |_, count| -count }
                                          .first(12)
    site_name_interactions = site_sums_by_name.sort_by { |_, sum| -sum }
                                              .first(12)

    # Load Site objects with their data
    site_names = (site_name_counts.map(&:first) + site_name_interactions.map(&:first)).uniq
    sites_by_name = Site.where(name: site_names).index_by(&:name)

    # Build arrays with site objects (format: [{ site: site_object, name: site_name, count: count }])
    @site_top_counts =
      site_name_counts.map do |site_name, count|
        { site: sites_by_name[site_name], name: site_name, count: count }
      end

    @site_top_interactions =
      site_name_interactions.map do |site_name, interactions|
        { site: sites_by_name[site_name], name: site_name, interactions: interactions }
      end

    # Keep these for backward compatibility (used in "Distribución por Medios" section which will be removed)
    @site_counts = site_counts_by_name
    @site_sums = site_sums_by_name

    @tags = @entries.tag_counts_on(:tags).where.not(id: @tag.id).order('count desc').limit(50)

    @tags_interactions = Entry.joins(:tags)
                              .where(id: @entries.select(:id), tags: { id: @tags.map(&:id) })
                              .group('tags.name')
                              .order(Arel.sql('SUM(total_count) DESC'))
                              .sum(:total_count)
    @tags_count = {}
    @tags.each { |n| @tags_count[n.name] = n.count }

    # Sentiment data for charts (moved from view for performance)
    @sentiment_data = calculate_sentiment_data

    # Temporal Intelligence Data
    load_temporal_intelligence_data
  end

  # Performs comments behavior.
  #
  # @return [Object] operation result.
  def comments
    # @tag is set by set_tag before_action
    # Authorization checked by authorize_tag_access!
    @entries = Entry.enabled.includes(
      :site,
      :tags
    ).normal_range.joins(:site).tagged_with(@tag.name).has_image.order(published_at: :desc)

    @comments = Comment.where(entry_id: @entries.select(:id)).order(created_time: :desc)
    @comments_word_occurrences = @comments.word_occurrences
    # @comments_bigram_occurrences = @comments.bigram_occurrences

    @tm = TextMood.new(language: 'es', normalize_score: true)
  end

  # Performs report behavior.
  #
  # @return [Object] operation result.
  def report
    # @tag is set by set_tag before_action
    # Authorization checked by authorize_tag_access!
    @entries = Entry.enabled.includes(
      :site,
      :tags
    ).normal_range.joins(:site).tagged_with(@tag.name).has_image.order(published_at: :desc)
    @tags = @entries.tag_counts_on(:tags).order('count desc').limit(20)

    @tags_interactions = Entry.joins(:tags)
                              .where(id: @entries.select(:id), tags: { id: @tags.map(&:id) })
                              .group('tags.name')
                              .order(Arel.sql('SUM(total_count) DESC'))
                              .sum(:total_count)

    @tags_count = {}
    @tags.each { |n| @tags_count[n.name] = n.count }

    render layout: false
  end

  # Performs pdf behavior.
  #
  # @return [Object] operation result.
  def pdf
    # Get days_range from params, default to DAYS_RANGE if not provided or invalid
    @days_range = params[:days_range].presence&.to_i || DAYS_RANGE || 7

    # Use dedicated PDF service
    pdf_data = TagPdfServices::PdfService.call(tag: @tag, days_range: @days_range)

    # Assign data to instance variables for the PDF view
    assign_tag_data(pdf_data[:tag_data])
    assign_chart_data(pdf_data[:chart_data])
    assign_tags_and_words(pdf_data[:tags_and_words])
    assign_percentages(pdf_data[:percentages])

    # Initialize PDF presenter with all data
    @presenter = TagPdfPresenter.new(
      data: {
        tag_data: {
          entries_count: @entries_count,
          total_entries: @total_entries,
          entries_total_sum: @entries_total_sum,
          total_interactions: @total_interactions,
          entries_polarity_counts: @entries_polarity_counts,
          entries_polarity_sums: @entries_polarity_sums,
          site_counts: @site_counts,
          site_sums: @site_sums
        },
        chart_data: {
          chart_entries_counts: @chart_entries_counts,
          chart_entries_sums: @chart_entries_sums,
          chart_entries_sentiments_counts: @chart_entries_sentiments_counts,
          chart_entries_sentiments_sums: @chart_entries_sentiments_sums
        },
        tags_and_words: {
          tags_count: @tags_count,
          tags_interactions: @tags_interactions,
          word_occurrences: @word_occurrences,
          bigram_occurrences: @bigram_occurrences
        },
        percentages: {
          positives: @positives,
          neutrals: @neutrals,
          negatives: @negatives
        }
      },
      tag: @tag,
      days_range: @days_range
    )

    # Render with specific layout for PDF
    render layout: false
  end

  # Performs search behavior.
  #
  # @return [Object] operation result.
  def search
    query = params[:query].strip
    @tags = Tag.where('name LIKE?', "%#{query}%")
  end

  private

  # Performs set tag behavior.
  #
  # @return [Object] operation result.
  def set_tag
    @tag = Tag.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    redirect_to root_path, alert: 'Tag no encontrado.'
  end

  # Performs safe percentage behavior.
  #
  # @param numerator [Object] argument supplied to the operation.
  # @param denominator [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def safe_percentage(numerator, denominator)
    denominator.positive? ? (Float(numerator) / denominator * 100).round(0) : 0
  end

  # Assignment methods for PDF data
  # Performs assign tag data behavior.
  #
  # @param data [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def assign_tag_data(data)
    @tag_name = data[:tag_name]
    @entries = data[:entries]
    @entries_count = data[:entries_count]
    @entries_total_sum = data[:entries_total_sum]
    @entries_polarity_counts = data[:entries_polarity_counts]
    @entries_polarity_sums = data[:entries_polarity_sums]
    @site_counts = data[:site_counts]
    @site_sums = data[:site_sums]
    @total_entries = data[:total_entries]
    @total_interactions = data[:total_interactions]

    # For PDF - wrap @entries to provide pre-calculated grouped data
    return unless data[:entries_by_site_count] && data[:entries_by_site_sum] && data[:entries_by_site_id]

    entries_original = @entries
    by_site_count = data[:entries_by_site_count]
    by_site_sum = data[:entries_by_site_sum]
    by_site_id = data[:entries_by_site_id]
    total_sum = data[:entries_total_sum]

    @entries = Struct.new(:relation, :by_site_count, :by_site_sum, :by_site_id, :total_sum) do
      # Delegate most methods to the original relation
      # Performs method missing behavior.
      #
      # @param method [Object] argument supplied to the operation.
      # @param ... [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def method_missing(method, ...)
        relation.send(method, ...)
      end

      # Performs respond to missing? behavior.
      #
      # @param method [Object] argument supplied to the operation.
      # @param include_private [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def respond_to_missing?(method, include_private = false)
        relation.respond_to?(method, include_private) || super
      end

      # Override group to return pre-calculated data
      # Performs group behavior.
      #
      # @param column [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def group(column)
        TagController::GroupProxy.new(by_site_count, by_site_sum, by_site_id, column)
      end

      # Override sum to return pre-calculated total when called directly
      # Performs sum behavior.
      #
      # @param field [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def sum(field = nil)
        if [:total_count, 'total_count'].include?(field)
          total_sum
        else
          relation.sum(field)
        end
      end
    end.new(entries_original, by_site_count, by_site_sum, by_site_id, total_sum)
  end

  # Performs assign chart data behavior.
  #
  # @param data [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def assign_chart_data(data)
    @chart_entries_counts = data[:chart_entries_counts]
    @chart_entries_sums = data[:chart_entries_sums]
    @chart_entries_sentiments_counts = data[:chart_entries_sentiments_counts]
    @chart_entries_sentiments_sums = data[:chart_entries_sentiments_sums]
    @title_chart_entries_counts = data[:title_chart_entries_counts]
    @title_chart_entries_sums = data[:title_chart_entries_sums]

    # For PDF - create objects that respond to count and sum methods for chartkick
    if data[:title_chart_entries_count_data] && data[:title_chart_entries_sum_data]
      @title_chart_entries = create_chart_object(
        data[:title_chart_entries_count_data],
        data[:title_chart_entries_sum_data]
      )
    end

    return unless data[:chart_entries_sentiments_count_data] && data[:chart_entries_sentiments_sum_data]

    @chart_entries_sentiments = create_chart_object(
      data[:chart_entries_sentiments_count_data],
      data[:chart_entries_sentiments_sum_data]
    )
  end

  # Performs create chart object behavior.
  #
  # @param count_data [Object] argument supplied to the operation.
  # @param sum_data [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def create_chart_object(count_data, sum_data)
    Struct.new(:count_data, :sum_data) do
      # Performs count behavior.
      #
      # @return [Object] operation result.
      def count(*)
        count_data
      end

      # Performs sum behavior.
      #
      # @return [Object] operation result.
      def sum(*)
        sum_data
      end
    end.new(count_data, sum_data)
  end

  # Performs assign percentages behavior.
  #
  # @param data [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def assign_percentages(data)
    @percentage_positives = data[:percentage_positives]
    @percentage_negatives = data[:percentage_negatives]
    @percentage_neutrals = data[:percentage_neutrals]
    @promedio = data[:promedio]
    @most_interactions = data[:most_interactions]
    @neutrals = data[:neutrals]
    @positives = data[:positives]
    @negatives = data[:negatives]
  end

  # Performs assign tags and words behavior.
  #
  # @param data [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def assign_tags_and_words(data)
    @word_occurrences = data[:word_occurrences]
    @bigram_occurrences = data[:bigram_occurrences]
    @report = data[:report]
    @comments = data[:comments]
    @comments_word_occurrences = data[:comments_word_occurrences]
    @positive_words = data[:positive_words]
    @negative_words = data[:negative_words]
    @tags = data[:tags]
    @tags_interactions = data[:tags_interactions]
    @tags_count = data[:tags_count]
  end

  # Helper class for grouped data in PDF
  class GroupProxy
    attr_reader :count_data, :sum_data, :id_data, :column

    # Performs initialize behavior.
    #
    # @param count_data [Object] argument supplied to the operation.
    # @param sum_data [Object] argument supplied to the operation.
    # @param id_data [Object] argument supplied to the operation.
    # @param column [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def initialize(count_data, sum_data, id_data, column)
      @count_data = count_data
      @sum_data = sum_data
      @id_data = id_data
      @column = column
    end

    # Performs count behavior.
    #
    # @return [Object] operation result.
    def count(*)
      column == 'sites.id' ? id_data : count_data
    end

    # Performs sum behavior.
    #
    # @param _field [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def sum(_field)
      sum_data
    end
  end

  # Performs load temporal intelligence data behavior.
  #
  # @return [Object] operation result.
  def load_temporal_intelligence_data
    begin
      @temporal_summary = calculate_temporal_summary
    rescue StandardError => e
      Rails.logger.error "❌ Error loading temporal_summary: #{e.class} - #{e.message}"
      @temporal_summary = nil
    end

    begin
      @optimal_time = calculate_optimal_publishing_time
    rescue StandardError => e
      Rails.logger.error "❌ Error loading optimal_time: #{e.message}"
      @optimal_time = nil
    end

    begin
      @trend_velocity = calculate_trend_velocity
    rescue StandardError => e
      Rails.logger.error "❌ Error loading trend_velocity: #{e.message}"
      @trend_velocity = { velocity_percent: 0, direction: 'stable' }
    end

    begin
      @engagement_velocity = calculate_engagement_velocity
    rescue StandardError => e
      Rails.logger.error "❌ Error loading engagement_velocity: #{e.message}"
      @engagement_velocity = { velocity_percent: 0, direction: 'stable' }
    end

    begin
      @content_half_life = calculate_content_half_life
    rescue StandardError => e
      Rails.logger.error "❌ Error loading content_half_life: #{e.message}"
      @content_half_life = nil
    end

    begin
      @peak_hours = calculate_peak_hours
    rescue StandardError => e
      Rails.logger.error "❌ Error loading peak_hours: #{e.message}"
      @peak_hours = {}
    end

    begin
      @peak_days = calculate_peak_days
    rescue StandardError => e
      Rails.logger.error "❌ Error loading peak_days: #{e.message}"
      @peak_days = {}
    end

    begin
      @heatmap_data = calculate_heatmap_data
    rescue StandardError => e
      Rails.logger.error "❌ Error loading heatmap_data: #{e.message}"
      @heatmap_data = []
    end
  end

  # Performs calculate temporal summary behavior.
  #
  # @return [Object] operation result.
  def calculate_temporal_summary
    return if @entries.empty?

    {
      total_entries: @total_entries,
      total_interactions: @total_interactions,
      avg_interactions: @promedio
    }
  end

  # Performs calculate optimal publishing time behavior.
  #
  # @return [Object] operation result.
  def calculate_optimal_publishing_time
    return if @entries.empty?

    # Group by day of week and hour
    by_time = @entries.group_by { |e| [e.published_at.strftime('%A'), e.published_at.hour] }

    return if by_time.empty?

    # Calculate average engagement for each time slot
    time_stats =
      by_time.map do |(day, hour), entries|
        {
          day: day,
          hour: hour,
          avg_engagement: entries.sum(&:total_count).to_f / entries.size,
          entry_count: entries.size
        }
      end

    # Find the best time (minimum 3 entries required)
    best = time_stats.select { |s| s[:entry_count] >= 3 }
                     .max_by { |s| s[:avg_engagement] }

    best || time_stats.max_by { |s| s[:avg_engagement] }
  end

  # Performs calculate trend velocity behavior.
  #
  # @return [Object] operation result.
  def calculate_trend_velocity
    recent_entries = @entries.where('published_at >= ?', 24.hours.ago)
    previous_entries = @entries.where('published_at >= ? AND published_at < ?', 48.hours.ago, 24.hours.ago)

    recent_count = recent_entries.count
    previous_count = previous_entries.count

    if previous_count.zero?
      return {
        velocity_percent: 0,
        direction: 'stable',
        trend: 'estable',
        recent_count: recent_count
      }
    end

    velocity_percent = ((recent_count - previous_count).to_f / previous_count * 100).round(1)

    direction =
      if velocity_percent > 10
        'up'
      elsif velocity_percent < -10
        'down'
      else
        'stable'
      end

    trend =
      case direction
      when 'up' then 'al alza'
      when 'down' then 'a la baja'
      else 'estable'
      end

    {
      velocity_percent: velocity_percent,
      direction: direction,
      trend: trend,
      recent_count: recent_count,
      previous_count: previous_count
    }
  end

  # Performs calculate engagement velocity behavior.
  #
  # @return [Object] operation result.
  def calculate_engagement_velocity
    recent_entries = @entries.where('published_at >= ?', 24.hours.ago)
    previous_entries = @entries.where('published_at >= ? AND published_at < ?', 48.hours.ago, 24.hours.ago)

    recent_interactions = recent_entries.sum(:total_count)
    previous_interactions = previous_entries.sum(:total_count)

    if previous_interactions.zero?
      return {
        velocity_percent: 0,
        direction: 'stable',
        trend: 'estable',
        recent_interactions: recent_interactions
      }
    end

    velocity_percent = ((recent_interactions - previous_interactions).to_f / previous_interactions * 100).round(1)

    direction =
      if velocity_percent > 10
        'up'
      elsif velocity_percent < -10
        'down'
      else
        'stable'
      end

    trend =
      case direction
      when 'up' then 'creciendo'
      when 'down' then 'decreciendo'
      else 'estable'
      end

    {
      velocity_percent: velocity_percent,
      direction: direction,
      trend: trend,
      recent_interactions: recent_interactions,
      previous_interactions: previous_interactions
    }
  end

  # Performs calculate content half life behavior.
  #
  # @return [Object] operation result.
  def calculate_content_half_life
    return if @entries.empty?

    # Calculate time differences between entries
    sorted_entries = @entries.order(:published_at)
    return if sorted_entries.count < 2

    # Calculate median hours between entries
    time_diffs = []
    sorted_entries.each_cons(2) do |a, b|
      hours_diff = ((b.published_at - a.published_at) / 1.hour).round
      time_diffs << hours_diff if hours_diff > 0
    end

    return if time_diffs.empty?

    median_hours = time_diffs.sort[time_diffs.length / 2]

    {
      median_hours: median_hours,
      sample_size: sorted_entries.count
    }
  end

  # Performs calculate peak hours behavior.
  #
  # @return [Object] operation result.
  def calculate_peak_hours
    return {} if @entries.empty?

    by_hour = @entries.group_by { |e| e.published_at.hour }

    by_hour.transform_values do |entries|
      {
        entry_count: entries.size,
        total_engagement: entries.sum(&:total_count),
        avg_engagement: entries.sum(&:total_count).to_f / entries.size
      }
    end
  end

  # Performs calculate peak days behavior.
  #
  # @return [Object] operation result.
  def calculate_peak_days
    return {} if @entries.empty?

    day_names = %w[Domingo Lunes Martes Miércoles Jueves Viernes Sábado]

    by_day = @entries.group_by { |e| day_names[e.published_at.wday] }

    by_day.transform_values do |entries|
      {
        entry_count: entries.size,
        total_engagement: entries.sum(&:total_count),
        avg_engagement: entries.sum(&:total_count).to_f / entries.size
      }
    end.sort_by { |day, _| day_names.index(day) }
          .to_h
  end

  # Performs calculate heatmap data behavior.
  #
  # @return [Object] operation result.
  def calculate_heatmap_data
    return [] if @entries.empty?

    # Group by day of week (0-6) and hour (0-23)
    heatmap = @entries.group_by { |e| [e.published_at.wday, e.published_at.hour] }

    heatmap.map do |(day, hour), entries|
      {
        day_number: day,
        hour: hour,
        entry_count: entries.size,
        total_engagement: entries.sum(&:total_count),
        avg_engagement: (entries.sum(&:total_count).to_f / entries.size).round(1)
      }
    end
  end

  # Calculate sentiment data for charts
  # Moved from view for better performance and separation of concerns
  # @return [Hash] Sentiment counts and sums grouped by day
  def calculate_sentiment_data
    entries_with_sentiment = @entries.where.not(polarity: nil).reorder(nil)

    {
      counts: entries_with_sentiment.group(:polarity).group_by_day(:published_at).count,
      sums: entries_with_sentiment.group(:polarity).group_by_day(:published_at).sum(:total_count)
    }
  end
end

# frozen_string_literal: true
# File: General Dashboard Presenter
#
# Defines the general dashboard presenter implementation.
#

# Presenter for General Dashboard (cross-channel analytics)
# Encapsulates CEO-level reporting logic combining Digital, Facebook, Twitter, and Instagram data
class GeneralDashboardPresenter
  include ActionView::Helpers::NumberHelper
  include PdfConstants

  attr_reader :data, :topic, :start_date, :end_date

  # Initialize presenter with aggregated dashboard data
  #
  # @param data [Hash] Data from GeneralDashboardServices::AggregatorService
  # @param topic [Topic] The topic being analyzed
  # @param start_date [DateTime] Start of analysis period
  # @param end_date [DateTime] End of analysis period
  def initialize(data:, topic: nil, start_date: nil, end_date: nil)
    @data = data
    @topic = topic
    @start_date = start_date
    @end_date = end_date
  end

  # === Executive Summary Methods ===

  # Performs executive summary behavior.
  #
  # @return [Object] operation result.
  def executive_summary
    data[:executive_summary] || {}
  end

  # Performs total mentions behavior.
  #
  # @return [Object] operation result.
  def total_mentions
    executive_summary[:total_mentions] || 0
  end

  # Performs total interactions behavior.
  #
  # @return [Object] operation result.
  def total_interactions
    executive_summary[:total_interactions] || 0
  end

  # Performs total reach behavior.
  #
  # @return [Object] operation result.
  def total_reach
    executive_summary[:total_reach] || 0
  end

  # Performs average sentiment behavior.
  #
  # @return [Object] operation result.
  def average_sentiment
    executive_summary[:average_sentiment] || 0
  end

  # Performs formatted total mentions behavior.
  #
  # @return [Object] operation result.
  def formatted_total_mentions
    number_with_delimiter(total_mentions, delimiter: NUMBER_DELIMITER)
  end

  # Performs formatted total interactions behavior.
  #
  # @return [Object] operation result.
  def formatted_total_interactions
    number_with_delimiter(total_interactions, delimiter: NUMBER_DELIMITER)
  end

  # Performs formatted total reach behavior.
  #
  # @return [Object] operation result.
  def formatted_total_reach
    number_with_delimiter(total_reach, delimiter: NUMBER_DELIMITER)
  end

  # Performs formatted average sentiment behavior.
  #
  # @return [Object] operation result.
  def formatted_average_sentiment
    format('%.2f', average_sentiment)
  end

  # === Channel Performance Methods ===

  # Performs channel performance behavior.
  #
  # @return [Object] operation result.
  def channel_performance
    data[:channel_performance] || {}
  end

  # Performs digital performance behavior.
  #
  # @return [Object] operation result.
  def digital_performance
    channel_performance[:digital] || default_channel_data
  end

  # Performs facebook performance behavior.
  #
  # @return [Object] operation result.
  def facebook_performance
    channel_performance[:facebook] || default_channel_data
  end

  # Performs twitter performance behavior.
  #
  # @return [Object] operation result.
  def twitter_performance
    channel_performance[:twitter] || default_channel_data
  end

  # Performs instagram performance behavior.
  #
  # @return [Object] operation result.
  def instagram_performance
    channel_performance[:instagram] || default_channel_data
  end

  # Performs dominant channel behavior.
  #
  # @return [Object] operation result.
  def dominant_channel
    performances = {
      digital: digital_performance[:mentions],
      facebook: facebook_performance[:mentions],
      twitter: twitter_performance[:mentions],
      instagram: instagram_performance[:mentions]
    }
    performances.max_by { |_k, v| v }
                &.first || :digital
  end

  # Performs dominant channel name behavior.
  #
  # @return [Object] operation result.
  def dominant_channel_name
    I18n.t("pdf.channels.#{dominant_channel}")
  end

  # === Sentiment Analysis Methods ===

  # Performs sentiment analysis behavior.
  #
  # @return [Object] operation result.
  def sentiment_analysis
    data[:sentiment_analysis] || {}
  end

  # Performs overall sentiment behavior.
  #
  # @return [Object] operation result.
  def overall_sentiment
    sentiment_analysis[:overall] || {}
  end

  # Performs sentiment distribution behavior.
  #
  # @return [Object] operation result.
  def sentiment_distribution
    overall_sentiment[:distribution] || { positive: 0, neutral: 0, negative: 0 }
  end

  # Performs positive percentage behavior.
  #
  # @return [Object] operation result.
  def positive_percentage
    sentiment_distribution[:positive] || 0
  end

  # Performs neutral percentage behavior.
  #
  # @return [Object] operation result.
  def neutral_percentage
    sentiment_distribution[:neutral] || 0
  end

  # Performs negative percentage behavior.
  #
  # @return [Object] operation result.
  def negative_percentage
    sentiment_distribution[:negative] || 0
  end

  # Performs sentiment trend behavior.
  #
  # @return [Object] operation result.
  def sentiment_trend
    overall_sentiment[:trend] || 'stable'
  end

  # Performs sentiment trend label behavior.
  #
  # @return [Object] operation result.
  def sentiment_trend_label
    case sentiment_trend
    when 'improving' then '📈 Mejorando'
    when 'declining' then '📉 Declinando'
    else '➡️ Estable'
    end
  end

  # === Reach Analysis Methods ===

  # Performs reach analysis behavior.
  #
  # @return [Object] operation result.
  def reach_analysis
    data[:reach_analysis] || {}
  end

  # Performs estimated total reach behavior.
  #
  # @return [Object] operation result.
  def estimated_total_reach
    reach_analysis[:estimated_total] || 0
  end

  # Performs reach by channel behavior.
  #
  # @return [Object] operation result.
  def reach_by_channel
    reach_analysis[:by_channel] || {}
  end

  # Performs reach breakdown behavior.
  #
  # @return [Object] operation result.
  def reach_breakdown
    [
      {
        channel: I18n.t('pdf.channels.digital'),
        reach: reach_by_channel[:digital] || 0,
        color: DIGITAL_PRIMARY_COLOR,
        estimated: estimated_reach?(:digital)
      },
      {
        channel: I18n.t('pdf.channels.facebook'),
        reach: reach_by_channel[:facebook] || 0,
        color: FACEBOOK_PRIMARY_COLOR,
        estimated: estimated_reach?(:facebook)
      },
      {
        channel: I18n.t('pdf.channels.twitter'),
        reach: reach_by_channel[:twitter] || 0,
        color: TWITTER_PRIMARY_COLOR,
        estimated: estimated_reach?(:twitter)
      }
    ]
  end

  # === Competitive Analysis Methods ===

  # Performs competitive analysis behavior.
  #
  # @return [Object] operation result.
  def competitive_analysis
    data[:competitive_analysis] || {}
  end

  # Performs share of voice behavior.
  #
  # @return [Object] operation result.
  def share_of_voice
    competitive_analysis[:share_of_voice] || 0
  end

  # Performs formatted share of voice behavior.
  #
  # @return [Object] operation result.
  def formatted_share_of_voice
    "#{share_of_voice.round(1)}%"
  end

  # Performs share of voice status behavior.
  #
  # @return [Object] operation result.
  def share_of_voice_status
    case share_of_voice
    when 0...5 then { label: 'Muy Baja', color: '#ef4444' }
    when 5...15 then { label: 'Baja', color: '#f59e0b' }
    when 15...30 then { label: 'Buena', color: '#10b981' }
    when 30...50 then { label: 'Fuerte', color: '#10b981' }
    else { label: 'Dominante', color: '#10b981' }
    end
  end

  # === Temporal Intelligence Methods ===

  # Performs temporal intelligence behavior.
  #
  # @return [Object] operation result.
  def temporal_intelligence
    data[:temporal_intelligence] || {}
  end

  # Performs peak hours behavior.
  #
  # @return [Object] operation result.
  def peak_hours
    temporal_intelligence[:peak_hours] || []
  end

  # Performs peak days behavior.
  #
  # @return [Object] operation result.
  def peak_days
    temporal_intelligence[:peak_days] || []
  end

  # Performs peak hour text behavior.
  #
  # @return [Object] operation result.
  def peak_hour_text
    if peak_hours.any?
      hours = peak_hours.first(3).map { |h| "#{h}:00" }
                        .join(', ')
      "Horas pico: #{hours}"
    else
      'No hay datos suficientes'
    end
  end

  # Performs peak day text behavior.
  #
  # @return [Object] operation result.
  def peak_day_text
    if peak_days.any?
      days_map = {
        0 => 'Domingo',
        1 => 'Lunes',
        2 => 'Martes',
        3 => 'Miércoles',
        4 => 'Jueves',
        5 => 'Viernes',
        6 => 'Sábado'
      }
      days = peak_days.first(3).map { |d| days_map[d] }
                      .join(', ')
      "Días pico: #{days}"
    else
      'No hay datos suficientes'
    end
  end

  # === Top Content Methods ===

  # Performs top content behavior.
  #
  # @return [Object] operation result.
  def top_content
    data[:top_content] || {}
  end

  # Performs top digital entries behavior.
  #
  # @return [Object] operation result.
  def top_digital_entries
    (top_content[:digital] || []).first(MAX_TOP_POSTS_PDF)
  end

  # Performs top facebook posts behavior.
  #
  # @return [Object] operation result.
  def top_facebook_posts
    (top_content[:facebook] || []).first(MAX_TOP_POSTS_PDF)
  end

  # Performs top twitter posts behavior.
  #
  # @return [Object] operation result.
  def top_twitter_posts
    (top_content[:twitter] || []).first(MAX_TOP_POSTS_PDF)
  end

  # Performs has digital content? behavior.
  #
  # @return [Object] operation result.
  def has_digital_content?
    top_digital_entries.any?
  end

  # Performs has facebook content? behavior.
  #
  # @return [Object] operation result.
  def has_facebook_content?
    top_facebook_posts.any?
  end

  # Performs has twitter content? behavior.
  #
  # @return [Object] operation result.
  def has_twitter_content?
    top_twitter_posts.any?
  end

  # === Word Analysis Methods ===

  # Performs word analysis behavior.
  #
  # @return [Object] operation result.
  def word_analysis
    data[:word_analysis] || {}
  end

  # Performs top words behavior.
  #
  # @return [Object] operation result.
  def top_words
    (word_analysis[:top_words] || []).first(MAX_WORDS_DISPLAY)
  end

  # Performs top bigrams behavior.
  #
  # @return [Object] operation result.
  def top_bigrams
    (word_analysis[:top_bigrams] || []).first(MAX_BIGRAMS_DISPLAY)
  end

  # Performs has word analysis? behavior.
  #
  # @return [Object] operation result.
  def has_word_analysis?
    top_words.any? || top_bigrams.any?
  end

  # === Recommendations Methods ===

  # Performs recommendations behavior.
  #
  # @return [Object] operation result.
  def recommendations
    recs = data[:recommendations]
    return [] unless recs.present?

    # Handle both array and hash formats
    return recs if recs.is_a?(Array)

    []
  end

  # Performs has recommendations? behavior.
  #
  # @return [Object] operation result.
  def has_recommendations?
    recommendations.any?
  end

  # Performs actionable recommendations behavior.
  #
  # @return [Object] operation result.
  def actionable_recommendations
    return [] unless recommendations.is_a?(Array)

    # Filter high priority recommendations if they have that structure
    high_priority =
      recommendations.select do |rec|
        rec.is_a?(Hash) && rec[:priority] == 'high'
      end

    # If no high priority found, return first 5
    high_priority.any? ? high_priority.first(5) : recommendations.first(5)
  end

  private

  # Performs estimated reach? behavior.
  #
  # @param channel [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def estimated_reach?(channel)
    reach_analysis.fetch(:estimated_channels, {}).fetch(channel, false)
  end

  public

  # === Chart Data Methods ===

  # Performs channel mentions chart data behavior.
  #
  # @return [Object] operation result.
  def channel_mentions_chart_data
    {
      I18n.t('pdf.channels.digital') => digital_performance[:mentions],
      I18n.t('pdf.channels.facebook') => facebook_performance[:mentions],
      I18n.t('pdf.channels.twitter') => twitter_performance[:mentions],
      I18n.t('pdf.channels.instagram') => instagram_performance[:mentions]
    }
  end

  # Performs channel interactions chart data behavior.
  #
  # @return [Object] operation result.
  def channel_interactions_chart_data
    {
      I18n.t('pdf.channels.digital') => digital_performance[:interactions],
      I18n.t('pdf.channels.facebook') => facebook_performance[:interactions],
      I18n.t('pdf.channels.twitter') => twitter_performance[:interactions],
      I18n.t('pdf.channels.instagram') => instagram_performance[:interactions]
    }
  end

  # Performs channel reach chart data behavior.
  #
  # @return [Object] operation result.
  def channel_reach_chart_data
    {
      I18n.t('pdf.channels.digital') => digital_performance[:reach],
      I18n.t('pdf.channels.facebook') => facebook_performance[:reach],
      I18n.t('pdf.channels.twitter') => twitter_performance[:reach]
    }
  end

  # Performs sentiment distribution chart data behavior.
  #
  # @return [Object] operation result.
  def sentiment_distribution_chart_data
    {
      I18n.t('sentiment.positive') => sentiment_distribution[:positive],
      I18n.t('sentiment.neutral') => sentiment_distribution[:neutral],
      I18n.t('sentiment.negative') => sentiment_distribution[:negative]
    }
  end

  # Performs share of voice chart data behavior.
  #
  # @return [Object] operation result.
  def share_of_voice_chart_data
    {
      topic.name => share_of_voice,
      'Otros Tópicos' => (100 - share_of_voice)
    }
  end

  # === KPI Metrics for PDF ===

  # Performs kpi metrics behavior.
  #
  # @return [Object] operation result.
  def kpi_metrics
    [
      {
        label: I18n.t('pdf.metrics.total_mentions'),
        value: formatted_total_mentions,
        icon: '📊',
        color: '#1e3a8a'
      },
      {
        label: I18n.t('pdf.metrics.interactions'),
        value: formatted_total_interactions,
        icon: '💬',
        color: '#10b981'
      },
      {
        label: 'Alcance potencial total',
        value: formatted_total_reach,
        icon: '🎯',
        color: '#f59e0b'
      },
      {
        label: I18n.t('pdf.metrics.sentiment'),
        value: formatted_average_sentiment,
        icon: sentiment_emoji,
        color: sentiment_color
      }
    ]
  end

  # Performs channel performance metrics behavior.
  #
  # @return [Object] operation result.
  def channel_performance_metrics
    [
      {
        channel: I18n.t('pdf.channels.digital'),
        mentions: digital_performance[:mentions],
        interactions: digital_performance[:interactions],
        reach: digital_performance[:reach],
        color: DIGITAL_PRIMARY_COLOR
      },
      {
        channel: I18n.t('pdf.channels.facebook'),
        mentions: facebook_performance[:mentions],
        interactions: facebook_performance[:interactions],
        reach: facebook_performance[:reach],
        color: FACEBOOK_PRIMARY_COLOR
      },
      {
        channel: I18n.t('pdf.channels.twitter'),
        mentions: twitter_performance[:mentions],
        interactions: twitter_performance[:interactions],
        reach: twitter_performance[:reach],
        color: TWITTER_PRIMARY_COLOR
      },
      {
        channel: I18n.t('pdf.channels.instagram'),
        mentions: instagram_performance[:mentions],
        interactions: instagram_performance[:interactions],
        metric_label: 'Visualizaciones',
        metric_value: instagram_performance[:views],
        color: INSTAGRAM_PRIMARY_COLOR
      }
    ]
  end

  # === Helper Methods ===

  # Performs period description behavior.
  #
  # @return [Object] operation result.
  def period_description
    return I18n.t('pdf.period.analyzed_period') unless start_date && end_date

    days = ((end_date - start_date) / 1.day).round
    I18n.t('pdf.period.last_n_days', count: days)
  end

  # Performs sentiment emoji behavior.
  #
  # @return [Object] operation result.
  def sentiment_emoji
    case average_sentiment
    when 0.5..Float::INFINITY then '😊'
    when -0.5..0.5 then '😐'
    else '☹️'
    end
  end

  # Performs sentiment color behavior.
  #
  # @return [Object] operation result.
  def sentiment_color
    case average_sentiment
    when 0.5..Float::INFINITY then SENTIMENT_POSITIVE_COLOR
    when -0.5..0.5 then SENTIMENT_NEUTRAL_COLOR
    else SENTIMENT_NEGATIVE_COLOR
    end
  end

  # Performs sentiment text behavior.
  #
  # @return [Object] operation result.
  def sentiment_text
    case average_sentiment
    when 0.5..Float::INFINITY then 'positivo'
    when -0.5..0.5 then 'neutral'
    else 'negativo'
    end
  end

  private

  # Performs default channel data behavior.
  #
  # @return [Object] operation result.
  def default_channel_data
    {
      mentions: 0,
      interactions: 0,
      reach: 0,
      average_interactions: 0
    }
  end
end

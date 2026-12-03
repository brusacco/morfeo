# frozen_string_literal: true
# File: Facebook Entry
#
# Defines the facebook entry implementation.
#

# FacebookEntry provides application behavior for this part of Morfeo.
#
class FacebookEntry < ApplicationRecord
  include WithAnyTagIds

  # TEXT_ANALYSIS_LIMIT stores configuration or implementation state.
  #
  TEXT_ANALYSIS_LIMIT = 500
  # FACEBOOK_BASE_REACH_RATE stores configuration or implementation state.
  #
  FACEBOOK_BASE_REACH_RATE = 0.01
  # FACEBOOK_ENGAGEMENT_FACTOR stores configuration or implementation state.
  #
  FACEBOOK_ENGAGEMENT_FACTOR = 10.0
  # FACEBOOK_ENGAGEMENT_RATE_CAP stores configuration or implementation state.
  #
  FACEBOOK_ENGAGEMENT_RATE_CAP = 0.03

  belongs_to :page
  belongs_to :entry, optional: true
  acts_as_taggable_on :tags

  validates :facebook_post_id, presence: true, uniqueness: true
  validates :page, presence: true
  validates :posted_at, presence: true

  before_save :calculate_views_count
  before_save :calculate_sentiment_analysis, if: :reactions_changed?

  # Sentiment labels enum
  enum :sentiment_label, { very_negative: 0, negative: 1, neutral: 2, positive: 3, very_positive: 4 }

  # Sentiment weights based on research
  SENTIMENT_WEIGHTS = {
    reactions_like_count: 0.5,
    reactions_love_count: 2.0,
    reactions_haha_count: 1.5,
    reactions_wow_count: 1.0,
    reactions_sad_count: -1.5,
    reactions_angry_count: -2.0,
    reactions_thankful_count: 2.0
  }.freeze

  scope :recent, -> { order(posted_at: :desc) }
  scope :linked, -> { where.not(entry_id: nil) }
  scope :unlinked, -> { where(entry_id: nil) }
  scope :with_url, -> { where.not(attachment_target_url: nil).or(where.not(attachment_url: nil)) }
  scope :for_page,
        lambda { |page_uid|
          joins(:page).where(pages: { uid: page_uid })
        }
  scope :within_range,
        lambda { |start_time, end_time|
          where(posted_at: start_time..end_time)
        }
  scope :for_tags,
        lambda { |tag_names|
          tag_names.present? ? tagged_with(tag_names, any: true) : all
        }

  # Sentiment thresholds
  CONTROVERSY_THRESHOLD = 0.6 # Posts with >60% polarization
  # HIGH_EMOTION_THRESHOLD stores configuration or implementation state.
  #
  HIGH_EMOTION_THRESHOLD = 50.0 # Emotional reactions > 50% of total
  # STATISTICAL_SIGNIFICANCE_THRESHOLD stores configuration or implementation state.
  #
  STATISTICAL_SIGNIFICANCE_THRESHOLD = 30 # Minimum reactions for statistical validity

  # Sentiment scopes
  scope :positive_sentiment, -> { where(sentiment_label: %i[positive very_positive]) }
  scope :negative_sentiment, -> { where(sentiment_label: %i[negative very_negative]) }
  scope :neutral_sentiment, -> { where(sentiment_label: :neutral) }
  scope :controversial, -> { where('controversy_index > ?', CONTROVERSY_THRESHOLD) }
  scope :high_emotion, -> { where('emotional_intensity > ?', HIGH_EMOTION_THRESHOLD) }

  # Performs for topic behavior.
  #
  # @return [Object] operation result.
  def self.for_topic(
    topic,
    start_time: DAYS_RANGE.days.ago.beginning_of_day,
    end_time: Time.zone.now.end_of_day,
    tag_names: nil,
    tag_ids: nil
  )
    if tag_ids.present?
      return within_range(start_time, end_time).includes(page: :site).recent.with_any_tag_ids(tag_ids, context: :tags)
    end

    tag_names ||= topic.tags.pluck(:name)
    for_tags(tag_names).within_range(start_time, end_time).includes(page: :site).recent
  end

  # Performs grouped counts behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @param format: '%d/%m' [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.grouped_counts(scope = all, format: '%d/%m')
    scope.except(:includes).reorder(nil).group_by_day(:posted_at, format:).count(:id)
  end

  # Performs grouped interactions behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @param format: '%d/%m' [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.grouped_interactions(scope = all, format: '%d/%m')
    scope.except(:includes).reorder(nil).group_by_day(
      :posted_at,
      format:
    ).sum(Arel.sql('reactions_total_count + comments_count + share_count'))
  end

  # Performs total interactions behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.total_interactions(scope = all)
    relation = scope.except(:includes).reorder(nil)
    relation.sum(:reactions_total_count) + relation.sum(:comments_count) + relation.sum(:share_count)
  end

  # Performs total views behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.total_views(scope = all)
    scope.except(:includes).reorder(nil).sum(:views_count)
  end

  # Performs word occurrences behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @param limit [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.word_occurrences(scope = all, limit = 100)
    text_occurrences(scope, word_limit: limit)[:word_occurrences]
  end

  # Performs bigram occurrences behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @param limit [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.bigram_occurrences(scope = all, limit = 100)
    text_occurrences(scope, bigram_limit: limit)[:bigram_occurrences]
  end

  # Performs text occurrences behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @param word_limit: 100 [Object] argument supplied to the operation.
  # @param bigram_limit: 100 [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.text_occurrences(scope = all, word_limit: 100, bigram_limit: 100)
    word_occurrences = Hash.new(0)
    bigram_occurrences = Hash.new(0)

    scope.reorder(posted_at: :desc).limit(TEXT_ANALYSIS_LIMIT).select(:id, :page_id, :message).each do |entry|
      words = entry.words
      words.each { |word| word_occurrences[word] += 1 }
      words.each_cons(2) { |first_word, second_word| bigram_occurrences["#{first_word} #{second_word}"] += 1 }
    end

    {
      word_occurrences: word_occurrences.select do |_word, count|
        count > 1
      end
.sort_by { |_, count| -count }
                                        .first(word_limit),
      bigram_occurrences: bigram_occurrences.select do |_bigram, count|
        count > 1
      end
.sort_by { |_, count| -count }
                                            .first(bigram_limit)
    }
  end

  # Performs total reactions behavior.
  #
  # @return [Object] operation result.
  def total_reactions
    reactions_total_count
  end

  # Performs total interactions behavior.
  #
  # @return [Object] operation result.
  def total_interactions
    reactions_total_count + comments_count + share_count
  end

  # Performs attachment image dimensions behavior.
  #
  # @return [Object] operation result.
  def attachment_image_dimensions
    return unless attachment_media_width.present? && attachment_media_height.present?

    [attachment_media_width, attachment_media_height]
  end

  # Performs words behavior.
  #
  # @return [Object] operation result.
  def words
    tokens = message.to_s.downcase.scan(/[[:alpha:]]+/)
    tokens.reject { |word| word.length <= 2 || STOP_WORDS.include?(word) }
  end

  # Performs bigrams behavior.
  #
  # @return [Object] operation result.
  def bigrams
    words_array = words
    words_array.each_cons(2).map do |word1, word2|
      bigram = "#{word1} #{word2}"
      # Filter out bigrams where either word is a stop word or too short
      next if STOP_WORDS.include?(word1) || STOP_WORDS.include?(word2)
      next if word1.length <= 2 || word2.length <= 2

      bigram
    end.compact
  end

  # Get the post type for display
  # Performs post type behavior.
  #
  # @return [Object] operation result.
  def post_type
    return 'Video' if %w[video_autoplay video_inline].include?(attachment_type)
    return 'Foto' if attachment_type == 'photo'
    return 'Album' if attachment_type == 'album'
    return 'Link' if attachment_type == 'share' || has_external_url?
    return 'Evento' if attachment_type == 'event'
    return 'Encuesta' if attachment_type == 'poll'

    'Publicación'
  end

  # Estimated reach uses a bounded follower-based model.
  # Performs estimated reach behavior.
  #
  # @return [Object] operation result.
  def estimated_reach
    followers = page&.followers || 0
    return 0 if followers.zero?

    engagement_rate = total_interactions.fdiv(followers)
    capped_engagement_rate = [engagement_rate, FACEBOOK_ENGAGEMENT_RATE_CAP].min
    reach_rate = FACEBOOK_BASE_REACH_RATE * (1 + (FACEBOOK_ENGAGEMENT_FACTOR * capped_engagement_rate))

    [(followers * reach_rate).round, followers].min
  end

  # Estimated views (total impressions, including repeat views)
  # Morfeo assumption: estimated views include approximately
  # 20% repeated exposure over estimated reach.
  # Performs estimated views behavior.
  #
  # @return [Object] operation result.
  def estimated_views
    estimated_reach * 1.2
  end

  # Confidence level for reach estimation
  # More engagement = more reliable estimate
  # Performs reach confidence level behavior.
  #
  # @return [Object] operation result.
  def reach_confidence_level
    engagement_count = total_interactions

    case engagement_count
    when 0...10
      :very_low # < 10 interactions: unreliable
    when 10...50
      :low          # 10-50: rough estimate
    when 50...200
      :moderate     # 50-200: decent estimate
    when 200...1000
      :good         # 200-1000: good estimate
    else
      :excellent    # 1000+: strong signal
    end
  end

  # Confidence as percentage
  # Performs reach confidence percentage behavior.
  #
  # @return [Object] operation result.
  def reach_confidence_percentage
    case reach_confidence_level
    when :very_low then 20
    when :low then 40
    when :moderate then 60
    when :good then 75
    else 85
    end
  end

  # Extract external URLs from the Facebook post (news articles, etc.)
  # Uses attachment_target_url or attachment_url as primary URL sources
  # Performs external urls behavior.
  #
  # @return [Object] operation result.
  def external_urls
    urls = []
    urls << attachment_target_url if attachment_target_url.present?
    urls << attachment_url if attachment_url.present? && attachment_url != attachment_target_url
    urls.compact.uniq
  end

  # Get the first external URL (most common case for news posts)
  # Performs primary url behavior.
  #
  # @return [Object] operation result.
  def primary_url
    attachment_target_url.presence || attachment_url.presence
  end

  # Check if post has external URLs
  # Performs has external url? behavior.
  #
  # @return [Object] operation result.
  def has_external_url?
    primary_url.present?
  end

  # Try to find a matching Entry based on the primary URL
  # Performs find matching entry behavior.
  #
  # @return [Object] operation result.
  def find_matching_entry
    return unless has_external_url?

    url = primary_url
    normalized_urls = normalize_url(url)

    # Try each normalized variation
    normalized_urls.each do |normalized_url|
      entry = Entry.find_by(url: normalized_url)
      return entry if entry
    end

    nil
  end

  # Link this Facebook post to an Entry if a match is found
  # Performs link to entry! behavior.
  #
  # @return [Object] operation result.
  def link_to_entry!
    return false unless has_external_url?

    matching_entry = find_matching_entry
    return false unless matching_entry

    update(entry: matching_entry)
  end

  # ============================================
  # SENTIMENT ANALYSIS METHODS
  # ============================================

  # Performs calculate sentiment analysis behavior.
  #
  # @return [Object] operation result.
  def calculate_sentiment_analysis
    return if reactions_total_count.zero?

    self.sentiment_score = calculate_weighted_sentiment_score
    self.sentiment_label = determine_sentiment_label(sentiment_score)

    # Calculate distribution percentages
    positive = reactions_like_count + reactions_love_count + reactions_haha_count +
               reactions_wow_count + reactions_thankful_count
    negative = reactions_sad_count + reactions_angry_count

    self.sentiment_positive_pct = (positive.to_f / reactions_total_count * 100).round(2)
    self.sentiment_negative_pct = (negative.to_f / reactions_total_count * 100).round(2)
    self.sentiment_neutral_pct = (100 - sentiment_positive_pct - sentiment_negative_pct).round(2)

    # Calculate controversy index
    self.controversy_index = calculate_controversy_index(positive, negative)

    # Calculate emotional intensity
    self.emotional_intensity = calculate_emotional_intensity
  end

  # Performs calculate weighted sentiment score behavior.
  #
  # @return [Object] operation result.
  def calculate_weighted_sentiment_score
    return 0.0 if reactions_total_count.zero?

    weighted_sum = 0.0

    SENTIMENT_WEIGHTS.each do |reaction_field, weight|
      count = send(reaction_field) || 0
      weighted_sum += count * weight
    end

    (weighted_sum / reactions_total_count.to_f).round(2)
  end

  # Performs determine sentiment label behavior.
  #
  # @param score [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def determine_sentiment_label(score)
    case score
    when 1.5..Float::INFINITY
      :very_positive
    when 0.5..1.5
      :positive
    when -0.5..0.5
      :neutral
    when -1.5..-0.5
      :negative
    else
      :very_negative
    end
  end

  # Performs calculate controversy index behavior.
  #
  # @param positive [Object] argument supplied to the operation.
  # @param negative [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def calculate_controversy_index(positive, negative)
    return 0.0 if reactions_total_count.zero?

    balance = ((positive - negative).abs.to_f / reactions_total_count)
    controversy = 1.0 - balance
    controversy.round(4)
  end

  # Performs calculate emotional intensity behavior.
  #
  # @return [Object] operation result.
  def calculate_emotional_intensity
    # Calculate as percentage of total reactions (0-100 scale)
    # More intuitive than ratio to likes
    intense_reactions = reactions_love_count + reactions_angry_count +
                        reactions_sad_count + reactions_wow_count +
                        reactions_thankful_count

    return 0.0 if reactions_total_count.zero?

    (intense_reactions.to_f / reactions_total_count * 100).round(2)
  end

  # Human-readable sentiment label with emoji
  # Performs sentiment text behavior.
  #
  # @return [Object] operation result.
  def sentiment_text
    case sentiment_label
    when 'very_positive'
      '😊 Muy Positivo'
    when 'positive'
      '🙂 Positivo'
    when 'neutral'
      '😐 Neutral'
    when 'negative'
      '☹️ Negativo'
    when 'very_negative'
      '😠 Muy Negativo'
    else
      '❓ Sin clasificar'
    end
  end

  # Color for sentiment display
  # Performs sentiment color behavior.
  #
  # @return [Object] operation result.
  def sentiment_color
    case sentiment_label
    when 'very_positive'
      'text-green-700 bg-green-50 border-green-200'
    when 'positive'
      'text-green-600 bg-green-50 border-green-100'
    when 'neutral'
      'text-gray-600 bg-gray-50 border-gray-200'
    when 'negative'
      'text-red-600 bg-red-50 border-red-100'
    when 'very_negative'
      'text-red-700 bg-red-50 border-red-200'
    else
      'text-gray-500 bg-gray-50 border-gray-200'
    end
  end

  # Statistical significance indicator
  # Performs statistically significant? behavior.
  #
  # @return [Object] operation result.
  def statistically_significant?
    reactions_total_count >= STATISTICAL_SIGNIFICANCE_THRESHOLD
  end

  # Confidence level for sentiment score (0-1 scale)
  # Based on Wilson score interval for binomial proportion
  # Performs sentiment confidence behavior.
  #
  # @return [Object] operation result.
  def sentiment_confidence
    return 0.0 if reactions_total_count.zero?

    n = reactions_total_count

    # More reactions = higher confidence
    # Using simplified confidence calculation
    # 95% confidence level (z = 1.96)
    confidence = 1.0 - (1.96 / Math.sqrt(n))

    # Ensure confidence is between 0 and 1
    [[confidence, 0.0].max, 1.0].min.round(2)
  end

  # Human-readable confidence level
  # Performs confidence level behavior.
  #
  # @return [Object] operation result.
  def confidence_level
    conf = sentiment_confidence

    case conf
    when 0.0...0.3
      :very_low
    when 0.3...0.5
      :low
    when 0.5...0.7
      :moderate
    when 0.7...0.9
      :good
    else
      :excellent
    end
  end

  # Confidence level text for display
  # Performs confidence text behavior.
  #
  # @return [Object] operation result.
  def confidence_text
    case confidence_level
    when :very_low
      '⚠️ Muy Baja'
    when :low
      '⚠️ Baja'
    when :moderate
      '📊 Moderada'
    when :good
      '✅ Buena'
    when :excellent
      '✅ Excelente'
    else
      '❓ Desconocida'
    end
  end

  private

  # Normalize URL to try different variations for matching
  # Performs normalize url behavior.
  #
  # @param url [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def normalize_url(url)
    return [] if url.blank?

    variations = []

    # 1. Exact URL
    variations << url

    # 2. Without query parameters or fragments
    clean_url = url.split('?').first.split('#').first
    variations << clean_url unless variations.include?(clean_url)

    # 3. Without trailing slash
    without_slash = clean_url.chomp('/')
    variations << without_slash unless variations.include?(without_slash)

    # 4. Protocol variations (http vs https)
    # Many sites use both, Entry table might have different protocol than Facebook
    [url, clean_url, without_slash].each do |variant|
      if variant.start_with?('http://')
        https_variant = variant.sub('http://', 'https://')
        variations << https_variant unless variations.include?(https_variant)
      elsif variant.start_with?('https://')
        http_variant = variant.sub('https://', 'http://')
        variations << http_variant unless variations.include?(http_variant)
      end
    end

    # 5. WWW variations
    if url.include?('www.')
      variations << url.sub('www.', '')
      variations << clean_url.sub('www.', '')
    elsif url.match?(%r{\Ahttps?://(?!www\.)})
      # Try adding www
      with_www = url.sub(%r{(https?://)}i, '\1www.')
      variations << with_www unless variations.include?(with_www)
    end

    variations.compact.uniq
  end

  # Performs calculate views count behavior.
  #
  # @return [Object] operation result.
  def calculate_views_count
    self.views_count = estimated_views.round
  end

  # Performs reactions changed? behavior.
  #
  # @return [Object] operation result.
  def reactions_changed?
    changed.any? { |attr| attr.start_with?('reactions_') }
  end
end

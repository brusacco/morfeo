# frozen_string_literal: true

# File: Twitter Post
#
# Defines the twitter post implementation.
#

# TwitterPost provides application behavior for this part of Morfeo.
#
class TwitterPost < ApplicationRecord
  include WithAnyTagIds

  # TEXT_ANALYSIS_LIMIT stores configuration or implementation state.
  #
  TEXT_ANALYSIS_LIMIT = 500

  belongs_to :twitter_profile
  belongs_to :entry, optional: true
  acts_as_taggable_on :tags

  validates :tweet_id, presence: true, uniqueness: true
  validates :twitter_profile, presence: true
  validates :posted_at, presence: true

  scope :recent, -> { order(posted_at: :desc) }
  scope :for_profile,
        lambda { |profile_uid|
          joins(:twitter_profile).where(twitter_profiles: { uid: profile_uid })
        }
  scope :within_range,
        lambda { |start_time, end_time|
          where(posted_at: start_time..end_time)
        }
  scope :for_tags,
        lambda { |tag_names|
          tag_names.present? ? tagged_with(tag_names, any: true) : all
        }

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
      return within_range(start_time, end_time).includes(twitter_profile: :site).recent.with_any_tag_ids(
        tag_ids,
        context: :tags
      )
    end

    tag_names ||= topic.tags.pluck(:name)
    for_tags(tag_names).within_range(start_time, end_time).includes(twitter_profile: :site).recent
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
    ).sum(Arel.sql('favorite_count + retweet_count + reply_count + quote_count'))
  end

  # Performs total interactions behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.total_interactions(scope = all)
    relation = scope.except(:includes).reorder(nil)
    relation.sum(:favorite_count) + relation.sum(:retweet_count) + relation.sum(:reply_count) + relation.sum(:quote_count)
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

    scope.reorder(posted_at: :desc).limit(TEXT_ANALYSIS_LIMIT).select(:id, :twitter_profile_id, :text).each do |post|
      words = post.words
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

  # Performs total interactions behavior.
  #
  # @return [Object] operation result.
  def total_interactions
    favorite_count + retweet_count + reply_count + quote_count
  end

  # Returns normalized provider engagement metrics for API serialization.
  #
  # @return [Hash] normalized metric values; omitted provider counters are null.
  def normalized_metrics
    parsed_payload = parse_payload

    {
      favorites: normalized_legacy_metric(parsed_payload, 'favorite_count', favorite_count),
      retweets: normalized_legacy_metric(parsed_payload, 'retweet_count', retweet_count),
      replies: normalized_legacy_metric(parsed_payload, 'reply_count', reply_count),
      quotes: normalized_legacy_metric(parsed_payload, 'quote_count', quote_count),
      views: normalized_payload_metric(parsed_payload, views_count, %w[views count]),
      bookmarks: normalized_legacy_metric(parsed_payload, 'bookmark_count', bookmark_count)
    }
  end

  # Performs words behavior.
  #
  # @return [Object] operation result.
  def words
    tokens = text.to_s.downcase.scan(/[[:alpha:]]+/)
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

  # Performs tweet url behavior.
  #
  # @return [Object] operation result.
  def tweet_url
    return unless twitter_profile&.username && tweet_id

    "https://twitter.com/#{twitter_profile.username}/status/#{tweet_id}"
  end

  # Performs site behavior.
  #
  # @return [Object] operation result.
  def site
    twitter_profile&.site
  end

  # Get the post type for display
  # Performs post type behavior.
  #
  # @return [Object] operation result.
  def post_type
    return 'Retweet' if is_retweet
    return 'Quote' if is_quote
    return 'Video' if has_video?
    return 'Imagen' if has_images?
    return 'Link' if has_external_url?

    'Tweet'
  end

  # Check if tweet has video
  # Performs has video? behavior.
  #
  # @return [Object] operation result.
  def has_video?
    return false unless payload

    parsed_payload = parse_payload
    return false unless parsed_payload

    media_array = parsed_payload.dig('legacy', 'extended_entities', 'media') ||
                  parsed_payload.dig('legacy', 'entities', 'media') ||
                  []

    media_array.any? { |m| %w[video animated_gif].include?(m['type']) }
  rescue StandardError
    false
  end

  # Extract images from the tweet media
  # Performs tweet images behavior.
  #
  # @return [Object] operation result.
  def tweet_images
    return [] unless payload

    parsed_payload = parse_payload
    return [] unless parsed_payload

    images = []

    # Try extended_entities first (contains all media including multiple images)
    # Fall back to entities.media if extended_entities is not available
    media_array = parsed_payload.dig('legacy', 'extended_entities', 'media') ||
                  parsed_payload.dig('legacy', 'entities', 'media') ||
                  []

    # Filter for photos and extract their URLs
    photos = media_array.select { |m| m['type'] == 'photo' }
                        .map { |m| m['media_url_https'] || m['media_url'] }
                        .compact
    images.concat(photos)

    # If no photos found, check for link preview card images
    if images.empty?
      card_image = extract_card_image(parsed_payload)
      images << card_image if card_image
    end

    images
  rescue StandardError => e
    Rails.logger.error("[TwitterPost#tweet_images] Failed to parse media for tweet #{tweet_id}: #{e.message}")
    []
  end

  # Get the first image from the tweet
  # Performs primary image behavior.
  #
  # @return [Object] operation result.
  def primary_image
    tweet_images.first
  end

  # Check if tweet has images
  # Performs has images? behavior.
  #
  # @return [Object] operation result.
  def has_images?
    tweet_images.any?
  end

  # Extract card image from link preview
  # Performs card image behavior.
  #
  # @return [Object] operation result.
  def card_image
    return unless payload

    parsed_payload = parse_payload
    return unless parsed_payload

    extract_card_image(parsed_payload)
  rescue StandardError => e
    Rails.logger.error("[TwitterPost#card_image] Failed to parse card for tweet #{tweet_id}: #{e.message}")
    nil
  end

  # Extract external URLs from the tweet (news articles, etc.)
  # Performs external urls behavior.
  #
  # @return [Object] operation result.
  def external_urls
    return [] unless payload

    parsed_payload = parse_payload
    return [] unless parsed_payload

    entities = parsed_payload.dig('legacy', 'entities')
    return [] unless entities

    urls = entities['urls'] || []
    urls.map { |url_obj| url_obj['expanded_url'] }
        .compact
  rescue StandardError => e
    Rails.logger.error("[TwitterPost#external_urls] Failed to parse payload for tweet #{tweet_id}: #{e.message}")
    []
  end

  # Get the first external URL (most common case for news tweets)
  # Performs primary url behavior.
  #
  # @return [Object] operation result.
  def primary_url
    external_urls.first
  end

  # Check if tweet has external URLs
  # Performs has external url? behavior.
  #
  # @return [Object] operation result.
  def has_external_url?
    external_urls.any?
  end

  # Try to find a matching Entry based on the primary URL
  # Performs find matching entry behavior.
  #
  # @return [Object] operation result.
  def find_matching_entry
    return unless has_external_url?

    Entry.find_by(url: primary_url)
  end

  # Link this tweet to an Entry if a match is found
  # Performs link to entry! behavior.
  #
  # @return [Object] operation result.
  def link_to_entry!
    return false unless has_external_url?

    matching_entry = find_matching_entry
    return false unless matching_entry

    update(entry: matching_entry)
  end

  private

  # Returns a legacy payload counter only when the provider supplied it.
  # Performs normalized legacy metric behavior.
  #
  # @param parsed_payload [Object] argument supplied to the operation.
  # @param key [Object] argument supplied to the operation.
  # @param column_value [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def normalized_legacy_metric(parsed_payload, key, column_value)
    if parsed_payload.is_a?(Hash)
      legacy = parsed_payload['legacy']
      return strict_metric_integer(legacy[key]) if legacy.is_a?(Hash) && legacy.key?(key)

      nil
    elsif column_value.present? && column_value != 0
      strict_metric_integer(column_value)
    end
  end

  # Returns a nested payload counter only when the provider supplied it.
  # Performs normalized payload metric behavior.
  #
  # @param parsed_payload [Object] argument supplied to the operation.
  # @param column_value [Object] argument supplied to the operation.
  # @param path [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def normalized_payload_metric(parsed_payload, column_value, path)
    if parsed_payload.is_a?(Hash)
      if parsed_payload.dig(*path).present? || parsed_payload.dig(*path) == 0
        return strict_metric_integer(parsed_payload.dig(*path))
      end

      nil
    elsif column_value.present? && column_value != 0
      strict_metric_integer(column_value)
    end
  end

  # Performs strict metric integer behavior.
  #
  # @param value [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def strict_metric_integer(value)
    Integer(value)
  rescue ArgumentError, TypeError
    nil
  end

  # Parse payload handling different formats
  # Performs parse payload behavior.
  #
  # @return [Object] operation result.
  def parse_payload
    case payload
    when Hash
      payload
    when String
      normalized_payload =
        payload.gsub(/\\u\{([0-9a-fA-F]+)\}/) do
          [Regexp.last_match(1).to_i(16)].pack('U')
        end

      if normalized_payload.include?('=>')
        JSON.parse(normalized_payload.gsub('=>', ':'))
      else
        JSON.parse(normalized_payload)
      end
    end
  rescue JSON::ParserError, EncodingError, ArgumentError
    nil
  end

  # Extract image from Twitter card (link preview)
  # Performs extract card image behavior.
  #
  # @param parsed_payload [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def extract_card_image(parsed_payload)
    # Check for card object in different possible locations
    card = parsed_payload['card'] || parsed_payload.dig('legacy', 'card') || parsed_payload.dig('tweet_card', 'legacy')

    return unless card

    # Get binding_values which contains the card data
    binding_values = card['binding_values'] || card.dig('legacy', 'binding_values')
    return unless binding_values

    # Try different image key patterns used by Twitter
    image_keys = [
      'photo_image_full_size_large',  # Large photo cards
      'photo_image_full_size',        # Standard photo cards
      'summary_photo_image_large',    # Summary cards with large image
      'summary_photo_image',          # Summary cards with image
      'thumbnail_image_large',        # Thumbnail large
      'thumbnail_image',              # Thumbnail
      'player_image_large',           # Player cards (videos)
      'player_image'                  # Player cards
    ]

    # Search through binding_values array for image
    image_keys.each do |key|
      image_data = binding_values.find { |bv| bv['key'] == key }
      next unless image_data

      # Extract URL from the value structure
      image_url = image_data.dig('value', 'image_value', 'url') || image_data.dig('value', 'string_value')

      return image_url if image_url&.start_with?('http')
    end

    nil
  end
end

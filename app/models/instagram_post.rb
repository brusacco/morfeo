# frozen_string_literal: true
# File: Instagram Post
#
# Defines the instagram post implementation.
#

# InstagramPost provides application behavior for this part of Morfeo.
#
class InstagramPost < ApplicationRecord
  include WithAnyTagIds

  # TEXT_ANALYSIS_LIMIT stores configuration or implementation state.
  #
  TEXT_ANALYSIS_LIMIT = 500

  # Relationships
  belongs_to :instagram_profile
  belongs_to :entry, optional: true
  acts_as_taggable_on :tags

  # Validations
  validates :shortcode, presence: true, uniqueness: true
  validates :instagram_profile, presence: true
  validates :posted_at, presence: true

  # Callbacks
  after_save :download_post_image, if: :should_download_image?

  # Scopes
  scope :recent, -> { order(posted_at: :desc) }
  scope :for_profile,
        lambda { |profile_username|
          joins(:instagram_profile).where(instagram_profiles: { username: profile_username })
        }
  scope :within_range,
        lambda { |start_time, end_time|
          where(posted_at: start_time..end_time)
        }
  scope :for_tags,
        lambda { |tag_names|
          tag_names.present? ? tagged_with(tag_names, any: true) : all
        }
  scope :videos, -> { where(media_type: 'GraphVideo') }
  scope :images, -> { where(media_type: 'GraphImage') }
  scope :carousels, -> { where(media_type: 'GraphSidecar') }
  scope :reels, -> { where(product_type: 'clips') }
  scope :feed_posts, -> { where(product_type: 'feed') }

  # Class methods for topic filtering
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
      return within_range(start_time, end_time).includes(instagram_profile: :site).recent.with_any_tag_ids(
        tag_ids,
        context: :tags
      )
    end

    tag_names ||= topic.tags.pluck(:name)
    for_tags(tag_names).within_range(start_time, end_time).includes(instagram_profile: :site).recent
  end

  # Grouped counts by date
  # Performs grouped counts behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @param format: '%d/%m' [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.grouped_counts(scope = all, format: '%d/%m')
    scope.except(:includes).reorder(nil).group_by_day(:posted_at, format:).count(:id)
  end

  # Grouped interactions by date
  # Performs grouped interactions behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @param format: '%d/%m' [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.grouped_interactions(scope = all, format: '%d/%m')
    scope.except(:includes).reorder(nil).group_by_day(:posted_at, format:).sum(Arel.sql('likes_count + comments_count'))
  end

  # Total interactions for scope
  # Performs total interactions behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.total_interactions(scope = all)
    scope.except(:includes).reorder(nil).sum(Arel.sql('likes_count + comments_count'))
  end

  # Total views for scope (video posts only)
  # Performs total views behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.total_views(scope = all)
    scope.except(:includes).reorder(nil).sum(:video_view_count)
  end

  # Word occurrences analysis
  # Performs word occurrences behavior.
  #
  # @param scope [Object] argument supplied to the operation.
  # @param limit [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.word_occurrences(scope = all, limit = 100)
    text_occurrences(scope, word_limit: limit)[:word_occurrences]
  end

  # Bigram occurrences analysis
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

    scope.reorder(posted_at: :desc).limit(TEXT_ANALYSIS_LIMIT).select(
      :id,
      :instagram_profile_id,
      :caption
    ).each do |post|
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

  # Instance Methods

  # Total interactions (likes + comments)
  # Performs total interactions behavior.
  #
  # @return [Object] operation result.
  def total_interactions
    likes_count + comments_count
  end

  # Instagram post URL
  # Performs instagram url behavior.
  #
  # @return [Object] operation result.
  def instagram_url
    return unless shortcode.present?

    "https://www.instagram.com/p/#{shortcode}/"
  end

  # Get site through profile relationship
  # Performs site behavior.
  #
  # @return [Object] operation result.
  def site
    instagram_profile&.site
  end

  # Get post type for display
  # Performs post type behavior.
  #
  # @return [Object] operation result.
  def post_type
    return 'Reel' if product_type == 'clips'
    return 'Video' if media_type == 'GraphVideo'
    return 'Carrusel' if media_type == 'GraphSidecar'
    return 'Imagen' if media_type == 'GraphImage'

    'Post'
  end

  # Check if post has video
  # Performs has video? behavior.
  #
  # @return [Object] operation result.
  def has_video?
    media_type == 'GraphVideo' || product_type == 'clips'
  end

  # Check if post is a carousel
  # Performs is carousel? behavior.
  #
  # @return [Object] operation result.
  def is_carousel?
    media_type == 'GraphSidecar'
  end

  # Check if post is a reel
  # Performs is reel? behavior.
  #
  # @return [Object] operation result.
  def is_reel?
    product_type == 'clips'
  end

  # Extract words from caption for analysis
  # Performs words behavior.
  #
  # @return [Object] operation result.
  def words
    tokens = caption.to_s.downcase.scan(/[[:alpha:]]+/)
    tokens.reject { |word| word.length <= 2 || STOP_WORDS.include?(word) }
  end

  # Extract bigrams from caption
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

  # Extract external URLs from caption
  # Performs external urls behavior.
  #
  # @return [Object] operation result.
  def external_urls
    return [] if caption.blank?

    # Simple URL extraction
    uri_pattern = URI::DEFAULT_PARSER.make_regexp(%w[http https])
    caption.scan(uri_pattern).flatten.compact.uniq
  end

  # Get the first external URL
  # Performs primary url behavior.
  #
  # @return [Object] operation result.
  def primary_url
    external_urls.first
  end

  # Check if post has external URLs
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

  # Link this post to an Entry if a match is found
  # Performs link to entry! behavior.
  #
  # @return [Object] operation result.
  def link_to_entry!
    return false unless has_external_url?

    matching_entry = find_matching_entry
    return false unless matching_entry

    update(entry: matching_entry)
  end

  # Estimated reach based on engagement
  # Conservative estimate: total_interactions * 10 (similar to Twitter)
  # Performs estimated reach behavior.
  #
  # @return [Object] operation result.
  def estimated_reach
    return 0 if total_interactions.zero?

    # Base: 10x engagement (conservative)
    base_reach = total_interactions * 10

    # Video/Reel multiplier (they get more reach)
    multiplier = has_video? ? 1.5 : 1.0

    (base_reach * multiplier).round
  end

  # Engagement rate (interactions / follower count of profile)
  # Performs engagement rate behavior.
  #
  # @return [Object] operation result.
  def engagement_rate
    return 0 if instagram_profile.nil? || instagram_profile.followers.zero?

    ((total_interactions.to_f / instagram_profile.followers) * 100).round(2)
  end

  # Get local post image path (for serving from public directory)
  # Format: /images/instagram/{uid}/{year}/{month}/{day}/{shortcode}.jpg
  # Performs local post image path behavior.
  #
  # @return [Object] operation result.
  def local_post_image_path
    return unless instagram_profile&.uid.present? && posted_at.present? && shortcode.present?

    year = posted_at.strftime('%Y')
    month = posted_at.strftime('%m')
    day = posted_at.strftime('%d')

    "/images/instagram/#{instagram_profile.uid}/#{year}/#{month}/#{day}/#{shortcode}.jpg"
  end

  # Check if local post image exists
  # Performs local image exists? behavior.
  #
  # @return [Object] operation result.
  def local_image_exists?
    return false unless instagram_profile&.uid.present? && posted_at.present? && shortcode.present?

    year = posted_at.strftime('%Y')
    month = posted_at.strftime('%m')
    day = posted_at.strftime('%d')

    file_path = Rails.public_path.join(
      'images',
      'instagram',
      instagram_profile.uid,
      year,
      month,
      day,
      "#{shortcode}.jpg"
    )
    File.exist?(file_path)
  end

  # Get the best available image URL for display
  # Prefers local image if available, otherwise uses the stored post_image_url field from API
  # Performs display image url behavior.
  #
  # @return [Object] operation result.
  def display_image_url
    if local_image_exists?
      local_post_image_path
    elsif post_image_url.present?
      # Use the URL from API (could be influencers.com.py or Instagram direct)
      post_image_url
    else
      # Fallback to Instagram media URL pattern (may not always work due to CORS)
      "https://www.instagram.com/p/#{shortcode}/media/?size=l"
    end
  end

  # Download post image from Instagram
  # Uses the new post_image_url field from API as primary source
  # Falls back to constructed Instagram URL if not available
  # NOTE: Only downloads once - skips if image already exists (posts are immutable)
  # Performs download post image behavior.
  #
  # @return [Object] operation result.
  def download_post_image
    return unless instagram_profile&.uid.present?
    return unless posted_at.present?
    return unless shortcode.present?

    # Use post_image_url as primary source (new API field)
    # Fallback to Instagram's media URL pattern
    image_url = post_image_url.presence || "https://www.instagram.com/p/#{shortcode}/media/?size=l"

    # Create directory structure: public/images/instagram/{uid}/{year}/{month}/{day}/
    year = posted_at.strftime('%Y')
    month = posted_at.strftime('%m')
    day = posted_at.strftime('%d')

    directory = Rails.public_path.join('images', 'instagram', instagram_profile.uid, year, month, day)
    FileUtils.mkdir_p(directory) unless File.directory?(directory)

    # Download and save image
    file_path = directory.join("#{shortcode}.jpg")

    # Skip if already exists (posts don't change, no need to re-download)
    return if File.exist?(file_path)

    Rails.logger.info "Attempting to download Instagram post image for #{shortcode} from: #{image_url}"

    response = HTTParty.get(image_url, timeout: 30, follow_redirects: true)

    if response.success?
      File.binwrite(file_path, response.body)
      Rails.logger.info "Successfully downloaded Instagram post image for #{shortcode} (@#{instagram_profile.username}) to: #{file_path}"
      true
    else
      Rails.logger.warn "Could not download Instagram post image for #{shortcode}: HTTP #{response.code}"
      false
    end
  rescue StandardError => e
    Rails.logger.error "Error downloading Instagram post image for #{shortcode}: #{e.message}"
    Rails.logger.error e.backtrace.join("\n")
    false
  end

  private

  # Determine if we should download the image
  # Only download for new posts (not on updates)
  # Performs should download image? behavior.
  #
  # @return [Object] operation result.
  def should_download_image?
    return false unless instagram_profile&.uid.present?
    return false unless posted_at.present?
    return false unless shortcode.present?

    # Only download if this is a new record (just created)
    saved_change_to_id?
  end
end

# frozen_string_literal: true
# File: Entry
#
# Defines the entry implementation.
#

# Entry provides application behavior for this part of Morfeo.
#
class Entry < ApplicationRecord
  include WithAnyTagIds

  # TEXT_ANALYSIS_LIMIT stores configuration or implementation state.
  #
  TEXT_ANALYSIS_LIMIT = 500

  # Disable Elasticsearch indexing since we're using direct associations now
  searchkick callbacks: false
  acts_as_taggable_on :tags, :title_tags
  validates :url, uniqueness: true
  belongs_to :site, touch: true
  has_many :comments, dependent: :destroy
  has_one :twitter_post, dependent: :nullify
  has_one :facebook_entry, dependent: :nullify

  # NEW: Direct topic associations for performance optimization
  has_many :entry_topics, dependent: :destroy
  has_many :topics, through: :entry_topics

  has_many :entry_title_topics, dependent: :destroy
  has_many :title_topics, through: :entry_title_topics, source: :topic

  # Named entities detected in this entry's content (GLiNER2)
  has_many :entity_mentions, as: :content, dependent: :destroy
  has_many :entities, through: :entity_mentions

  before_save :set_published_date
  # NEW: Auto-sync callbacks (critical for keeping associations up to date)
  after_save :sync_topics_from_tags, if: :saved_change_to_tag_list?
  after_save :sync_title_topics_from_tags, if: :saved_change_to_title_tag_list?

  alias_attribute :habilitar_Deshabilitar_Notas, :enabled
  alias_attribute :notas_Repetidas, :repeated

  attribute :repeateds, :integer
  enum :repeateds, { No: 0, Si: 1, Limpiado: 2 }

  # Pre-compiled regex and bad words set for performance
  NGRAM_REGEX = /\b([a-zø-ÿ]{3,})\s([a-zø-ÿ]{3,})\b/i
  # BAD_WORDS stores configuration or implementation state.
  #
  BAD_WORDS = Set.new(
    %w[
      noticias
      internacional
      radio
      noticiero
      desde
      sos
      es
      pero
      del
      de
      desde
      donde
      el
      los
      las
      la
      abc
      una
      un
      no
      mas
      por
      como
      que
      con
      para
      las
      fue
      más
      se
      su
      sus
      en
      al
    ] + STOP_WORDS
  ).freeze

  scope :a_day_ago, -> { where(published_at: 1.day.ago..) }
  scope :a_week_ago, -> { where(published_at: 1.week.ago..) }
  scope :a_month_ago, -> { where(published_at: 1.month.ago..) }
  scope :normal_range, -> { where(published_at: DAYS_RANGE.days.ago..) }
  scope :has_image, -> { where.not(image_url: nil) }
  scope :has_interactions, -> { where(total_count: 10..) }
  scope :has_any_interactions, -> { where(total_count: 1..) }
  scope :enabled, -> { where(enabled: true) }
  scope :disabled, -> { where(enabled: false) }
  enum :polarity, { neutral: 0, positive: 1, negative: 2 }

  # Performs positives behavior.
  #
  # @return [Object] operation result.
  def self.positives
    where(polarity: :positive).pluck(:id)
  end

  # Performs prompt behavior.
  #
  # @param topic [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.prompt(topic)
    text = ''
    separator = '####'
    all.find_each do |entry|
      text += "Titulo: #{entry.title}\n"
      text += "Description: #{entry.description}\n"
      text += "#{separator}\n"
    end

    "En el rol de un analista de PR por favor, resume brevemente las siguientes noticias relacionadas con #{topic} separadas por #{separator}\n#{text}
    \nnecesito que el resumen sea general en un parrafo y no una lista.
    Identifica las categorías o áreas temáticas más relevantes presentes en las noticias.
    Identifica las historias que están recibiendo más atención y considera cómo se relacionan entre sí.
    Analiza el tono y las opiniones expresadas en las noticias utilizando técnicas de análisis de sentimientos."
  end

  # Performs generate report behavior.
  #
  # @param topic [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.generate_report(topic)
    prompt = all.prompt(topic)
    response = AiServices::OpenAiQuery.call(prompt)
    return unless response.success?

    response.data
  end

  # Performs bigram occurrences behavior.
  #
  # @param limit [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.bigram_occurrences(limit = 100)
    text_occurrences(bigram_limit: limit)[:bigram_occurrences]
  end

  # Performs word occurrences behavior.
  #
  # @param limit [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.word_occurrences(limit = 100)
    text_occurrences(word_limit: limit)[:word_occurrences]
  end

  # Performs text occurrences behavior.
  #
  # @param word_limit: 100 [Object] argument supplied to the operation.
  # @param bigram_limit: 100 [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.text_occurrences(word_limit: 100, bigram_limit: 100)
    words = Hash.new(0)
    bigrams = Hash.new(0)

    reorder(published_at: :desc).limit(TEXT_ANALYSIS_LIMIT).pluck(:title, :content).each do |title, content|
      text = "#{title} #{content}"

      text.gsub(/[[:punct:]]/, ' ').split.each do |word|
        cleaned_word = word.downcase
        next if STOP_WORDS.include?(cleaned_word) || cleaned_word.length <= 2 || cleaned_word == 'https'

        words[cleaned_word] += 1
      end

      text.gsub(/[[:punct:]]/, '').split.each_cons(2) do |first_word, second_word|
        bigram = "#{first_word.downcase} #{second_word.downcase}"
        next if first_word.length <= 2 || second_word.length <= 2
        next if STOP_WORDS.include?(first_word) || STOP_WORDS.include?(second_word)
        next if [
          'artículos relacionados',
          'adn digital',
          'share tweet',
          'tweet share',
          'copy link',
          'link copied'
        ].include?(bigram)

        bigrams[bigram] += 1
      end
    end

    {
      word_occurrences: words.select { |_word, count| count > 1 }
                             .sort_by { |_word, count| -count }
                             .first(word_limit),
      bigram_occurrences: bigrams.select { |_bigram, count| count > 1 }
                                 .sort_by { |_bigram, count| -count }
                                 .first(bigram_limit)
    }
  end

  # Performs tagged on entry quantity behavior.
  #
  # @param tag [Object] argument supplied to the operation.
  # @param date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.tagged_on_entry_quantity(tag, date)
    tagged_with(tag, any: true).tagged_date(date).size
  end

  # Performs tagged on entry interaction behavior.
  #
  # @param tag [Object] argument supplied to the operation.
  # @param date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.tagged_on_entry_interaction(tag, date)
    tagged_with(tag, any: true).tagged_date(date).sum(:total_count)
  end

  # Performs tagged on neutral quantity behavior.
  #
  # @param tag [Object] argument supplied to the operation.
  # @param date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.tagged_on_neutral_quantity(tag, date)
    tagged_with(tag, any: true).tagged_date(date).where(polarity: 0).size
  end

  # Performs tagged on positive quantity behavior.
  #
  # @param tag [Object] argument supplied to the operation.
  # @param date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.tagged_on_positive_quantity(tag, date)
    tagged_with(tag, any: true).tagged_date(date).where(polarity: 1).size
  end

  # Performs tagged on negative quantity behavior.
  #
  # @param tag [Object] argument supplied to the operation.
  # @param date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.tagged_on_negative_quantity(tag, date)
    tagged_with(tag, any: true).tagged_date(date).where(polarity: 2).size
  end

  # Performs tagged on neutral interaction behavior.
  #
  # @param tag [Object] argument supplied to the operation.
  # @param date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.tagged_on_neutral_interaction(tag, date)
    tagged_with(tag, any: true).tagged_date(date).where(polarity: 0).sum(:total_count)
  end

  # Performs tagged on positive interaction behavior.
  #
  # @param tag [Object] argument supplied to the operation.
  # @param date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.tagged_on_positive_interaction(tag, date)
    tagged_with(tag, any: true).tagged_date(date).where(polarity: 1).sum(:total_count)
  end

  # Performs tagged on negative interaction behavior.
  #
  # @param tag [Object] argument supplied to the operation.
  # @param date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.tagged_on_negative_interaction(tag, date)
    tagged_with(tag, any: true).tagged_date(date).where(polarity: 2).sum(:total_count)
  end

  # Title
  # Performs tagged on title entry quantity behavior.
  #
  # @param tag [Object] argument supplied to the operation.
  # @param date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.tagged_on_title_entry_quantity(tag, date)
    tagged_with(tag, on: :title_tags, any: true).tagged_date(date).size
  end

  # Performs tagged on title entry interaction behavior.
  #
  # @param tag [Object] argument supplied to the operation.
  # @param date [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.tagged_on_title_entry_interaction(tag, date)
    tagged_with(tag, on: :title_tags, any: true).tagged_date(date).sum(:total_count)
  end

  # Performs search data behavior.
  #
  # @return [Object] operation result.
  def search_data
    {
      title: title,
      description: description,
      content: content,
      published_at: published_at,
      published_date: published_date,
      total_count: total_count,
      tags: tag_list,
      title_tags: title_tag_list
    }
  end

  # Performs set polarity behavior.
  #
  # @param force: false [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def set_polarity(force: false)
    # Skip if polarity already set (unless forced)
    return polarity if polarity.present? && !force

    sleep 5

    # Include title, description, and first paragraph of content for better accuracy
    content_snippet = content&.truncate(500, separator: ' ')
    text = "#{title} #{description} #{content_snippet}"
    ai_polarity = AiServices::SentimentAnalysisService.new(text).call
    case ai_polarity
    when 'negativa'
      update!(polarity: :negative)
    when 'positiva'
      update!(polarity: :positive)
    else
      update!(polarity: :neutral)
    end
    polarity
  end

  # Performs belongs to any topic? behavior.
  #
  # @return [Object] operation result.
  def belongs_to_any_topic?
    Topic.joins(:tags).where(tags: { id: tag_ids }).exists?
  end

  # Performs clean image behavior.
  #
  # @return [Object] operation result.
  def clean_image
    if image_url.blank? || image_url == 'null'
      if site.page && site.page.picture.present?
        site.page.picture
      else
        ActionController::Base.helpers.asset_path('default-entry.svg')
      end
    else
      image_url
    end
  end

  # Performs all tags behavior.
  #
  # @return [Object] operation result.
  def all_tags
    response = []
    response << tags.map(&:name)
    tags.each do |tag|
      response << tag.variations.gsub(', ', ',').split(',') if tag.variations
    end
    response.uniq.flatten
  end

  # Performs bigrams behavior.
  #
  # @return [Object] operation result.
  def bigrams
    return bigram_list if bigram_list.present?

    bigram_list.add(ngrams(2))
    # save
    # bigram_list
  end

  # Performs trigrams behavior.
  #
  # @return [Object] operation result.
  def trigrams
    return trigram_list if trigram_list.present?

    trigram_list.add(ngrams(3))
    # save
    # trigram_list
  end

  # NEW: Sync regular tags to topics
  # This is PUBLIC so it can be called from rake tasks and background jobs
  # Performs sync topics from tags behavior.
  #
  # @return [Object] operation result.
  def sync_topics_from_tags
    return if tag_list.empty?

    # Convert TagList to array of strings for SQL query
    tag_names = tag_list.map(&:to_s)

    # Find all topics that have tags matching this entry's tags
    # Using explicit IN query to ensure compatibility with acts_as_taggable_on
    matching_topics = Topic.joins(:tags).where('tags.name IN (?)', tag_names).distinct

    # Update the association (Rails handles the join table)
    self.topics = matching_topics

    Rails.logger.info "Entry #{id}: Synced #{matching_topics.count} topics from #{tag_names.size} tags"
  rescue StandardError => e
    Rails.logger.error "Entry #{id}: Failed to sync topics - #{e.message}"
    # Don't raise - this shouldn't break entry creation
  end

  # NEW: Sync title tags to topics
  # This is PUBLIC so it can be called from rake tasks and background jobs
  # Performs sync title topics from tags behavior.
  #
  # @return [Object] operation result.
  def sync_title_topics_from_tags
    return if title_tag_list.empty?

    # Convert TagList to array of strings for SQL query
    title_tag_names = title_tag_list.map(&:to_s)

    # Find all topics that have tags matching this entry's title tags
    # Using explicit IN query to ensure compatibility with acts_as_taggable_on
    matching_topics = Topic.joins(:tags).where('tags.name IN (?)', title_tag_names).distinct

    # Update the association
    self.title_topics = matching_topics

    Rails.logger.info "Entry #{id}: Synced #{matching_topics.count} title topics from #{title_tag_names.size} title tags"
  rescue StandardError => e
    Rails.logger.error "Entry #{id}: Failed to sync title topics - #{e.message}"
  end

  private

  # Performs call ai behavior.
  #
  # @param text [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def call_ai(text)
    client = OpenAI::Client.new(access_token: ENV.fetch('OPENAI_ACCESS_TOKEN', nil))
    response = client.chat(
      parameters: {
        model: 'gpt-5-mini', # Required.
        messages: [{ role: 'user', content: text }], # Required.
        temperature: 0.7
      }
    )
    response.dig('choices', 0, 'message', 'content')
  end

  # Performs ngrams behavior.
  #
  # @param n [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def ngrams(n = 2)
    # regex = /([A-ZÀ-Ö][a-zø-ÿ]{3,})\s([A-ZÀ-Ö][a-zø-ÿ]{3,})/
    # regex = /([a-zø-ÿ]{3,})\s([a-zø-ÿ]{3,})/
    # bad_words = %w[Noticias Internacional Radio Noticiero Desde]
    # bad_words += %w[
    #   sos
    #   es
    #   pero
    #   del
    #   de
    #   desde
    #   donde
    #   el
    #   los
    #   las
    #   la
    #   abc
    #   una
    #   un
    #   no
    #   mas
    #   por
    #   como
    #   que
    #   con
    #   para
    #   las
    #   fue
    #   más
    #   se
    #   su
    #   sus
    #   en
    #   al
    # ]
    # bad_words += STOP_WORDS

    ngrams = []
    words = clean_text(title).split + clean_text(description).split + clean_text(content).split

    words.each_cons(n).each do |ngram|
      tag = ngram.join(' ')
      ngrams << tag if tag.match(NGRAM_REGEX) && !contains_substring?(tag)
    end

    ngrams.uniq
  end

  # Performs clean text behavior.
  #
  # @param text [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def clean_text(text)
    return '' if text.nil?

    text = text.gsub(/\d/, '')
    text = text.gsub(/[[:punct:]]/, ' ')
    text.downcase!
    text.strip!
    text
  end

  # Performs set published date behavior.
  #
  # @return [Object] operation result.
  def set_published_date
    self.published_date = published_at.to_date if published_at.present?
  end

  # Performs contains substring? behavior.
  #
  # @param string [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def contains_substring?(string)
    BAD_WORDS.any? { |word| string.include?(word) }
  end

  # For TopicStatDaily
  scope :tagged_date, ->(date) { where(published_at: date.all_day) }

  # NEW: Scoped queries for direct topic lookups
  scope :for_topic,
        lambda { |topic|
          topic_id = topic.is_a?(Topic) ? topic.id : topic
          joins(:entry_topics).where(entry_topics: { topic_id: topic_id })
        }

  scope :for_topic_title,
        lambda { |topic|
          topic_id = topic.is_a?(Topic) ? topic.id : topic
          joins(:entry_title_topics).where(entry_title_topics: { topic_id: topic_id })
        }
end

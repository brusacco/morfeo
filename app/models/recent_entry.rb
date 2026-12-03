# frozen_string_literal: true
# File: Recent Entry
#
# Defines the recent entry implementation.
#

# RecentEntry provides application behavior for this part of Morfeo.
#
class RecentEntry < ApplicationRecord
  acts_as_taggable_on :tags
  belongs_to :site, touch: true

  # Performs positives behavior.
  #
  # @return [Object] operation result.
  def self.positives
    positives = []
    find_each do |entry|
      positives << entry.id if entry.positive?
    end
    positives
  end

  # Performs bigram occurrences behavior.
  #
  # @param limit [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.bigram_occurrences(limit = 100)
    word_occurrences = Hash.new(0)

    all.find_each do |entry|
      words = "#{entry.title} #{entry.content}".gsub(/[[:punct:]]/, '').split
      bigrams = words.each_cons(2).map { |word1, word2| "#{word1.downcase} #{word2.downcase}" }
      bigrams.each do |bigram|
        next if bigram.split.first.length <= 2 || bigram.split.last.length <= 2
        next if STOP_WORDS.include?(bigram.split.first) || STOP_WORDS.include?(bigram.split.last)
        next if [
          'artículos relacionados',
          'adn digital',
          'share tweet',
          'tweet share',
          'copy link',
          'link copied'
        ].include?(bigram)

        word_occurrences[bigram] += 1
      end
    end

    word_occurrences.select { |_bigram, count| count > 1 }
                    .sort_by { |_k, v| v }
                    .reverse
                    .take(limit)
  end

  # Performs word occurrences behavior.
  #
  # @param limit [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.word_occurrences(limit = 100)
    word_occurrences = Hash.new(0)

    all.find_each do |entry|
      words = "#{entry.title} #{entry.content}".gsub(/[[:punct:]]/, ' ').split
      words.each do |word|
        cleaned_word = word.downcase
        next if STOP_WORDS.include?(cleaned_word)
        next if cleaned_word.length <= 2
        next if ['https'].include?(cleaned_word)

        word_occurrences[cleaned_word] += 1
      end
    end

    word_occurrences.select { |_word, count| count > 1 }
                    .sort_by { |_k, v| v }
                    .reverse
                    .take(limit)
  end

  # Performs belongs to any topic? behavior.
  #
  # @return [Object] operation result.
  def belongs_to_any_topic?
    Topic.all.any? { |topic| (topic.tag_ids & tag_ids).any? }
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

  # Performs clean image behavior.
  #
  # @return [Object] operation result.
  def clean_image
    if image_url.blank? || image_url == 'null'
      ActionController::Base.helpers.asset_path('default-entry.svg')
    else
      image_url
    end
  end
end

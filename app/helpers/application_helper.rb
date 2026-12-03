# frozen_string_literal: true
# File: Application Helper
#
# Defines the application helper implementation.
#

# ApplicationHelper provides application behavior for this part of Morfeo.
#
module ApplicationHelper
  # Performs active link to behavior.
  #
  # @param name [Object] argument supplied to the operation.
  # @param options [Object] argument supplied to the operation.
  # @param html_options [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def active_link_to(name = nil, options = nil, html_options = {}, &)
    active_class = html_options[:active] || 'active aria-current="page"'
    html_options.delete(:active)
    html_options[:class] = "#{html_options[:class]} #{active_class}" if current_page?(options)
    link_to(name, options, html_options, &)
  end

  # Performs clean title behavior.
  #
  # @param title [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def clean_title(title)
    title.split(' | ').first
  end

  # Performs find max and min occurrences behavior.
  #
  # @param word_occurrences [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def find_max_and_min_occurrences(word_occurrences)
    # Check if the input list is empty
    return if word_occurrences.empty?

    # Initialize variables to hold the maximum and minimum values
    max_occurrence = word_occurrences.first[1]
    min_occurrence = word_occurrences.first[1]

    # Iterate through the list and update max_occurrence and min_occurrence
    word_occurrences.each do |_word, occurrence|
      if occurrence > max_occurrence
        max_occurrence = occurrence
      elsif occurrence < min_occurrence
        min_occurrence = occurrence
      end
    end

    # Return the maximum and minimum occurrences as a hash
    {
      max: max_occurrence,
      min: min_occurrence
    }
  end

  # Performs normalize to scale behavior.
  #
  # @param value [Object] argument supplied to the operation.
  # @param max_value [Object] argument supplied to the operation.
  # @param min_value [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def normalize_to_scale(value, max_value, min_value)
    # Ensure that max_value is greater than min_value to avoid division by zero
    # raise ArgumentError, 'max_value must be greater than min_value' if max_value <= min_value

    # Calculate the normalized value on a scale from 1 to 10
    normalized = (((value - min_value) * 9) / ((max_value - min_value) + 1))

    # Ensure the result is within the range [1, 10]
    normalized.clamp(1, 10)
  end

  # Performs word color behavior.
  #
  # @param good [Object] argument supplied to the operation.
  # @param bad [Object] argument supplied to the operation.
  # @param word [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def word_color(good, bad, word)
    if good&.include?(word)
      'green'
    elsif bad&.include?(word)
      'red'
    else
      'grey'
    end
  end

  # Performs prepare word cloud data behavior.
  #
  # @param word_occurrences [Object] argument supplied to the operation.
  # @param positive_words [Object] argument supplied to the operation.
  # @param negative_words [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def prepare_word_cloud_data(word_occurrences, positive_words, negative_words)
    return [] if word_occurrences.blank?

    min_max = find_max_and_min_occurrences(word_occurrences)

    word_occurrences.shuffle { |a, b| a[1] <=> b[1] }
                    .map do |word, value|
      {
        word: word,
        color: word_color(positive_words, negative_words, word),
        weight: normalize_to_scale(value, min_max[:max], min_max[:min])
      }
    end
  end

  # Performs safe percentage behavior.
  #
  # @param numerator [Object] argument supplied to the operation.
  # @param denominator [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def safe_percentage(numerator, denominator)
    denominator.positive? ? (Float(numerator) / denominator * 100).round(0) : 0
  end
end

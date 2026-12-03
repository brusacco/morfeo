# frozen_string_literal: true
# File: Extract Tags
#
# Defines the extract tags implementation.
#

# WebExtractorServices provides application behavior for this part of Morfeo.
#
module WebExtractorServices
  # ExtractTags provides application behavior for this part of Morfeo.
  #
  class ExtractTags < ApplicationService
    # Performs initialize behavior.
    #
    # @param entry_id [Object] argument supplied to the operation.
    # @param tag_id [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def initialize(entry_id, tag_id = nil)
      @entry_id = entry_id
      @tag_id = tag_id
    end

    # Performs call behavior.
    #
    # @return [Object] operation result.
    def call
      entry = Entry.find(@entry_id)
      content = "#{entry.title} #{entry.description} #{entry.content}"
      tags_found = []

      if @tag_id.nil?
        tags = Tag.all
      else
        tags = Tag.where(id: @tag_id)
      end

      tags.each do |tag|
        # Skip tags with blank names
        next if tag.name.blank?
        
        tags_found << tag.name if content.match(/\b#{tag.name}\b/)
        if tag.variations
          alts = tag.variations.split(',').map(&:strip).reject(&:blank?)
          alts.each { |alt_tag| tags_found << tag.name if content.match(/\b#{alt_tag}\b/) }
        end
      end

      # Remove duplicates and filter out any blank entries
      tags_found = tags_found.uniq.reject(&:blank?)

      if tags_found.empty?
        handle_error('No tags found')
      else
        handle_success(tags_found)
      end
    rescue StandardError => e
      handle_error(e.message)
    end
  end
end

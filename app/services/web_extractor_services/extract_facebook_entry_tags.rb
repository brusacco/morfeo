# frozen_string_literal: true
# File: Extract Facebook Entry Tags
#
# Defines the extract facebook entry tags implementation.
#

# WebExtractorServices provides application behavior for this part of Morfeo.
#
module WebExtractorServices
  # ExtractFacebookEntryTags provides application behavior for this part of Morfeo.
  #
  class ExtractFacebookEntryTags < ApplicationService
    # Performs initialize behavior.
    #
    # @param facebook_entry_id [Object] argument supplied to the operation.
    # @param tag_id [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def initialize(facebook_entry_id, tag_id = nil)
      @facebook_entry_id = facebook_entry_id
      @tag_id = tag_id
    end

    # Performs call behavior.
    #
    # @return [Object] operation result.
    def call
      facebook_entry = FacebookEntry.includes(:entry).find(@facebook_entry_id)

      content_sources = [
        facebook_entry.message,
        facebook_entry.attachment_title,
        facebook_entry.attachment_description,
        facebook_entry.permalink_url
      ].compact

      content = content_sources.join(' ')
      tags_found = []

      tags_scope =
        if @tag_id.present?
          Tag.where(id: @tag_id)
        else
          Tag.all
        end

      tags_scope.find_each do |tag|
        tags_found << tag.name if tag_match?(content, tag.name)

        next if tag.variations.blank?

        tag.variations.split(',').each do |variation|
          tags_found << tag.name if tag_match?(content, variation)
        end
      end

      # Inherit tags from linked Entry if present
      if facebook_entry.entry.present?
        entry_tags = facebook_entry.entry.tag_list
        tags_found.concat(entry_tags) if entry_tags.any?
      end

      if tags_found.empty?
        handle_error('No tags found')
      else
        handle_success(tags_found.uniq)
      end
    rescue StandardError => e
      handle_error(e.message)
    end

    private

    # Performs tag match? behavior.
    #
    # @param content [Object] argument supplied to the operation.
    # @param term [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def tag_match?(content, term)
      return false if term.blank?

      content.match?(/\b#{Regexp.escape(term.strip)}\b/i)
    end
  end
end

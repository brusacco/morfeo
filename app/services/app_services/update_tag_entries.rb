# frozen_string_literal: true
# File: Update Tag Entries
#
# Defines the update tag entries implementation.
#

# AppServices provides application behavior for this part of Morfeo.
#
module AppServices
  # UpdateTagEntries provides application behavior for this part of Morfeo.
  #
  class UpdateTagEntries < ApplicationService
    # Performs initialize behavior.
    #
    # @param tag_id [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def initialize(tag_id)
      @tag_id = tag_id
    end

    # Performs call behavior.
    #
    # @return [Object] operation result.
    def call
      tag = Tag.find(@tag_id)
      entries = Entry.enabled.tagged_with(tag.name)
      entries.each do |entry|
        result = WebExtractorServices::ExtractTags.call(entry.id, @tag_id)
        next unless result.success?

        entry.tag_list.add(result.data)
        entry.save!
      end
      handle_success("Finish tagging #{entries.size}")
    rescue StandardError => e
      handle_error(e.message)
    end
  end
end

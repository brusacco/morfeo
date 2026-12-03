# frozen_string_literal: true
# File: Update Tag Entries Job
#
# Defines the update tag entries job implementation.
#

# Tags provides application behavior for this part of Morfeo.
#
module Tags
  # UpdateTagEntriesJob provides application behavior for this part of Morfeo.
  #
  class UpdateTagEntriesJob < ApplicationJob
    queue_as :default

    # Performs perform behavior.
    #
    # @param tag_id [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def perform(tag_id)
      @tag = Tag.find(tag_id)
      entries = Entry.tagged_with(@tag.name)
      entries.each do |entry|
        result = WebExtractorServices::ExtractTags.call(entry.id, @tag_id)
        next unless result.success?

        entry.tag_list.add(result.data)
        entry.save!
      rescue StandardError
        sleep 1
        retry
      end
    end
  end
end

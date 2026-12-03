# frozen_string_literal: true
# File: Tag Entries Job
#
# Defines the tag entries job implementation.
#

# Tags provides application behavior for this part of Morfeo.
#
module Tags
  # TagEntriesJob provides application behavior for this part of Morfeo.
  #
  class TagEntriesJob < ApplicationJob
    queue_as :default

    # Performs perform behavior.
    #
    # @param tag_id [Object] argument supplied to the operation.
    # @param range [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def perform(tag_id, range)
      entries = Entry.where(published_at: range)
      entries.each do |entry|
        result = WebExtractorServices::ExtractTags.call(entry.id, tag_id)
        next unless result.success?

        entry.tag_list.add(result.data)
        entry.save!
        entry.touch
      rescue StandardError
        sleep 1
        retry
      end
    end
  end
end

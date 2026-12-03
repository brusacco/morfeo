# frozen_string_literal: true
# File: Untag Entries Job
#
# Defines the untag entries job implementation.
#

# Tags provides application behavior for this part of Morfeo.
#
module Tags
  # UntagEntriesJob provides application behavior for this part of Morfeo.
  #
  class UntagEntriesJob < ApplicationJob
    queue_as :default

    # Performs perform behavior.
    #
    # @param tag_id [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def perform(tag_id)
      @tag = Tag.find(tag_id)
      entries = Entry.tagged_with(@tag.name)
      entries.each do |entry|
        entry.tag_list.remove(@tag.name)
        entry.save!
      rescue StandardError
        sleep 1
        retry
      end
    end
  end
end

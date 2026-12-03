# frozen_string_literal: true
# File: Entry Title Topic
#
# Defines the entry title topic implementation.
#

# EntryTitleTopic provides application behavior for this part of Morfeo.
#
class EntryTitleTopic < ApplicationRecord
  belongs_to :entry
  belongs_to :topic
  
  validates :entry_id, uniqueness: { scope: :topic_id }
  
  # Useful for debugging
  scope :recent, -> { order(created_at: :desc) }
end


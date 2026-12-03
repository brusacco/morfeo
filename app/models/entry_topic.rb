# frozen_string_literal: true
# File: Entry Topic
#
# Defines the entry topic implementation.
#

# EntryTopic provides application behavior for this part of Morfeo.
#
class EntryTopic < ApplicationRecord
  belongs_to :entry
  belongs_to :topic
  
  validates :entry_id, uniqueness: { scope: :topic_id }
  
  # Useful for debugging
  scope :recent, -> { order(created_at: :desc) }
end


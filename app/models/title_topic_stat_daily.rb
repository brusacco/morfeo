# File: Title Topic Stat Daily
#
# Defines the title topic stat daily implementation.
#
class TitleTopicStatDaily < ApplicationRecord
  belongs_to :topic
  scope :normal_range, -> { where(topic_date: DAYS_RANGE.days.ago..) }
end

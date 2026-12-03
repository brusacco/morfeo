# File: Topic Stat Daily
#
# Defines the topic stat daily implementation.
#
class TopicStatDaily < ApplicationRecord
  belongs_to :topic
  scope :normal_range, -> { where(topic_date: DAYS_RANGE.days.ago..) }
end

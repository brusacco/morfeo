# frozen_string_literal: true
# File: User Topic
#
# Defines the user topic implementation.
#

# UserTopic provides application behavior for this part of Morfeo.
#
class UserTopic < ApplicationRecord
  belongs_to :user
  belongs_to :topic
end

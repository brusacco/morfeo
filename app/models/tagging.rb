# frozen_string_literal: true
# File: Tagging
#
# Defines the tagging implementation.
#

# Tagging provides application behavior for this part of Morfeo.
#
class Tagging < ApplicationRecord
  belongs_to :tag, touch: true
  belongs_to :taggable, polymorphic: true
end

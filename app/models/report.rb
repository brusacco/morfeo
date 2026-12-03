# frozen_string_literal: true
# File: Report
#
# Defines the report implementation.
#

# Report provides application behavior for this part of Morfeo.
#
class Report < ApplicationRecord
  belongs_to :topic, touch: true
end

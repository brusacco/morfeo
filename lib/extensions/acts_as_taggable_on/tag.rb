# frozen_string_literal: true
# File: Tag
#
# Defines the tag implementation.
#

# lib/extensions/acts_as_taggable_on/tag.rb
module ActsAsTaggableOn
  # Tag provides application behavior for this part of Morfeo.
  #
  class Tag
    attr_accessor :interactions

    # Performs interactions behavior.
    #
    # @param _entries [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def self.interactions(_entries)
      0
    end
  end
end

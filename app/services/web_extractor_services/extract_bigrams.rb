# frozen_string_literal: true
# File: Extract Bigrams
#
# Defines the extract bigrams implementation.
#

# WebExtractorServices provides application behavior for this part of Morfeo.
#
module WebExtractorServices
  # ExtractBigrams provides application behavior for this part of Morfeo.
  #
  class ExtractBigrams < ApplicationService
    # Performs initialize behavior.
    #
    # @param text [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def initialize(text)
      @text = text
    end

    # Performs call behavior.
    #
    # @return [Object] operation result.
    def call
      extract_bigrams
    end
  end
end

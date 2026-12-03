# frozen_string_literal: true
# File: Encoding
#
# Defines the encoding implementation.
#

# Anemone provides application behavior for this part of Morfeo.
#
module Anemone
  # Page provides application behavior for this part of Morfeo.
  #
  class Page
    # Performs doc behavior.
    #
    # @return [Object] operation result.
    def doc
      return @doc if @doc

      begin
        @doc = Nokogiri::HTML(@body.force_encoding('UTF-8')) if @body && html?
      rescue StandardError
        nil
      end
    end
  end
end
